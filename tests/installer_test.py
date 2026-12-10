#!/usr/bin/env python3
"""Offline installer contract tests; only test command fixtures use Python."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile


REPOSITORY = "frankye970227/mac-hot-corner-installer"
ASSET = "MacHotCorner-macos-arm64.zip"
INSTALLER = Path(__file__).resolve().parents[1] / "scripts" / "install.sh"


COMMAND_FIXTURE = r'''import json, os, pathlib, shutil, sys
name = pathlib.Path(sys.argv[0]).name
args = sys.argv[1:]
root = pathlib.Path(os.environ['FIXTURE_ROOT'])
if name == 'uname':
    print('Darwin' if args == ['-s'] else 'arm64')
elif name == 'sw_vers':
    print('13.6.7')
elif name == 'curl':
    url = args[-1]
    with (root / 'requests').open('a') as f: f.write(url + '\n')
    if '/api.github.com/' in url:
        if os.environ.get('FAIL_RELEASE_QUERY'): sys.exit(22)
        source = root / 'release.json'
    else:
        source = root / 'artifacts' / url.rsplit('/', 1)[-1]
    if not source.is_file(): sys.exit(22)
    shutil.copyfile(source, args[args.index('--output') + 1])
elif name == 'pgrep':
    sys.exit(0 if os.environ.get('APP_RUNNING') else 1)
elif name == 'file':
    kind = os.environ.get('FILE_KIND', 'thin')
    if kind == 'fat1':
        print('Mach-O universal binary with 1 architecture: [arm64:Mach-O 64-bit executable arm64]')
        print(args[-1] + ' (for architecture arm64):\tMach-O 64-bit executable arm64')
    elif kind == 'fat2':
        print('Mach-O universal binary with 2 architectures: [x86_64:Mach-O 64-bit executable x86_64] [arm64:Mach-O 64-bit executable arm64]')
    elif kind == 'intel':
        print('Mach-O 64-bit executable x86_64')
    else:
        print('Mach-O 64-bit executable arm64')
elif name == 'codesign':
    app = pathlib.Path(args[-1])
    if '--verify' in args:
        executable = app / 'Contents/MacOS/MacHotCorner'
        if os.environ.get('FAIL_FINAL_VERIFY') and str(app) == os.environ['DESTINATION'] and executable.read_bytes() == b'new binary':
            sys.exit(1)
    else:
        print('Identifier=org.dexinying.MacHotCorner', file=sys.stderr)
        if os.environ.get('ADHOC_SIGNATURE'):
            print('Signature=adhoc', file=sys.stderr)
        else:
            print('Authority=Developer ID Application: Offline Fixture (TEST)', file=sys.stderr)
            print('CodeDirectory v=20500 size=123 flags=0x10000(runtime)', file=sys.stderr)
            print('Timestamp=Dec 10, 2026 at 15:00:00', file=sys.stderr)
elif name == 'spctl':
    sys.exit(1 if os.environ.get('GATEKEEPER_REJECT') else 0)
elif name == 'ditto':
    shutil.copytree(args[0], args[1])
    if os.environ.get('FAIL_STAGE_COPY'): sys.exit(1)
elif name == 'open':
    (root / 'opened').write_text(args[-1])
elif name == 'rm':
    if os.environ.get('FAIL_BACKUP_CLEANUP'):
        for value in args:
            if not value.startswith('-') and (pathlib.Path(value) / 'previous.app').exists(): sys.exit(1)
    os.execv('/bin/rm', ['/bin/rm', *args])
else:
    raise AssertionError(name)
'''


@unittest.skipUnless(sys.platform == "darwin", "uses the macOS system plutil, stat, unzip and zipinfo")
class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="MacHotCornerInstallerTests-", dir="/private/tmp")
        self.root = Path(self.temporary.name).resolve()
        self.artifacts = self.root / "artifacts"
        self.artifacts.mkdir()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.home = self.root / "home"
        self.home.mkdir()
        self.destination = self.root / "Applications" / "Mac 触发角.app"
        for name in ("uname", "sw_vers", "curl", "pgrep", "file", "codesign", "spctl", "ditto", "open", "rm"):
            command = self.bin / name
            command.write_text("#!" + sys.executable + "\n" + COMMAND_FIXTURE)
            command.chmod(0o755)
        self.environment = dict(os.environ, PATH=str(self.bin) + ":/usr/bin:/bin:/usr/sbin:/sbin",
                                HOME=str(self.home), FIXTURE_ROOT=str(self.root), DESTINATION=str(self.destination))
        self.make_release()

    def tearDown(self):
        self.temporary.cleanup()

    def make_release(self, preview=False, build="118", extra_entries=()):
        self.tag = "v3.6.4-preview.1" if preview else "v3.6.4"
        app = {"CFBundleIdentifier": "org.dexinying.MacHotCorner", "CFBundleExecutable": "MacHotCorner",
               "CFBundleShortVersionString": "3.6.4", "CFBundleVersion": build, "LSMinimumSystemVersion": "13.0"}
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(self.artifacts / ASSET, "w", zipfile.ZIP_DEFLATED) as archive:
                for name, data, mode in [
                    ("MacHotCorner.app/Contents/Info.plist", plistlib.dumps(app), stat.S_IFREG | 0o644),
                    ("MacHotCorner.app/Contents/MacOS/MacHotCorner", b"new binary", stat.S_IFREG | 0o755),
                    *extra_entries,
                ]:
                    entry = zipfile.ZipInfo(name)
                    entry.create_system = 3
                    entry.external_attr = mode << 16
                    archive.writestr(entry, data)
        digest = hashlib.sha256((self.artifacts / ASSET).read_bytes()).hexdigest()
        manifest = {"schema_version": 1, "tag": self.tag, "channel": "preview" if preview else "stable",
                    "app": {"bundle_id": "org.dexinying.MacHotCorner", "executable": "MacHotCorner",
                            "version": "3.6.4", "build": build, "minimum_macos": "13.0", "architectures": ["arm64"]},
                    "asset": {"name": ASSET, "sha256": digest},
                    "signing": {"kind": "local-development" if preview else "developer-id", "notarized": not preview}}
        (self.artifacts / "app-release.json").write_text(json.dumps(manifest))
        self.write_checksums()
        release = {"tag_name": self.tag, "draft": False, "prerelease": preview, "assets": [
            {"name": name, "state": "uploaded", "browser_download_url":
             f"https://github.com/{REPOSITORY}/releases/download/{self.tag}/{name}"}
            for name in (ASSET, "app-release.json", "SHA256SUMS")]}
        (self.root / "release.json").write_text(json.dumps(release))

    def write_checksums(self):
        (self.artifacts / "SHA256SUMS").write_text("".join(
            hashlib.sha256((self.artifacts / name).read_bytes()).hexdigest() + "  " + name + "\n"
            for name in (ASSET, "app-release.json")))

    def old_app(self, build="117", destination=None):
        destination = destination or self.destination
        (destination / "Contents/MacOS").mkdir(parents=True)
        (destination / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "org.dexinying.MacHotCorner", "CFBundleExecutable": "MacHotCorner",
            "CFBundleShortVersionString": "3.6.3", "CFBundleVersion": build, "LSMinimumSystemVersion": "13.0"}))
        binary = destination / "Contents/MacOS/MacHotCorner"
        binary.write_bytes(b"old binary")
        binary.chmod(0o755)

    def run_installer(self, *options, success=False):
        result = subprocess.run(["/bin/bash", str(INSTALLER), "--destination", str(self.destination), "--no-open", *options],
                                env=self.environment, text=True, capture_output=True, timeout=30)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def assert_old_preserved(self):
        self.assertEqual((self.destination / "Contents/MacOS/MacHotCorner").read_bytes(), b"old binary")
        self.assertFalse((self.destination.parent / ".mac-hot-corner-install.lock").exists())
        self.assertEqual(list(self.destination.parent.glob(".mac-hot-corner-install.*")), [])

    def test_stable_install_and_latest_endpoint(self):
        self.run_installer(success=True)
        self.assertEqual((self.destination / "Contents/MacOS/MacHotCorner").read_bytes(), b"new binary")
        self.assertIn("/releases/latest", (self.root / "requests").read_text())
        self.assertFalse((self.root / "opened").exists())

    def test_single_arm64_fat_header_is_supported(self):
        self.environment["FILE_KIND"] = "fat1"
        self.run_installer(success=True)
        self.assertEqual((self.destination / "Contents/MacOS/MacHotCorner").read_bytes(), b"new binary")

    def test_multi_architecture_binary_is_rejected(self):
        self.environment["FILE_KIND"] = "fat2"
        self.run_installer()
        self.assertFalse(self.destination.exists())

    def test_intel_binary_is_rejected(self):
        self.environment["FILE_KIND"] = "intel"
        self.run_installer()
        self.assertFalse(self.destination.exists())

    def test_preview_is_rejected_by_default(self):
        self.make_release(preview=True)
        text = self.run_installer()
        self.assertIn("--allow-preview", text)
        self.assertFalse(self.destination.exists())

    def test_explicit_preview_also_needs_permission_flag(self):
        self.make_release(preview=True)
        self.run_installer("--version", self.tag)
        self.assertFalse(self.destination.exists())

    def test_explicit_preview_keeps_gatekeeper_rejection_visible(self):
        self.make_release(preview=True)
        self.environment["GATEKEEPER_REJECT"] = "1"
        text = self.run_installer("--version", self.tag, "--allow-preview", success=True)
        self.assertIn("手动确认", text)
        self.assertIn("未公证", text)

    def test_allow_preview_without_explicit_tag_is_rejected(self):
        self.run_installer("--allow-preview")
        self.assertFalse((self.root / "requests").exists())

    def test_missing_stable_does_not_fall_back_to_preview(self):
        self.environment["FAIL_RELEASE_QUERY"] = "1"
        text = self.run_installer()
        self.assertIn("当前无可用稳定版或查询失败", text)
        self.assertIn("不会自动选择预览版", text)
        self.assertEqual((self.root / "requests").read_text().count("https://"), 1)

    def test_zip_hash_corruption_keeps_existing_app(self):
        self.old_app()
        with (self.artifacts / ASSET).open("ab") as file:
            file.write(b"corrupted")
        self.assertIn("SHA256", self.run_installer())
        self.assert_old_preserved()

    def test_manifest_hash_corruption_keeps_existing_app(self):
        self.old_app()
        with (self.artifacts / "app-release.json").open("a") as file:
            file.write(" ")
        self.assertIn("app-release.json SHA256", self.run_installer())
        self.assert_old_preserved()

    def test_duplicate_release_attachment_is_rejected(self):
        release = json.loads((self.root / "release.json").read_text())
        release["assets"].append(release["assets"][0].copy())
        (self.root / "release.json").write_text(json.dumps(release))
        self.run_installer()
        self.assertEqual((self.root / "requests").read_text().count("https://"), 1)

    def test_duplicate_checksum_is_rejected(self):
        path = self.artifacts / "SHA256SUMS"
        path.write_text(path.read_text() + path.read_text().splitlines()[0] + "\n")
        self.assertIn("校验值", self.run_installer())

    def test_path_traversal_keeps_existing_app(self):
        self.make_release(extra_entries=[("MacHotCorner.app/../../escaped.txt", b"bad", stat.S_IFREG | 0o644)])
        self.old_app()
        self.assertIn("不安全路径", self.run_installer())
        self.assert_old_preserved()
        self.assertFalse((self.root / "escaped.txt").exists())

    def test_duplicate_zip_entry_is_rejected(self):
        self.make_release(extra_entries=[("MacHotCorner.app/Contents/Info.plist", b"bad", stat.S_IFREG | 0o644)])
        self.assertIn("重复", self.run_installer())

    def test_case_colliding_zip_entry_is_rejected(self):
        self.make_release(extra_entries=[("MacHotCorner.app/Contents/info.plist", b"bad", stat.S_IFREG | 0o644)])
        self.assertIn("大小写冲突", self.run_installer())

    def test_zip_symlink_is_rejected(self):
        self.make_release(extra_entries=[("MacHotCorner.app/Contents/alias", b"/tmp", stat.S_IFLNK | 0o777)])
        self.assertIn("符号链接", self.run_installer())

    def test_zip_file_directory_conflict_preserves_existing_app(self):
        self.make_release(extra_entries=[("MacHotCorner.app/Contents/MacOS", b"not a directory", stat.S_IFREG | 0o644)])
        self.old_app()
        self.run_installer()
        self.assert_old_preserved()

    def test_installed_validation_failure_rolls_back(self):
        self.old_app()
        self.environment["FAIL_FINAL_VERIFY"] = "1"
        self.assertIn("恢复安装前状态", self.run_installer())
        self.assert_old_preserved()

    def test_stage_copy_failure_preserves_old_app(self):
        self.old_app()
        self.environment["FAIL_STAGE_COPY"] = "1"
        self.run_installer()
        self.assert_old_preserved()

    def test_old_backup_cleanup_failure_keeps_new_app_and_releases_lock(self):
        self.old_app()
        self.environment["FAIL_BACKUP_CLEANUP"] = "1"
        text = self.run_installer(success=True)
        self.assertEqual((self.destination / "Contents/MacOS/MacHotCorner").read_bytes(), b"new binary")
        self.assertFalse((self.destination.parent / ".mac-hot-corner-install.lock").exists())
        stages = list(self.destination.parent.glob(".mac-hot-corner-install.*"))
        self.assertEqual(len(stages), 1)
        self.assertEqual((stages[0] / "previous.app/Contents/MacOS/MacHotCorner").read_bytes(), b"old binary")
        self.assertIn(str(stages[0]), text)
        self.assertIn("previous.app", text)

    def test_downgrade_with_zero_prefixed_build_is_rejected(self):
        self.make_release(build="000118")
        self.old_app(build="000119")
        self.assertIn("拒绝降级", self.run_installer("--version", self.tag))
        self.assert_old_preserved()

    def test_stable_gatekeeper_rejection_preserves_old_app(self):
        self.old_app()
        self.environment["GATEKEEPER_REJECT"] = "1"
        self.run_installer()
        self.assert_old_preserved()

    def test_ad_hoc_preview_is_rejected(self):
        self.make_release(preview=True)
        self.environment["ADHOC_SIGNATURE"] = "1"
        self.run_installer("--version", self.tag, "--allow-preview")
        self.assertFalse(self.destination.exists())

    def test_check_is_offline_and_blocks_running_app(self):
        self.run_installer("--check", success=True)
        self.assertFalse((self.root / "requests").exists())
        self.environment["APP_RUNNING"] = "1"
        self.assertIn("正在运行", self.run_installer("--check"))
        self.assertFalse((self.root / "requests").exists())

    def test_symlink_destination_is_rejected(self):
        self.destination.parent.mkdir()
        self.destination.symlink_to(self.artifacts, target_is_directory=True)
        self.assertIn("符号链接", self.run_installer())
        self.assertFalse((self.root / "requests").exists())

    def test_existing_standard_path_prevents_second_copy(self):
        self.old_app(destination=self.home / "Applications" / "Mac 触发角.app")
        self.assertIn("已有标准位置副本", self.run_installer())
        self.assertFalse(self.destination.exists())
        self.assertFalse((self.root / "requests").exists())

    def test_install_lock_blocks_reentry_without_network(self):
        self.destination.parent.mkdir()
        lock = self.destination.parent / ".mac-hot-corner-install.lock"
        lock.mkdir()
        (lock / "pid").write_text("12345")
        self.assertIn("安装锁", self.run_installer())
        self.assertTrue(lock.exists())
        self.assertFalse((self.root / "requests").exists())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--installer", type=Path, default=INSTALLER)
    options, remaining = parser.parse_known_args()
    INSTALLER = options.installer.resolve()
    if not INSTALLER.is_file():
        parser.error(f"installer not found: {INSTALLER}")
    unittest.main(argv=[sys.argv[0], *remaining])
