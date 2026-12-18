#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NOTIFICATION_SCRIPT="$SCRIPT_DIR/send_delivery_notification.sh"

render_notification() {
  env \
    DISCORD_DRY_RUN=true \
    OPERATION="Neki-iOS & Dev 연결 검증" \
    TARGET_APP="Neki-iOS & Dev" \
    TARGET_VERSIONS="Neki-dev 1.2.3 / Neki-iOS 1.2.3" \
    UPDATE_POLICY_INPUT="변경 안 함" \
    RELEASE_NOTES="" \
    DELIVERY_MODE=validate \
    RUN_DELIVERY=true \
    RUN_VERSION_POLICY=false \
    RUN_DEVELOPMENT=true \
    RUN_PRODUCTION=true \
    PREPARE_RESULT=success \
    DEVELOPMENT_DELIVERY_RESULT=success \
    PRODUCTION_DELIVERY_RESULT=success \
    DEVELOPMENT_PROCESSING_RESULT=success \
    PRODUCTION_PROCESSING_RESULT=success \
    PRODUCTION_DESTINATION=testflight \
    PRODUCTION_REVIEW_RESULT=skipped \
    RUNNER_ISSUE=none \
    DEVELOPMENT_POLICY_RESULT=skipped \
    PRODUCTION_POLICY_RESULT=skipped \
    ACTION_ACTOR=ci-tester \
    ACTION_ACTOR_URL=https://github.com/ci-tester \
    ACTION_RUN_URL=https://github.com/Team-Neki/Neki-iOS/actions/runs/1 \
    ACTION_REF_NAME=fix/notification-layout \
    ACTION_RUN_NUMBER=1 \
    ACTION_RUN_ATTEMPT=1 \
    "$@" \
    "$NOTIFICATION_SCRIPT"
}

assert_layout() {
  local scenario="$1"
  local expected_title="$2"
  local expected_fields="$3"
  local payload="$4"

  jq -e \
    --arg title "$expected_title" \
    --argjson fields "$expected_fields" \
    '.embeds[0] | .title == $title and ([.fields[].name] == $fields)' \
    <<< "$payload" > /dev/null || {
      echo "Notification layout failed: $scenario" >&2
      return 1
    }
}

success_title="✅ 우리 Neki-iOS 정상영업 합니다."
partial_title="⚠️ 앱 배포는 완료됐지만 버전 정책 반영을 확인해주세요."
failure_title="❌ 지금까지 Neki-iOS를 사랑해주셔서 감사합니다."

payload="$(render_notification)"
assert_layout \
  "dual validation success" \
  "$success_title" \
  '["📦 작업 대상","🧪 입력 검증","🟣 Neki-dev","🔵 Neki-iOS","⚙️ 실행 설정"]' \
  "$payload"
jq -e '.embeds[0].fields[] | select(.name == "🟣 Neki-dev") | .value | contains("연결 검증")' \
  <<< "$payload" > /dev/null

payload="$(render_notification \
  OPERATION="Neki-dev TestFlight 업로드" \
  TARGET_APP=Neki-dev \
  DELIVERY_MODE=deploy \
  RUN_PRODUCTION=false \
  RUN_VERSION_POLICY=true \
  DEVELOPMENT_POLICY_RESULT=failure)"
assert_layout \
  "delivery partial success" \
  "$partial_title" \
  '["📦 작업 대상","🧪 입력 검증","🟣 Neki-dev","⚙️ 실행 설정"]' \
  "$payload"
jq -e '.embeds[0].fields[] | select(.name == "🟣 Neki-dev") | .value | contains("앱 업로드") and contains("Apple 처리") and contains("버전 정책")' \
  <<< "$payload" > /dev/null

payload="$(render_notification \
  OPERATION="Neki-iOS TestFlight 업로드" \
  TARGET_APP=Neki-iOS \
  DELIVERY_MODE=deploy \
  RUN_DEVELOPMENT=false \
  PRODUCTION_DELIVERY_RESULT=failure)"
assert_layout \
  "delivery failure" \
  "$failure_title" \
  '["📦 작업 대상","🧪 입력 검증","🔵 Neki-iOS","⚙️ 실행 설정"]' \
  "$payload"

