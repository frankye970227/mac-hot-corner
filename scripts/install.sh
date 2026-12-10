#!/bin/bash
# Verified GitHub release installation using only tools included with macOS.
set -euo pipefail

REPOSITORY=frankye970227/mac-hot-corner-installer
ASSET=MacHotCorner-macos-arm64.zip
MANIFEST=app-release.json
BUNDLE_ID=org.dexinying.MacHotCorner
EXECUTABLE=MacHotCorner
APP_NAME='Mac 触发角.app'
VERSION=''
DESTINATION=''
ALLOW_PREVIEW=0
NO_OPEN=0
CHECK_ONLY=0
WORK=''
STAGE=''
LOCK=''
OWNS_LOCK=0
ROLLBACK_PENDING=0
NEW_INSTALLED=0
NEW_INODE=''
KEEP_STAGE=0
COMPLETED=0

say() { printf '%s\n' "$*"; }
die() { printf 'Mac 触发角：%s\n' "$*" >&2; exit 1; }
usage() {
    cat <<'EOF'
用法：bash scripts/install.sh [选项]
  --version v...         指定同一份 GitHub Release；默认最新正式版
  --allow-preview        仅配合 --version 明确允许预览版
  --destination /绝对路径/Mac 触发角.app
                        默认系统 Applications；不可写时使用用户 Applications
  --no-open             安装后不打开应用
  --check               仅检查本机安装与运行状态，不联网、不改文件
  --help                显示帮助

支持 Apple Silicon、macOS 13+。仅从 frankye970227/mac-hot-corner-installer
的 GitHub Releases 获取同版 ZIP、app-release.json 和 SHA256SUMS。
已有标准位置副本会复用，不会静默安装第二份或退回旧版本；运行中须先正常退出。
不会清除隔离标记、调用 sudo、修改钥匙串、隐私权限、登录项或用户设置。
本地开发签名的预览版可能需要在 macOS 隐私与安全性中手动确认打开。
EOF
}

app_running() { pgrep -x "$EXECUTABLE" >/dev/null 2>&1; }
cleanup() {
    local result=$?
    trap - EXIT
    set +e
    if [ "$result" = 0 ] && [ "$COMPLETED" = 0 ]; then result=1; fi
    if [ "$ROLLBACK_PENDING" = 1 ]; then
        say '安装未完成，正在恢复安装前状态。' >&2
        if app_running; then
            KEEP_STAGE=1
            say '应用已在运行，暂不更改应用包。请正常退出后人工恢复下方备份。' >&2
        else
            if [ "$NEW_INSTALLED" = 1 ]; then
                if [ ! -L "$DESTINATION" ] && [ -d "$DESTINATION" ] \
                    && [ "$(stat -f '%d:%i' "$DESTINATION" 2>/dev/null)" = "$NEW_INODE" ]; then
                    rm -rf "$DESTINATION" || KEEP_STAGE=1
                elif [ -e "$DESTINATION" ] || [ -L "$DESTINATION" ]; then
                    KEEP_STAGE=1
                fi
            fi
            if [ -e "$STAGE/previous.app" ]; then
                if [ ! -e "$DESTINATION" ] && [ ! -L "$DESTINATION" ]; then
                    mv "$STAGE/previous.app" "$DESTINATION" || KEEP_STAGE=1
                else
                    KEEP_STAGE=1
                fi
            fi
        fi
        if [ "$KEEP_STAGE" = 1 ]; then
            say "自动恢复未完成，保留恢复目录：${STAGE}（旧版为 previous.app）。" >&2
            result=1
        fi
    fi
    if [ -n "$WORK" ] && ! rm -rf "$WORK"; then
        say "临时下载未能清理，请稍后人工检查：$WORK" >&2
    fi
    if [ -n "$STAGE" ] && [ "$KEEP_STAGE" = 0 ] && ! rm -rf "$STAGE"; then
        say "安装结果已保留；暂存目录未能清理：${STAGE}（若有旧版，位于 previous.app）。不会调用 sudo。" >&2
    fi
    if [ "$OWNS_LOCK" = 1 ]; then
        rm -f "$LOCK/pid"
        if ! rmdir "$LOCK" 2>/dev/null; then say "本次安装锁未能清理，请人工检查：$LOCK" >&2; fi
    fi
    exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

while [ "$#" -gt 0 ]; do
    case "$1" in
        --help|-h) usage; COMPLETED=1; exit 0 ;;
        --version|--destination)
            [ "$#" -ge 2 ] && [ -n "$2" ] || die "$1 需要参数。"
            if [ "$1" = --version ]; then VERSION="$2"; else DESTINATION="$2"; fi
            shift 2 ;;
        --allow-preview) ALLOW_PREVIEW=1; shift ;;
        --no-open) NO_OPEN=1; shift ;;
        --check) CHECK_ONLY=1; shift ;;
        *) die "未知参数：$1（使用 --help 查看用法）。" ;;
    esac
