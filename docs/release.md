# 배포 절차

## 브랜치

- `develop`: 평소 작업. 푸시해도 빌드가 돌지 않음
- `testflight`: 푸시하면 Xcode Cloud "Internal TestFlight Build"가 돌고 TestFlight에 올라감

## TestFlight에 올리는 순서

1. `project.yml`, `project.pbxproj`의 `MARKETING_VERSION` 세 번째 자리를 1 올림 (예: 0.3.0 → 0.3.1)
2. `develop`에 커밋하고 푸시함
3. `testflight`에서 `git merge --no-ff develop`로 머지 커밋을 만듦
4. `testflight`를 푸시함
5. 푸시한 커밋의 check-run으로 빌드 시작과 결과를 확인함

## 머지 커밋을 쓰는 이유

- `develop`에 먼저 올라간 커밋을 그대로 `testflight`로 옮긴 푸시 2건(6fc2555, 2532981)은 빌드가 자동으로 시작되지 않았음
- `testflight`에 처음 올라온 커밋(51feb1c, 407d101)은 자동으로 시작됐음
- 자동 시작이 안 되면 App Store Connect, Xcode Cloud에서 "빌드 시작"을 누름

## 버전 번호

- TestFlight에 올릴 때마다 세 번째 자리만 올림 (0.3.0 → 0.3.1 → 0.3.2)
- 첫 번째, 두 번째 자리는 상진이 지시할 때만 올림
