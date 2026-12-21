# iOS Deployment Automation

## Deployment units

개발기와 상용기는 서로 독립적인 앱과 버전 이력을 가집니다.

| Target | Scheme | Configuration | Bundle ID | Distribution |
| --- | --- | --- | --- | --- |
| `development` | `Neki-iOS.Dev` | `Staging` | `com.OneTen.Neki-iOS-dev` | TestFlight |
| `production` | `Neki-iOS` | `Release` | `com.OneTen.Neki-iOS` | TestFlight, App Store Review |

Apple Developer Team ID는 `P85DW78LYM`이며 Fastlane의 `deployment_configuration.rb`에서 관리합니다.

## Local Ruby environment

Fastlane은 Swift Package가 아닌 Ruby CLI이며 `Gemfile.lock`으로 버전을 고정합니다. 전역 Ruby와 gem을 오염시키지 않도록 mise 기반의 프로젝트 전용 Ruby 환경을 사용합니다.

```shell
mise install
mise exec -- bundle install
mise exec -- bundle exec fastlane --version
```

`.mise.toml`은 CI와 동일한 Ruby `3.3.12`를 사용하고 gem을 `.bundle/vendor`에 격리합니다. Fastlane 명령은 항상 `mise exec -- bundle exec fastlane ...` 형식으로 실행합니다.

## GitHub environments

Repository Settings의 Environments에 `development`와 `production`을 생성합니다. 상용 배포 전에 승인이 필요하다면 `production` Environment에 Required reviewers를 설정합니다.

각 Environment에는 다음 Secret을 같은 이름으로 등록합니다.

| Secret | Purpose |
| --- | --- |
| `BUILD_XCCONFIG` | Base64로 인코딩한 환경별 xcconfig |
| `FIREBASE_PLIST` | Base64로 인코딩한 환경별 Firebase plist |
| `APP_VERSION_API_ADDRESS` | 환경별 iOS 버전 조회 및 수정 API 전체 주소 |

다음 Secret은 Repository 공통으로 관리합니다.

| Secret | Purpose |
| --- | --- |
| `ASC_KEY_ID` | App Store Connect API Key ID |
| `ASC_ISSUER_ID` | App Store Connect API Issuer ID |
| `ASC_KEY_CONTENT` | Base64로 인코딩한 App Store Connect API private key |
| `MATCH_GITHUB_CLIENT_ID` | Match 저장소 읽기용 GitHub App Client ID |
| `MATCH_GITHUB_APP_PRIVATE_KEY` | Match 저장소 읽기용 GitHub App private key |
| `MATCH_PASSWORD` | Match 저장소 암호화 비밀번호 |
| `DISCORD_WEBHOOK_URL` | 배포 결과 알림 Webhook |

App Store Connect API Key는 현재 Team에 속하고 두 앱에 접근할 수 있어야 합니다. Key를 교체하면 `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_CONTENT`를 같은 Key 세트로 함께 갱신합니다.

GitHub App은 `Team-Neki/Neki-fastlane-match-repo`에만 설치하고 Repository Contents 읽기 권한만 부여합니다. 워크플로는 실행 시점에 1시간 이내로 유효한 Installation Token을 생성하며 Job 종료 시 폐기합니다. Match 저장소에는 개발기와 상용기 앱 및 Share Extension의 App Store 프로파일이 모두 포함되어야 합니다.

현재 Team의 서명 자산은 Match 저장소의 `team-P85DW78LYM` 브랜치에서 관리합니다. 해당 브랜치에는 Apple Distribution identity 1개와 개발기·상용기 앱 및 Share Extension용 App Store 프로파일 4개가 포함되어 있어야 합니다. 기존 `release` 브랜치는 이전 자산 보존 용도로만 두고 CI에서 사용하지 않습니다.

배포 인증서의 `.p12`는 Match 암호화 외에 별도 PKCS#12 비밀번호를 설정하지 않은 상태로 저장해야 합니다. 인증서를 갱신한 뒤에는 연결 검증을 실행해 임시 키체인에 Team ID와 개인키가 포함된 code-signing identity가 실제로 설치되는지 확인합니다. Match는 `.p12` 가져오기 실패 후에도 프로파일 설치를 계속할 수 있으므로, Fastlane 검증은 사용할 수 있는 identity가 없으면 명시적으로 실패합니다.