done
valid_tag() { [[ "$1" =~ ^v[0-9][A-Za-z0-9._+-]*$ ]]; }
valid_number() { [[ "$1" =~ ^[0-9]{1,9}$ ]]; }
valid_macos() { [[ "$1" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; }
[ -z "$VERSION" ] || valid_tag "$VERSION" || die '版本必须是 v 开头的安全 Release tag。'
[ "$ALLOW_PREVIEW" = 0 ] || [ -n "$VERSION" ] || die '--allow-preview 必须同时明确指定 --version。'
[ "$(uname -s)" = Darwin ] || die '仅支持 macOS。'
[ "$(uname -m)" = arm64 ] || die '当前发行包仅支持 Apple Silicon（arm64）。'
SYSTEM_VERSION="$(sw_vers -productVersion)"
valid_macos "$SYSTEM_VERSION" && [ "${SYSTEM_VERSION%%.*}" -ge 13 ] || die '需要 macOS 13 或更新版本。'
for command in curl plutil shasum unzip zipinfo codesign spctl file pgrep ditto diff mktemp stat; do
    command -v "$command" >/dev/null 2>&1 || die "缺少系统工具：$command"
done

SYSTEM_APP="/Applications/$APP_NAME"
USER_APP="$HOME/Applications/$APP_NAME"
if [ -z "$DESTINATION" ]; then
    if { [ -e "$SYSTEM_APP" ] || [ -L "$SYSTEM_APP" ]; } \
        && { [ -e "$USER_APP" ] || [ -L "$USER_APP" ]; }; then
        die '系统和用户 Applications 都有副本，请先人工保留一份；不会猜测应更新哪份。'
    elif [ -e "$SYSTEM_APP" ] || [ -L "$SYSTEM_APP" ]; then
        DESTINATION="$SYSTEM_APP"
    elif [ -e "$USER_APP" ] || [ -L "$USER_APP" ]; then
        DESTINATION="$USER_APP"
    elif [ -w /Applications ]; then
        DESTINATION="$SYSTEM_APP"
    else
        DESTINATION="$USER_APP"
    fi
fi
case "$DESTINATION" in /*/"$APP_NAME") ;; *) die "--destination 必须是以 /$APP_NAME 结尾的绝对路径。" ;; esac
case "$DESTINATION" in *//*|*/./*|*/../*|/System/*|/usr/*|/bin/*|/sbin/*|/Library/*)
    die '安装路径含有不安全片段或位于系统目录。' ;; esac
if LC_ALL=C printf '%s' "$DESTINATION" | LC_ALL=C grep -q '[[:cntrl:]]'; then die '安装路径不能包含控制字符。'; fi
for existing in "$SYSTEM_APP" "$USER_APP"; do
    if [ "$existing" != "$DESTINATION" ] && { [ -e "$existing" ] || [ -L "$existing" ]; }; then
        die "已有标准位置副本：${existing}。请使用该路径，避免创建第二份。"
    fi
done
PARENT="${DESTINATION%/*}"
[ -n "$PARENT" ] || die '不能安装到文件系统根目录。'
assert_safe_path() {
    local ancestor="$DESTINATION"
    while [ "$ancestor" != / ]; do
        [ ! -L "$ancestor" ] || die "安装路径不能经过符号链接：$ancestor"
        ancestor="${ancestor%/*}"
        [ -n "$ancestor" ] || ancestor=/
    done
}
assert_safe_path
WRITABLE_PARENT="$PARENT"
while [ ! -e "$WRITABLE_PARENT" ]; do
    WRITABLE_PARENT="${WRITABLE_PARENT%/*}"
    [ -n "$WRITABLE_PARENT" ] || WRITABLE_PARENT=/
done
[ -d "$WRITABLE_PARENT" ] && [ -w "$WRITABLE_PARENT" ] || die "安装目录不可写：${PARENT}；不会调用 sudo 或创建第二份。"
plist_value() { plutil -extract "$2" raw -o - "$1" 2>/dev/null; }
check_existing() {
    if [ -e "$DESTINATION" ]; then
        [ -d "$DESTINATION" ] && [ ! -L "$DESTINATION" ] || die '现有目标不是普通 App 目录，拒绝覆盖。'
        [ "$(plist_value "$DESTINATION/Contents/Info.plist" CFBundleIdentifier)" = "$BUNDLE_ID" ] \
            && [ "$(plist_value "$DESTINATION/Contents/Info.plist" CFBundleExecutable)" = "$EXECUTABLE" ] \
            || die '已有 App 身份不匹配，拒绝覆盖。'
        codesign --verify --strict --deep --all-architectures "$DESTINATION" >/dev/null 2>&1 \
            || die '已有 App 签名无效，拒绝覆盖未知或已修改的副本。'
        EXISTING_BUILD="$(plist_value "$DESTINATION/Contents/Info.plist" CFBundleVersion)" || die '已有 App 缺少构建号。'
        valid_number "$EXISTING_BUILD" || die '已有 App 构建号无法安全比较，拒绝覆盖。'
    fi
}
check_running() { if app_running; then die 'Mac 触发角正在运行，请从菜单栏正常退出后重试；不会强制结束它。'; fi; }
check_existing
check_running
say "平台：macOS $SYSTEM_VERSION / arm64；安装位置：$DESTINATION"
if [ "$CHECK_ONLY" = 1 ]; then
    say '安装前检查通过；本次未联网、下载、安装或启动应用。'
    COMPLETED=1
    exit 0
fi

mkdir -p "$PARENT"
assert_safe_path
LOCK="$PARENT/.mac-hot-corner-install.lock"
mkdir "$LOCK" 2>/dev/null || die "已有安装锁：${LOCK}。请等待其他安装结束；异常中断时先确认无安装进程再移除此锁。"
OWNS_LOCK=1
printf '%s\n' "$$" > "$LOCK/pid"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/mac-hot-corner-download.XXXXXX")"
download() {
    curl --fail --location --silent --show-error --proto '=https' --proto-redir '=https' \
        --tlsv1.2 --retry 2 --connect-timeout 15 --max-time 300 --output "$2" "$1"
}
ENDPOINT="https://api.github.com/repos/$REPOSITORY/releases/latest"
if [ -n "$VERSION" ]; then ENDPOINT="https://api.github.com/repos/$REPOSITORY/releases/tags/$VERSION"; fi
if ! download "$ENDPOINT" "$WORK/release.json"; then
    if [ -z "$VERSION" ]; then
        die '当前无可用稳定版或查询失败，不会自动选择预览版。请查看 GitHub Releases；需要预览版时明确指定 --version 与 --allow-preview。'
    fi
    die "指定 Release $VERSION 不存在或查询失败；不会自动回退其他版本。"
fi
release_value() { plutil -extract "$1" raw -expect "$2" -o - "$WORK/release.json" 2>/dev/null; }
TAG="$(release_value tag_name string)" || die '无法解析 Release tag。'
valid_tag "$TAG" || die 'Release tag 不安全。'
[ -z "$VERSION" ] || [ "$TAG" = "$VERSION" ] || die '返回的 Release 与指定版本不一致。'
[ "$(release_value draft bool)" = false ] || die 'Release 是草稿或状态缺失。'
PREVIEW="$(release_value prerelease bool)" || die 'Release 缺少正式/预览状态。'
case "$PREVIEW" in
    false) CHANNEL=stable ;;
    true) [ "$ALLOW_PREVIEW" = 1 ] && [ -n "$VERSION" ] || die '预览版需要同时指定 --version 与 --allow-preview；不会静默回退。'; CHANNEL=preview ;;
    *) die 'Release 发布状态无效。' ;;
esac
COUNT="$(release_value assets array)" || die 'Release 缺少附件列表。'
valid_number "$COUNT" && [ "$COUNT" -le 1000 ] || die 'Release 附件列表无效。'
APP_MATCHES=0; MANIFEST_MATCHES=0; SUM_MATCHES=0
for ((INDEX=0; INDEX<COUNT; INDEX++)); do
    NAME="$(release_value "assets.$INDEX.name" string)" || die 'Release 附件名称无效。'
    case "$NAME" in "$ASSET"|"$MANIFEST"|SHA256SUMS)
        [ "$(release_value "assets.$INDEX.state" string)" = uploaded ] || die "必需附件尚未上传完成：$NAME"
        [ "$(release_value "assets.$INDEX.browser_download_url" string)" = "https://github.com/$REPOSITORY/releases/download/$TAG/$NAME" ] \
            || die "必需附件地址不属于本次 Release：$NAME"
        case "$NAME" in "$ASSET") APP_MATCHES=$((APP_MATCHES + 1)) ;; "$MANIFEST") MANIFEST_MATCHES=$((MANIFEST_MATCHES + 1)) ;; SHA256SUMS) SUM_MATCHES=$((SUM_MATCHES + 1)) ;; esac
        ;;
    esac
done
[ "$APP_MATCHES" = 1 ] && [ "$MANIFEST_MATCHES" = 1 ] && [ "$SUM_MATCHES" = 1 ] \
    || die 'Release 必须恰有一份 ZIP、app-release.json 与 SHA256SUMS；不会回退旧版本。'
BASE="https://github.com/$REPOSITORY/releases/download/$TAG"
say "固定使用 $CHANNEL Release：$TAG"
for asset in "$ASSET" "$MANIFEST" SHA256SUMS; do download "$BASE/$asset" "$WORK/$asset"; done
verify_hash() {
    local asset="$1" expected actual
    expected="$(awk -v asset="$asset" '
        ($2 == asset || $2 == "*" asset) {
            if (NF != 2 || length($1) != 64 || $1 ~ /[^0123456789abcdefABCDEF]/) bad=1
            count++; hash=tolower($1)
        }
        END { if (bad || count != 1) exit 1; print hash }
    ' "$WORK/SHA256SUMS")" || die "SHA256SUMS 必须恰有一条有效的 $asset 校验值。"
    actual="$(shasum -a 256 "$WORK/$asset" | awk '{print $1}')"
    [ "$actual" = "$expected" ] || die "$asset SHA256 不匹配；原 App 未改动。"
}
verify_hash "$MANIFEST"
verify_hash "$ASSET"
manifest_value() { plutil -extract "$1" raw -expect "$2" -o - "$WORK/$MANIFEST" 2>/dev/null; }
[ "$(manifest_value schema_version integer)" = 1 ] && [ "$(manifest_value tag string)" = "$TAG" ] \
    && [ "$(manifest_value channel string)" = "$CHANNEL" ] || die 'manifest 版本、tag 或渠道不匹配。'
[ "$(manifest_value app.bundle_id string)" = "$BUNDLE_ID" ] \
    && [ "$(manifest_value app.executable string)" = "$EXECUTABLE" ] \
    && [ "$(manifest_value app.architectures array)" = 1 ] \
    && [ "$(manifest_value app.architectures.0 string)" = arm64 ] || die 'manifest 应用身份或架构不匹配。'
APP_VERSION="$(manifest_value app.version string)" || die 'manifest 缺少应用版本。'
BUILD="$(manifest_value app.build string)" || die 'manifest 缺少字符串构建号。'
MINIMUM="$(manifest_value app.minimum_macos string)" || die 'manifest 缺少最低系统版本。'
valid_macos "$APP_VERSION" && valid_number "$BUILD" && valid_macos "$MINIMUM" \
    && [ "${MINIMUM%%.*}" -ge 13 ] || die 'manifest 应用版本、构建号或系统要求无效。'
if [ "$CHANNEL" = stable ]; then [ "$TAG" = "v$APP_VERSION" ] || die '正式 Release tag 与应用版本不一致。'; fi
awk -v have="$SYSTEM_VERSION" -v need="$MINIMUM" 'BEGIN {
    split(have,h,"."); split(need,n,".")
    for(i=1;i<=3;i++) { if(h[i]+0>n[i]+0) exit 0; if(h[i]+0<n[i]+0) exit 1 }
}' || die "此应用需要 macOS $MINIMUM 或更新版本。"
[ "$(manifest_value asset.name string)" = "$ASSET" ] \
    && [ "$(manifest_value asset.sha256 string | tr 'ABCDEF' 'abcdef')" = "$(shasum -a 256 "$WORK/$ASSET" | awk '{print $1}')" ] \
    || die 'manifest 的 ZIP 名称或 SHA256 不匹配。'
SIGNING="$(manifest_value signing.kind string)" || die 'manifest 缺少签名类型。'
NOTARIZED="$(manifest_value signing.notarized bool)" || die 'manifest 缺少公证状态。'
if [ "$CHANNEL" = stable ]; then
    [ "$SIGNING" = developer-id ] && [ "$NOTARIZED" = true ] || die '正式版必须声明 Developer ID 签名及公证。'
else
    [ "$SIGNING" = local-development ] && [ "$NOTARIZED" = false ] || die '当前预览版必须如实声明本地开发签名、未公证。'
fi
if [ -e "$DESTINATION" ]; then
    check_existing
    [ "$BUILD" -ge "$EXISTING_BUILD" ] || die "拒绝降级：已有 build ${EXISTING_BUILD}，下载为 ${BUILD}。若明确需要旧版，请先另存现有 App 再安装。"
fi

unzip -Z -1 "$WORK/$ASSET" > "$WORK/entries" || die 'ZIP 目录无法读取。'
[ -s "$WORK/entries" ] || die 'ZIP 为空。'
while IFS= read -r entry || [ -n "$entry" ]; do
    case "$entry" in MacHotCorner.app|MacHotCorner.app/*) ;; *) die 'ZIP 包含 App 根目录之外的路径。' ;; esac
    case "$entry" in *\\*|*//*|*/./*|*/../*|*/..|*/.) die 'ZIP 含有不安全路径，拒绝解压。' ;; esac
    if LC_ALL=C printf '%s' "$entry" | LC_ALL=C grep -q '[[:cntrl:]]'; then die 'ZIP 文件名含控制字符。'; fi
done < "$WORK/entries"
LC_ALL=C awk '{ name=$0; sub(/\/$/, "", name); if(seen[tolower(name)]++) exit 1 }' "$WORK/entries" \
    || die 'ZIP 含有重复或大小写冲突的路径。'
zipinfo -l "$WORK/$ASSET" > "$WORK/modes" || die 'ZIP 类型信息无法读取。'
ENTRY_COUNT="$(wc -l < "$WORK/entries" | tr -d ' ')"
awk -v expected="$ENTRY_COUNT" '
    length($1) == 10 && $1 ~ /^[bcdlps-]/ {
        count++; if(substr($1,1,1) != "-" && substr($1,1,1) != "d") bad=1
    }
    END { if(bad || count != expected) exit 1 }
' "$WORK/modes" || die 'ZIP 含有符号链接、特殊文件或未知类型。'
awk '
    FNR == NR { paths[++count]=$0; sub(/\/$/, "", paths[count]); next }
    length($1) == 10 && $1 ~ /^[bcdlps-]/ {
        indexInArchive++; if(substr($1,1,1) != "d") files[paths[indexInArchive]]=1
    }
    END { for(path in files) for(i=1;i<=count;i++) if(index(paths[i], path "/") == 1) exit 1 }
' "$WORK/entries" "$WORK/modes" || die 'ZIP 含有文件与目录冲突的路径。'
mkdir "$WORK/unpacked"
unzip -q -n "$WORK/$ASSET" -d "$WORK/unpacked" || die 'ZIP 解压失败。'
validate_app() {
    local app="$1" executable="$1/Contents/MacOS/$EXECUTABLE" details architecture
    [ -d "$app" ] && [ ! -L "$app" ] && [ -x "$executable" ] || return 1
    [ "$(plist_value "$app/Contents/Info.plist" CFBundleIdentifier)" = "$BUNDLE_ID" ] \
        && [ "$(plist_value "$app/Contents/Info.plist" CFBundleExecutable)" = "$EXECUTABLE" ] \
        && [ "$(plist_value "$app/Contents/Info.plist" CFBundleShortVersionString)" = "$APP_VERSION" ] \
        && [ "$(plist_value "$app/Contents/Info.plist" CFBundleVersion)" = "$BUILD" ] \
        && [ "$(plist_value "$app/Contents/Info.plist" LSMinimumSystemVersion)" = "$MINIMUM" ] || return 1
    architecture="$(LC_ALL=C file -b "$executable")" || return 1
    architecture="${architecture%%$'\n'*}"
    case "$architecture" in
        'Mach-O 64-bit executable arm64'|'Mach-O universal binary with 1 architecture: [arm64:Mach-O 64-bit executable arm64]') ;;
        *) return 1 ;;
    esac
    codesign --verify --strict --deep --all-architectures "$app" >/dev/null 2>&1 || return 1
    details="$(codesign -dv --verbose=4 "$app" 2>&1)" || return 1
    printf '%s\n' "$details" | grep -Fqx "Identifier=$BUNDLE_ID" || return 1
    if [ "$CHANNEL" = stable ]; then
        printf '%s\n' "$details" | grep -q '^Authority=Developer ID Application:' || return 1
        printf '%s\n' "$details" | grep -q 'flags=.*(runtime)' || return 1
        printf '%s\n' "$details" | grep -q '^Timestamp=' || return 1
        spctl --assess --type execute --verbose=2 "$app" >/dev/null 2>&1 || return 1
    else
        printf '%s\n' "$details" | grep -q '^Authority=' || return 1
        if printf '%s\n' "$details" | grep -q '^Signature=adhoc$'; then return 1; fi
    fi
}
SOURCE="$WORK/unpacked/MacHotCorner.app"
validate_app "$SOURCE" || die 'App 签名、身份、版本、构建号、arm64 架构或正式版 Gatekeeper 校验失败。'
if [ "$CHANNEL" = preview ] && ! spctl --assess --type execute --verbose=2 "$SOURCE" >/dev/null 2>&1; then
    say 'Gatekeeper 尚未认可此本地开发预览版；安装后需用户在 macOS 原生界面手动确认。'
