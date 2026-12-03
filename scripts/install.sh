#!/bin/zsh
# ~/Applications 에 설치하고 로그인할 때 자동 실행되도록 LaunchAgent 등록
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

scripts/build.sh

launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$DEST"
cp -R "build/$APP_NAME.app" "$DEST"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$DEST/Contents/MacOS/$APP_NAME</string></array>
  <key>RunAtLoad</key><true/>
  <!-- 비정상 종료 때만 다시 띄움. 탭 우클릭 → 종료는 그대로 꺼짐 -->
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

launchctl bootstrap "gui/$UID" "$PLIST"
echo "installed $DEST (login auto-start on)"
