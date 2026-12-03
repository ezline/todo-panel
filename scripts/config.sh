# 스크립트 공통 설정. build.sh · install.sh · uninstall.sh 가 읽는다.

# 앱 ID. 설치 위치·자동 실행 등록 이름으로 쓰인다.
LABEL=io.github.ezline.todo-panel
# Finder·로그인 항목에 보이는 이름
DISPLAY_NAME=할일

APP_NAME=Todo
DEST="$HOME/Applications/$APP_NAME.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