fi
check_running
assert_safe_path
check_existing
if [ -d "$DESTINATION" ] && diff -qr "$SOURCE" "$DESTINATION" >/dev/null 2>&1; then
    say "相同 App 已安装：$DESTINATION"
else
    STAGE="$(mktemp -d "$PARENT/.mac-hot-corner-install.XXXXXX")"
    ditto "$SOURCE" "$STAGE/new.app"
    validate_app "$STAGE/new.app" || die '暂存 App 校验失败；原 App 未改动。'
    check_running
    assert_safe_path
    check_existing
    if [ -e "$DESTINATION" ]; then [ "$BUILD" -ge "$EXISTING_BUILD" ] || die '安装期间已有版本变新，拒绝降级。'; fi
    NEW_INODE="$(stat -f '%d:%i' "$STAGE/new.app")"
    ROLLBACK_PENDING=1
    if [ -e "$DESTINATION" ]; then mv "$DESTINATION" "$STAGE/previous.app"; fi
    NEW_INSTALLED=1
    mv "$STAGE/new.app" "$DESTINATION"
    validate_app "$DESTINATION" || die '安装后校验失败。'
    ROLLBACK_PENDING=0
    say "已安装 Mac 触发角 ${APP_VERSION}（build ${BUILD}）：$DESTINATION"
fi
if [ "$CHANNEL" = preview ]; then
    say '这是未公证的本地开发预览版。请核对来源，并按 macOS 原生提示手动确认打开。'
    say '被拦截时可在系统设置 → 隐私与安全性查看说明；本安装器不会移除 quarantine 或绕过 Gatekeeper。'
fi
say '应用中的截图授权、登录启动及其他设置由用户和应用处理；本安装器不改动这些设置。'
if [ "$NO_OPEN" = 0 ]; then open "$DESTINATION" || say '应用已安装，系统暂未允许启动；请按原生提示手动打开。' >&2; fi
COMPLETED=1