payload="$(render_notification \
  OPERATION="Neki-iOS & Dev 서버 업데이트 정책만 적용" \
  DELIVERY_MODE=none \
  RUN_DELIVERY=false \
  RUN_VERSION_POLICY=true \
  DEVELOPMENT_DELIVERY_RESULT=skipped \
  PRODUCTION_DELIVERY_RESULT=skipped \
  DEVELOPMENT_POLICY_RESULT=success \
  PRODUCTION_POLICY_RESULT=success)"
assert_layout \
  "policy-only success" \
  "$success_title" \
  '["📦 작업 대상","🧪 입력 검증","🟣 Neki-dev","🔵 Neki-iOS","⚙️ 실행 설정"]' \
  "$payload"

payload="$(render_notification \
  TARGET_APP= \
  TARGET_VERSIONS= \
  RUN_DELIVERY= \
  RUN_VERSION_POLICY= \
  RUN_DEVELOPMENT= \
  RUN_PRODUCTION= \
  PREPARE_RESULT=failure \
  DEVELOPMENT_DELIVERY_RESULT=skipped \
  PRODUCTION_DELIVERY_RESULT=skipped)"
assert_layout \
  "input validation failure" \
  "$failure_title" \
  '["📦 작업 대상","🧪 입력 검증","⚙️ 실행 설정"]' \
  "$payload"

assert_result() {
  local scenario="$1"
  local title="$2"
  local color="$3"
  local text="$4"
  local payload="$5"
  jq -e --arg title "$title" --argjson color "$color" --arg text "$text" \
    '.embeds[0] | (.title | contains($title)) and .color == $color and ([.fields[].value] | join("\n") | contains($text))' \
    <<< "$payload" > /dev/null || {
      echo "Notification result failed: $scenario" >&2
      return 1
    }
}

yellow=16705372
red=15548997
green=5763719
production_deploy=(OPERATION="Neki-iOS TestFlight 업로드" TARGET_APP=Neki-iOS DELIVERY_MODE=deploy RUN_DEVELOPMENT=false)
review_deploy=("${production_deploy[@]}" PRODUCTION_DESTINATION=app_store_review)

assert_result "processing success" "정상영업" "$green" "Apple 처리** · 성공" \
  "$(render_notification "${production_deploy[@]}")"
assert_result "processing unconfirmed" "처리 완료를 확인하지 못했습니다" "$yellow" "처리 미확인" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_PROCESSING_RESULT=failure PRODUCTION_PROCESSING_STATE=unconfirmed)"
assert_result "processing failed" "사랑해주셔서" "$red" "처리 실패" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_PROCESSING_RESULT=failure PRODUCTION_PROCESSING_STATE=failed)"
assert_result "review success" "정상영업" "$green" "심사 제출** · 성공" \
  "$(render_notification "${review_deploy[@]}" PRODUCTION_REVIEW_RESULT=success)"
assert_result "review failure" "심사 제출을 확인" "$yellow" "심사 제출** · 실패" \
  "$(render_notification "${review_deploy[@]}" PRODUCTION_REVIEW_RESULT=failure)"
# 실제 미배정 Job의 needs 결과는 cancelled가 아니라 abandoned입니다(#55, #56, #59).
assert_result "runner retrying" "배정받지 못했습니다" "$yellow" "앱 업로드** · Runner 미배정" \
  "$(render_notification "${production_deploy[@]}" RUNNER_ISSUE=retrying PRODUCTION_DELIVERY_RESULT=abandoned PRODUCTION_PROCESSING_RESULT=skipped)"
assert_result "input validation unassigned" "배정받지 못했습니다" "$yellow" "입력 검증** · Runner 미배정" \
  "$(render_notification RUNNER_ISSUE=retrying PREPARE_RESULT=abandoned DELIVERY_MODE= RUN_DELIVERY= RUN_VERSION_POLICY= RUN_DEVELOPMENT= RUN_PRODUCTION=)"
assert_result "unassigned with another failure" "사랑해주셔서" "$red" "Runner 미배정" \
  "$(render_notification DEVELOPMENT_DELIVERY_RESULT=failure PRODUCTION_DELIVERY_RESULT=abandoned)"
render_notification DEVELOPMENT_DELIVERY_RESULT=failure PRODUCTION_DELIVERY_RESULT=abandoned |
  jq -e '.embeds[0].description | contains("자동으로 재시도되지 않습니다")' > /dev/null
