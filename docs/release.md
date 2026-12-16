# 배포 절차

## 브랜치

- `develop`: 평소 작업. 푸시해도 빌드가 돌지 않음
- `testflight`: 푸시하면 Xcode Cloud "Internal TestFlight Build"가 돌고 TestFlight에 올라감. 내부 테스트 전용 빌드임
- `main`: 푸시하면 Xcode Cloud "App Store Build"가 돌고 App Store에 제출할 수 있는 빌드가 올라감

| 브랜치 | 워크플로 | 배포 대상 | App Store 버전에 선택 |
|---|---|---|---|
| `testflight` | Internal TestFlight Build | 내부 테스트 전용 | 불가 |
| `main` | App Store Build | TestFlight 및 App Store | 가능 |

## TestFlight에 올리는 순서

1. `MARKETING_VERSION`은 그대로 둠. 상진이 버전을 올리라고 말한 경우에만 `project.yml`, `project.pbxproj`에서 지시한 숫자로 바꿈
2. `develop`에 커밋하고 푸시함
3. `testflight`에서 `git merge --no-ff develop`로 머지 커밋을 만듦
4. `testflight`를 푸시함
5. 푸시한 커밋의 check-run으로 빌드 시작과 결과를 확인함

## App Store용 빌드를 올리는 순서

1. `testflight` 빌드로 확인을 마침
2. `MARKETING_VERSION`이 App Store Connect 버전과 같은지 확인함
3. `main`에서 `git merge --no-ff testflight`로 머지 커밋을 만듦
4. `main`을 푸시함
5. 푸시한 커밋의 check-run으로 빌드 시작과 결과를 확인함
6. App Store Connect 버전 화면의 "빌드 추가"에서 새 빌드를 고름

- `main` 머지는 상진이 지시할 때만 함
- 내부 테스트 전용 빌드는 나중에 배포 대상을 바꿀 수 없음. App Store용은 `main`에서 새로 만들어야 함
- Xcode Cloud는 심사 제출을 하지 않음. 빌드 선택과 심사 제출은 App Store Connect에서 따로 함

## 머지 커밋을 쓰는 이유

- `develop`에 먼저 올라간 커밋을 그대로 `testflight`로 옮긴 푸시 2건(6fc2555, 2532981)은 빌드가 자동으로 시작되지 않았음
- `testflight`에 처음 올라온 커밋(51feb1c, 407d101)은 자동으로 시작됐음
- 자동 시작이 안 되면 App Store Connect, Xcode Cloud에서 "빌드 시작"을 누름
- --no-ff 머지 커밋도 자동 시작이 안 된 적 있음 (2026-12-16, 60344ac, 17분 동안 시작 안 됨). 10분 넘게 check-run이 없으면 App Store Connect API로 직접 시작함: `POST /v1/ciBuildRuns` (workflow "Internal TestFlight Build", sourceBranchOrTag = `testflight` 브랜치의 scmGitReference). 클라우드 환경 변수의 ASC API 키로 됨

## 버전 번호

- 앱 버전(`MARKETING_VERSION`)은 상진이 올리라고 말할 때만 바꿈 (2026-12-10). TestFlight에 올린다는 이유로 자동으로 올리지 않음
- 같은 버전으로 다시 올려도 Xcode Cloud가 빌드 번호를 올리므로 새 빌드로 올라감
- 올리라는 지시에 숫자가 없으면 세 번째 자리만 1 올림. 첫 번째, 두 번째 자리는 상진이 숫자를 말할 때만 올림