## Version policy

배포 버전은 `MAJOR.MINOR.PATCH` 형식으로 직접 입력합니다. Fastlane은 입력 버전을 Archive의 `MARKETING_VERSION`으로 사용하고 App Store Connect에서 해당 앱과 버전의 최신 TestFlight 빌드 번호를 조회해 다음 `CURRENT_PROJECT_VERSION`을 계산합니다.

- `none`: 서버 버전 정책을 변경하지 않습니다.
- `recommended`: 기존 `minVersion`을 유지하고 `currentVersion`만 배포 버전으로 갱신합니다.
- `required`: `minVersion`과 `currentVersion`을 모두 배포 버전으로 갱신합니다.

버전 정책 스크립트는 기존 설정을 GET으로 조회하고, 버전 역행 여부를 확인한 다음 PATCH를 수행합니다. 이후 다시 GET을 수행해 반영 결과가 요청과 일치하는지 검증합니다.

## 배포 및 버전 관리 Workflow

사용자가 직접 실행하는 워크플로는 `Neki-iOS 배포 및 버전 관리` 하나입니다. `배포 자동 복구 (직접 실행하지 않음)`은 Runner를 배정받지 못한 배포를 다시 요청하는 용도로만 표시되며 수동으로 실행할 수 없습니다. 앱별 공통 배포 절차는 Composite Action으로, 서버 버전 정책 처리는 스크립트로 관리하므로 내부 구현이 별도 실행 항목으로 노출되지 않습니다.

개발기와 상용기 Job은 각각 `development`, `production` Environment를 직접 선택합니다. 따라서 환경별 Secret은 다른 워크플로로 전달하거나 상속하지 않고 해당 Job에서만 읽습니다.

`Neki-iOS 배포 및 버전 관리`에서 다음 순서로 입력합니다.

1. 대상 앱과 실행 결과가 함께 명시된 작업을 선택합니다.
2. 작업명에 포함된 앱의 버전만 MAJOR.MINOR.PATCH 형식으로 입력합니다.
3. 서버 버전 정책을 함께 변경할 때만 권장 업데이트 또는 강제 업데이트를 선택합니다.
4. Neki-iOS 서버 정책을 변경할 때만 App Store 공개 확인란을 활성화합니다.

### 작업 종류

| 작업 | 실행 결과 |
| --- | --- |
| Neki-dev 연결 검증 | 개발기의 환경 리소스·SPM·빌드 설정·인증·서명·App Store Connect 연결 검증 |
| Neki-iOS 연결 검증 | 상용기의 환경 리소스·SPM·빌드 설정·인증·서명·App Store Connect 연결 검증 |
| Neki-iOS & Dev 연결 검증 | 두 앱의 전체 연결 항목을 병렬 검증 |
| Neki-dev TestFlight 업로드 | 개발기만 TestFlight에 업로드 |
| Neki-iOS TestFlight 업로드 | 상용기만 TestFlight에 업로드 |
| Neki-iOS & Dev TestFlight 업로드 | 두 앱을 각각 TestFlight에 병렬 업로드 |
| Neki-iOS App Store 심사 제출 | 상용기를 App Store Connect에 업로드하고 심사 제출 |
| Neki-dev TestFlight + Neki-iOS App Store 심사 제출 | 개발기는 TestFlight에 업로드하고 상용기는 App Store 심사 제출 |
| Neki-dev 서버 업데이트 정책만 적용 | 개발 서버의 버전 API만 갱신 |
| Neki-iOS 서버 업데이트 정책만 적용 | 상용 서버의 버전 API만 갱신 |
| Neki-iOS & Dev 서버 업데이트 정책만 적용 | 두 환경의 버전 API를 각각 갱신 |

작업명에 Neki-iOS & Dev가 포함되면 개발기와 상용기를 독립된 Job에서 병렬 처리합니다. 두 앱의 버전 이력은 독립적이므로 development_version과 production_version을 각각 입력합니다.

release_notes는 선택 사항입니다. 비워두면 TestFlight 또는 App Store Connect에 릴리즈 노트를 새로 등록하지 않습니다. 입력한 내용은 Discord 결과 메시지에도 표시됩니다.

### 업데이트 정책