assert_result "processing unassigned" "배정받지 못했습니다" "$yellow" "Apple 처리** · Runner 미배정" \
  "$(render_notification "${production_deploy[@]}" RUNNER_ISSUE=retrying PRODUCTION_PROCESSING_RESULT=abandoned)"
assert_result "processing unassigned without lookup" "처리 완료를 확인하지 못했습니다" "$yellow" "Runner 미배정" \
  "$(render_notification "${production_deploy[@]}" RUNNER_ISSUE= PRODUCTION_PROCESSING_RESULT=abandoned)"
assert_result "processing skipped unexpectedly" "처리 완료를 확인하지 못했습니다" "$yellow" "미실행" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_PROCESSING_RESULT=skipped)"
assert_result "processing cancelled" "처리 완료를 확인하지 못했습니다" "$yellow" "처리 미확인" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_PROCESSING_RESULT=cancelled)"
assert_result "setup failure after processing" "TestFlight 설정을 확인" "$yellow" "후속 설정 실패" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_PROCESSING_RESULT=failure PRODUCTION_PROCESSING_STATE=ready)"
assert_result "review unassigned" "심사 제출을 확인" "$yellow" "심사 제출** · Runner 미배정" \
  "$(render_notification "${review_deploy[@]}" RUNNER_ISSUE= PRODUCTION_REVIEW_RESULT=abandoned)"
assert_result "review skipped unexpectedly" "심사 제출을 확인" "$yellow" "심사 제출** · 미실행" \
  "$(render_notification "${review_deploy[@]}" PRODUCTION_REVIEW_RESULT=skipped)"
assert_result "policy unassigned" "버전 정책 반영을 확인" "$yellow" "버전 정책** · Runner 미배정" \
  "$(render_notification DELIVERY_MODE=deploy RUN_PRODUCTION=false RUN_VERSION_POLICY=true RUNNER_ISSUE= DEVELOPMENT_POLICY_RESULT=abandoned)"
assert_result "reused build" "정상영업" "$green" "앱 업로드** · 기존 빌드 사용" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_DELIVERY_RESULT=skipped PRODUCTION_UPLOADED_BUILD=2)"
assert_result "reused build found by the macOS job" "정상영업" "$green" "앱 업로드** · 기존 빌드 사용" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_DELIVERY_RESULT=success PRODUCTION_UPLOADED_BUILD=2)"
assert_result "failed job with a known build" "사랑해주셔서" "$red" "앱 업로드** · 실패" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_DELIVERY_RESULT=failure PRODUCTION_UPLOADED_BUILD=2)"
assert_result "reused build unconfirmed" "처리 완료를 확인하지 못했습니다" "$yellow" "기존 빌드 사용" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_DELIVERY_RESULT=skipped PRODUCTION_UPLOADED_BUILD=2 PRODUCTION_PROCESSING_RESULT=failure)"
assert_result "delivery skipped without build" "사랑해주셔서" "$red" "앱 업로드** · 미실행" \
  "$(render_notification "${production_deploy[@]}" PRODUCTION_DELIVERY_RESULT=skipped PRODUCTION_PROCESSING_RESULT=skipped)"

# 어느 단계든 성공이 아닌 값이 초록색으로 표시되지 않는지 조합 전체를 확인합니다.
for result in failure cancelled abandoned unexpected_value; do
  for field in PREPARE_RESULT PRODUCTION_DELIVERY_RESULT PRODUCTION_PROCESSING_RESULT PRODUCTION_REVIEW_RESULT; do
    render_notification "${review_deploy[@]}" PRODUCTION_REVIEW_RESULT=success "$field=$result" |
      jq -e --argjson green "$green" '.embeds[0].color != $green' > /dev/null || {
        echo "Non-success result was reported as success: $field=$result" >&2
        exit 1
      }
  done
done
assert_result "runner exhausted" "사랑해주셔서" "$red" "Runner 미배정" \
  "$(render_notification RUNNER_ISSUE=exhausted PRODUCTION_DELIVERY_RESULT=abandoned)"
assert_result "user cancellation" "사랑해주셔서" "$red" "취소" \
  "$(render_notification PRODUCTION_DELIVERY_RESULT=cancelled)"

echo "Discord notification layout: all scenarios passed"
