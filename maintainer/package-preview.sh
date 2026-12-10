#!/bin/bash
set -euo pipefail

maintainer_dir="$(cd -P "$(dirname "$0")" && pwd -P)"
exec python3 - "$maintainer_dir" "$@" <<'PY'
"""Export an explicitly selected, unnotarized preview without changing its source app."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile

maintainer_dir = Path(sys.argv.pop(1)).resolve()
parser = argparse.ArgumentParser(description="Package a local-development arm64 preview; never publish it.")
parser.add_argument("--app", required=True, type=Path)
parser.add_argument("--output", required=True, type=Path, help="New output directory outside this repository")
parser.add_argument("--tag", required=True, help="v<app version>-preview.<number>")
parser.add_argument("--identity", required=True, help="Existing named signing identity or certificate fingerprint")
parser.add_argument("--keychain", type=Path, help="Existing signing keychain; no credentials are created")
parser.add_argument("--source-revision", help="Optional full source commit supplied by the maintainer")
args = parser.parse_args()

BUNDLE_ID = "org.dexinying.MacHotCorner"
APP_NAME = "MacHotCorner.app"
EXECUTABLE = "MacHotCorner"
WALLPAPER = "Contents/Resources/Mojave-Dunes.jpg"
ASSET_NAME = "MacHotCorner-macos-arm64.zip"
MANIFEST_NAME = "app-release.json"
SUMS_NAME = "SHA256SUMS"
FIXED_FILES = {
    "Contents/Info.plist",
    "Contents/MacOS/MacHotCorner",
    "Contents/Resources/AppIcon.icns",
    "Contents/Resources/THIRD_PARTY_NOTICES.md",
    "Contents/Resources/ThirdParty/SnipSnap/LICENSE.txt",
    "Contents/Resources/ThirdParty/SnipSnap/SOURCE.md",
    "Contents/Resources/ThirdParty/SnipSnap/source-manifest.json",
    "Contents/_CodeSignature/CodeResources",
}
LOCALIZATION = re.compile(r"Contents/Resources/(en|zh-Hans|zh-Hant)\.lproj/ScreenshotSave\.strings\Z")
REQUIRED_FILES = FIXED_FILES - {"Contents/_CodeSignature/CodeResources"}
PRIVATE_PATHS = (b"/Users/", "/Users/".encode("utf-16le"), "/Users/".encode("utf-16be"))
CREDENTIALS = [
    re.compile(rb"-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----"),
    re.compile(rb"\b(?:AKIA[0-9A-Z]{16}|LTAI[A-Za-z0-9]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9-]{20,})\b"),
    re.compile(rb"(?i)(?:api[_-]?key|secret|token|password)\s*[:=]\s*[\"']?[A-Za-z0-9_/-]{15,}"),
]
SENSITIVE_QUERY = re.compile(rb"(?i)https?://[^\s\x00\"<>]*[?&](?:access_token|token|api_key|key|secret|password|signature|authorization|credential|x-amz-signature|x-amz-credential)=")


def run(command):
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if result.returncode:
        raise ValueError(f"{Path(command[0]).name} failed (exit {result.returncode}); export stopped")
    return result.stdout + result.stderr


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def allowed_file(name, include_wallpaper):
    return name in FIXED_FILES or LOCALIZATION.fullmatch(name) or (include_wallpaper and name == WALLPAPER)


def scan_file(path, relative):
    data = path.read_bytes()
    if any(marker in data for marker in PRIVATE_PATHS):
        raise ValueError(f"Personal home path found in {relative}; rebuild with path mapping before export")
    if any(pattern.search(data) for pattern in CREDENTIALS) or SENSITIVE_QUERY.search(data):
        raise ValueError(f"Credential-like content found in {relative}; review before export")


def inspect_tree(app, include_wallpaper):
    files = {}
    directories = set()
    for item in app.rglob("*"):
        relative = item.relative_to(app).as_posix()
        mode = item.lstat().st_mode
        if stat.S_ISLNK(mode):
            raise ValueError(f"Symlink is not permitted: {relative}")
        if stat.S_ISDIR(mode):
            directories.add(relative)
            continue
        if not stat.S_ISREG(mode) or not allowed_file(relative, include_wallpaper):
            raise ValueError(f"Unexpected app resource: {relative}")
        if relative != WALLPAPER:
            scan_file(item, relative)
        files[relative] = (sha256(item), stat.S_IMODE(mode))
    missing = REQUIRED_FILES - files.keys()
    if missing:
        raise ValueError("Required app resources missing: " + ", ".join(sorted(missing)))
    allowed_directories = {str(parent) for name in files for parent in PurePosixPath(name).parents if str(parent) != "."}
    if directories - allowed_directories:
        raise ValueError("Unexpected or empty directories in the app")
    return files


def write_zip(app, archive):
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as output:
        for item in [app] + sorted(app.rglob("*")):
            name = PurePosixPath(APP_NAME) / item.relative_to(app).as_posix()
            if item == app:
                name = PurePosixPath(APP_NAME)
            if name.is_absolute() or ".." in name.parts or "__MACOSX" in name.parts:
                raise ValueError("Unsafe archive path")
            output.write(item, str(name) + ("/" if item.is_dir() else ""))
    with zipfile.ZipFile(archive) as output:
        for item in output.infolist():
            path = PurePosixPath(item.filename)
            if path.parts[0] != APP_NAME or path.is_absolute() or ".." in path.parts or "__MACOSX" in path.parts:
                raise ValueError("Archive contains an unexpected path")
            if stat.S_ISLNK(item.external_attr >> 16):
                raise ValueError("Archive contains a symlink")


try:
    if sys.platform != "darwin":
        raise ValueError("This maintainer export must run on macOS")
    if args.app.is_symlink():
        raise ValueError("The input app cannot be a symlink")
    source = args.app.resolve(strict=True)
    output = args.output.resolve()
    public_repository = maintainer_dir.parent
    if source.suffix != ".app" or not source.is_dir():
        raise ValueError("--app must identify an existing app bundle")
    if output == public_repository or public_repository in output.parents or output == source or source in output.parents:
        raise ValueError("--output must be outside this repository and the source app")
    if output.exists():
        raise ValueError("--output must be a new directory; existing files are never replaced")
    if args.identity.strip() in ("", "-"):
        raise ValueError("An existing named development identity is required; ad-hoc signing is not accepted")
    if args.source_revision and not re.fullmatch(r"[0-9a-fA-F]{40}", args.source_revision):
        raise ValueError("--source-revision must be a full commit ID")
    original_files = inspect_tree(source, include_wallpaper=True)
    info = plistlib.loads((source / "Contents/Info.plist").read_bytes())
    if info.get("CFBundleIdentifier") != BUNDLE_ID or info.get("CFBundleExecutable") != EXECUTABLE:
        raise ValueError("The bundle identity does not match MacHotCorner")
    version = info.get("CFBundleShortVersionString")
    build = info.get("CFBundleVersion")
    minimum = info.get("LSMinimumSystemVersion")
    if not isinstance(version, str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError("The app version must use major.minor.patch")
    if not isinstance(build, str) or not build.isdigit() or minimum != "13.0":
        raise ValueError("Unexpected build number or minimum macOS version")
    if not re.fullmatch(re.escape("v" + version) + r"-preview\.[1-9][0-9]*", args.tag):
        raise ValueError("Preview tag must match the selected app version")
    executable = source / "Contents/MacOS" / EXECUTABLE
    architectures = run(["/usr/bin/lipo", "-archs", str(executable)]).strip().split()
    if architectures != ["arm64"]:
        raise ValueError("This asset is Apple Silicon only; the input must contain exactly arm64")
    run(["/usr/bin/codesign", "--verify", "--strict", "--all-architectures", str(source)])
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".MacHotCorner-preview-", dir=output.parent) as temporary:
        stage = Path(temporary)
        exported = stage / APP_NAME
        shutil.copytree(source, exported)
        wallpaper = exported / WALLPAPER
        if wallpaper.exists():
            wallpaper.unlink()
        signature = exported / "Contents/_CodeSignature"
        if signature.exists():
            shutil.rmtree(signature)
        signing_command = ["/usr/bin/codesign", "--force", "--sign", args.identity, "--timestamp=none"]
        if args.keychain:
            signing_command += ["--keychain", str(args.keychain.resolve(strict=True))]
        run(signing_command + [str(exported)])
        run(["/usr/bin/codesign", "--verify", "--strict", "--all-architectures", str(exported)])
        signature_details = run(["/usr/bin/codesign", "-dvvv", str(exported)])
        if "Authority=" not in signature_details or "Authority=Developer ID" in signature_details or "Authority=Apple Distribution" in signature_details:
            raise ValueError("The signature does not match this local-development preview channel")
        inspect_tree(exported, include_wallpaper=False)
        if plistlib.loads((exported / "Contents/Info.plist").read_bytes()) != info:
            raise ValueError("The exported app identity or metadata changed unexpectedly")
        for name, (digest, _) in original_files.items():
            if name in (WALLPAPER, "Contents/MacOS/MacHotCorner", "Contents/_CodeSignature/CodeResources"):
                continue
            if sha256(exported / name) != digest:
                raise ValueError(f"Unexpected resource change: {name}")
        archive = stage / ASSET_NAME
        write_zip(exported, archive)
        manifest = {
            "schema_version": 1,
            "tag": args.tag,
            "channel": "preview",
            "app": {"bundle_id": BUNDLE_ID, "executable": EXECUTABLE, "version": version, "build": build,
                    "minimum_macos": minimum, "architectures": architectures},
            "asset": {"name": ASSET_NAME, "sha256": sha256(archive)},
            "signing": {"kind": "local-development", "notarized": False},
            "notice": "Unnotarized, local-development-signed preview; explicit user opt-in is required. "
                      "The optional wallpaper is omitted; existing system-wallpaper/vector fallback behavior is used.",
        }
        if args.source_revision:
            manifest["source_revision"] = args.source_revision.lower()
        (stage / MANIFEST_NAME).write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        sums = "".join(f"{sha256(stage / name)}  {name}\n" for name in (ASSET_NAME, MANIFEST_NAME))
        (stage / SUMS_NAME).write_text(sums, encoding="ascii")
        if inspect_tree(source, include_wallpaper=True) != original_files:
            raise ValueError("The source app changed during export; no artifacts were published")
        output.mkdir()
        try:
            for name in (ASSET_NAME, MANIFEST_NAME, SUMS_NAME):
                shutil.move(str(stage / name), str(output / name))
        except Exception:
            shutil.rmtree(output)
            raise
        print(sums, end="")
        print("Preview export complete. Nothing was uploaded or notarized.")
except (OSError, ValueError, plistlib.InvalidFileException, subprocess.SubprocessError) as error:
    parser.exit(1, f"Preview export stopped: {error}\n")
PY