| 정책 | 서버 반영 |
| --- | --- |
| 변경 안 함 | 버전 API를 호출하지 않음 |
| 권장 업데이트 | 기존 minVersion을 유지하고 currentVersion만 입력 버전으로 변경 |
| 강제 업데이트 | minVersion과 currentVersion을 모두 입력 버전으로 변경 |

Neki-dev TestFlight 업로드 작업만 개발 서버 정책을 연속해서 적용할 수 있으며, Apple의 빌드 처리 완료를 확인한 뒤에만 적용합니다. Neki-iOS는 TestFlight 업로드 직후 아직 App Store에 공개되지 않은 버전을 서버에 활성화하면 안 되므로, 상용기 배포와 서버 정책 적용을 분리합니다. 상용기가 포함된 TestFlight 또는 App Store 심사 제출 작업에서 업데이트 정책을 함께 선택하면 입력 검증에서 종료됩니다.

Neki-iOS 서버 정책을 적용할 때는 대상 버전이 App Store에 실제 공개되었는지 확인한 뒤 "Neki-iOS 정책 적용 시, 해당 버전이 App Store에 공개됨을 확인" 항목을 활성화합니다. 연결 검증에는 업데이트 정책을 지정할 수 없고, App Store 심사 제출과 서버 정책 활성화도 한 번에 실행할 수 없습니다. 잘못된 조합은 앱 빌드 전에 입력 검증 단계에서 종료됩니다.

### 결과 판정

업로드, Apple 처리 완료 확인, App Store 심사 제출, 서버 버전 정책은 별도 Job으로 실행되며 워크플로와 Discord에서 단계별 결과를 확인할 수 있습니다. 배포 작업의 성공은 업로드 완료가 아니라 **Apple의 빌드 처리까지 정상 완료**되었음을 의미합니다.

| Discord 표시 | 의미 |
| --- | --- |
| 초록색 성공 | 요청한 업로드, Apple 처리, 심사 제출, 버전 정책이 모두 성공 |
| 노란색 부분 성공 | 업로드는 성공했지만 Apple 처리 미확인, TestFlight 후속 설정 실패, 심사 제출 실패 또는 버전 정책 반영 실패 |
| 노란색 자동 재시도 | Runner를 배정받지 못해 자동으로 다시 요청할 예정 |
| 빨간색 실패 | 입력 검증, 앱 검증·업로드, Apple 처리 또는 정책만 적용하는 작업 실패 |

처리 확인은 빌드가 `VALID`이고, TestFlight에서는 내부 테스트까지 가능한 상태일 때만 성공합니다. 정상 처리는 5분 안에 끝나므로 15분을 넘으면 Discord로 지연을 알리고 60분까지 결과가 확정되지 않으면 "처리 미확인"으로 종료합니다. 업로드·빌드·내부 테스트·외부 테스트 상태는 각각 로그에 남기며, 외부 테스트 상태는 완료 조건에 포함하지 않습니다.

### 재실행

| 상황 | 조치 |
| --- | --- |
| Runner 미배정 | 10분, 30분, 60분 간격으로 최대 3회 자동 재실행. 이 워크플로의 더 최신 실행(연결 검증 포함)이나 수동 재실행이 있으면 중단 |
| Runner 미배정과 다른 실패가 함께 발생 | 자동 재실행하지 않음. 다른 실패의 원인을 해결한 뒤 **Re-run failed jobs** 실행 |
| Apple 처리 미확인 (계속 처리 중 포함) | App Store Connect에서 상태 확인 후 **Re-run failed jobs**로 확인만 다시 실행 |
| Apple 처리 실패 | 원인 확인 후 새 실행으로 다음 빌드 번호를 업로드 |
| 업로드 단계가 실패·중단 | App Store Connect에서 빌드 존재 여부를 확인한 뒤 새 실행으로 배포 |
| 심사 제출 실패 | 원인 해결 후 **Re-run failed jobs**로 제출만 다시 실행. 제출 직전에 중단된 같은 빌드는 이어서 제출 |
| Apple 계약 미동의·만료 | 계정 소유자가 App Store Connect에서 동의한 뒤 다시 실행. 업로드 단계에서 실패했다면 새 실행으로 배포 |

