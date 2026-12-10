#!/bin/bash
# Install ThatKey / 安裝 ThatKey
#
# Double-click this file (or right-click > Open the first time macOS asks). It copies ThatKey
# into /Library/Input Methods for all users (asks for your Mac password), or into your own
# ~/Library/Input Methods if you cancel the password. It also clears the "downloaded from the
# internet" flag, which macOS would otherwise use to block this not-yet-notarized build.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/.ThatKey.app"
SYS_DEST="/Library/Input Methods/ThatKey.app"
USER_DEST="$HOME/Library/Input Methods/ThatKey.app"

say()   { printf '\n%s\n' "$*"; }
alert() { /usr/bin/osascript -e 'on run argv' -e 'display alert (item 1 of argv) message (item 2 of argv) as critical' -e 'end run' "$1" "$2" >/dev/null 2>&1 || true; }
die()   { say "✗ $2"; alert "$1" "$2"; exit 1; }

say "ThatKey installer / ThatKey 安裝程式"

[ -d "$SRC" ] || die "ThatKey is missing" "Could not find ThatKey inside this disk image. Download it again."
[ "$(uname -m)" = "arm64" ] || die "Apple Silicon only" "ThatKey needs a Mac with Apple Silicon (M1 or later)."
MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
[ "$MAJOR" -ge 26 ] || die "macOS 26 or later needed" "ThatKey needs macOS 26 (Tahoe) or later. You have $(sw_vers -productVersion)."

# Work on a clean copy in a temp folder: the disk image is read-only, and the copy has the
# quarantine flag removed so macOS lets the input method start.
STAGE="$(mktemp -d)/ThatKey.app"
trap 'rm -rf "$(dirname "$STAGE")"' EXIT
/usr/bin/ditto "$SRC" "$STAGE" || die "Copy failed" "Could not read ThatKey from the disk image."
/usr/bin/xattr -cr "$STAGE" 2>/dev/null || true

/usr/bin/killall ThatKey 2>/dev/null || true

where=""
say "Installing for all users — enter your Mac password when asked."
say "為所有使用者安裝 —— 請在彈出視窗輸入 Mac 密碼（取消則只為你自己安裝）。"
if /usr/bin/osascript - "$STAGE" <<'AS' >/dev/null 2>&1
on run argv
    set stage to quoted form of (item 1 of argv)
    set dest to quoted form of "/Library/Input Methods/ThatKey.app"
    set sh to "/bin/mkdir -p '/Library/Input Methods' && /bin/rm -rf " & dest & " && /usr/bin/ditto " & stage & " " & dest & " && /usr/sbin/chown -R root:wheel " & dest & " && /bin/chmod -R -N " & dest & " ; /bin/chmod -R a+rX,go-w " & dest & " && /usr/bin/xattr -cr " & dest
    do shell script sh with administrator privileges with prompt "ThatKey wants to install for all users."
end run
AS
then
    where="all users: $SYS_DEST"
    # Exactly one copy may carry the bundle id; drop an older per-user copy.
    rm -rf "$USER_DEST"
else
    say "No password — installing for your user only."
    say "沒有輸入密碼 —— 只為你自己安裝。"
    mkdir -p "$HOME/Library/Input Methods"
    rm -rf "$USER_DEST"
    /usr/bin/ditto "$STAGE" "$USER_DEST" || die "Install failed" "Could not copy ThatKey to $USER_DEST."
    where="your user only: $USER_DEST"
fi

say "✓ Installed — $where"
say "Next: log out and back in, then System Settings ▸ Keyboard ▸ Input Sources ▸ Edit… ▸ + ▸ Chinese, Traditional ▸ ThatKey."
say "下一步：登出再登入，然後到「系統設定 ▸ 鍵盤 ▸ 輸入來源 ▸ 編輯… ▸ + ▸ 中文（繁體）」加入 ThatKey。"

ANSWER="$(/usr/bin/osascript -e 'button returned of (display dialog "ThatKey is installed.\n\nLog out and back in so macOS can find it, then add it under System Settings > Keyboard > Input Sources.\n\nThatKey 已安裝。請登出再登入，再到「輸入來源」加入。" buttons {"Later", "Log Out Now"} default button "Log Out Now" with title "ThatKey")' 2>/dev/null || true)"
if [ "$ANSWER" = "Log Out Now" ]; then
    /usr/bin/osascript -e 'tell application "System Events" to log out' >/dev/null 2>&1 || true
fi
