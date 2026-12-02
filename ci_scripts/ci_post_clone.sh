#!/bin/sh
# Xcode Cloud가 레포를 받은 직후 실행함. 공개 레포에 없는 서명 Team을 채움.
set -eu
echo "DEVELOPMENT_TEAM = ${CI_TEAM_ID:?}" > "$CI_PRIMARY_REPOSITORY_PATH/Secrets.xcconfig"
