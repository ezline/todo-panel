#!/bin/zsh
# 자동 실행 해제 + 앱 삭제. 할일 기록(~/Library/Application Support/Todo)은 지우지 않는다.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh
launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
rm -f "$PLIST"
rm -rf "$DEST"
echo "uninstalled (기록은 그대로)"