같은 실행을 다시 시도하면 이전 시도가 직접 업로드한 빌드를 재사용하고 빌드와 업로드를 생략합니다. **Re-run failed jobs**와 **Re-run all jobs** 모두 같은 기준을 적용합니다. 전체 재실행에서는 입력 검증 Job이 업로드 여부를 먼저 확인하므로, 이미 업로드한 앱은 macOS Runner를 기다리지 않고 처리 확인부터 진행합니다. 빌드 번호는 업로드 Job의 주석(annotation)에 기록합니다. Artifact는 전체 재실행 시 GitHub가 삭제하므로 사용하지 않습니다. 업로드 여부가 불확실하거나 빌드 번호 기록이 없으면 중복 업로드를 막기 위해 중단합니다. 원격의 빌드 번호만으로 판단하지 않는 이유는 재시도 사이에 다른 배포가 같은 번호를 사용할 수 있기 때문입니다.

App Store 심사 제출은 요청 후 같은 빌드가 실제 심사 단계로 넘어갔는지 확인해야 성공합니다. 이미 심사 중이거나 출시된 버전은 빌드와 업로드 전에 중단합니다.

자동 복구가 Job 제한 시간에 가까워지면 같은 실행의 다음 Job이 이어받으며, 두 Job을 합쳐 약 11시간까지 감시합니다. 자동 복구를 중단하려면 `배포 자동 복구` 실행을 취소합니다. 재실행은 원래 실행이 끝난 뒤에만 가능하므로 별도 워크플로로 두며, 배포용 Secret은 전달하지 않습니다. 이 워크플로는 기본 브랜치에 병합된 버전만 동작합니다.

부분 성공도 요청한 전체 작업이 완료된 것은 아니므로 GitHub Actions 워크플로는 실패 상태를 유지합니다. 다만 Discord에는 앱 업로드 성공과 버전 정책 실패가 분리되어 표시되므로 이미 업로드된 빌드를 중복 배포하지 않고 실패한 정책 작업만 다시 실행할 수 있습니다.

Discord 알림은 실행자와 Actions 실행 링크를 먼저 보여주고, 작업 대상·입력 검증·Neki-dev·Neki-iOS·실행 설정을 세로 섹션으로 묶어 표시합니다. 앱별 섹션에는 실제 수행한 연결 검증·앱 배포·버전 정책만 표시하여 성공·부분 성공·실패 원인을 위에서 아래로 읽을 수 있도록 합니다.

연결 검증은 xcconfig 필수 설정과 Firebase plist의 대상 Bundle ID 확인, SPM 의존성 해석, Scheme·Configuration별 빌드 설정과 Bundle ID·개발 Team·수동 서명 설정 확인, Xcode 프로젝트의 프로파일 지정값과 Match가 설치한 프로파일 이름 비교, GitHub App 토큰 발급, Ruby·Bundler 구성, App Store Connect 조회와 Match readonly 동기화를 수행합니다. 선행 단계에서 해석한 SPM 의존성은 Fastlane이 다시 해석하지 않습니다. 외부 연결의 일시 오류를 흡수하기 위해 SPM 해석은 최대 2회, GitHub App 토큰 발급은 1회 다시 시도합니다. Archive, IPA 생성, 업로드와 버전 API PATCH는 실행하지 않습니다.

빌드 설정 조회는 앱 Scheme과 Share Extension 타깃을 각각 확인합니다. 앱 Scheme 조회와 `build_app`에는 같은 iOS destination을 명시하여 실제 배포의 사전 조회 경로를 재현하고, Extension 타깃 조회는 별도 서명 설정 누락을 Archive 전에 찾기 위해 분리합니다. Firebase Bundle ID는 `deployment_configuration.rb`의 앱 식별자를 기준으로 비교하여 Shell과 Fastlane에 같은 값을 중복 선언하지 않습니다.

Hosted Runner의 응답 편차로 정상 조회를 반복 종료하지 않도록 최초 제한을 60초로 둡니다. 재시도는 한 번만 허용하여 일시 지연은 복구하되 실제 정지의 최대 대기는 60초와 120초를 합한 180초로 제한합니다.

PR 본문이나 release 브랜치 머지를 배포 트리거로 사용하지 않습니다. 코드 검토·병합과 외부 배포를 분리하여 오기입이나 의도하지 않은 재실행이 실제 배포로 이어지는 것을 방지합니다.
