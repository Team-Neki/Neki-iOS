#!/bin/bash

set -euo pipefail

display_result() {
  case "$1" in
    success) echo "성공" ;;
    failure) echo "실패" ;;
    cancelled) echo "취소" ;;
    skipped) echo "미실행" ;;
    reused) echo "기존 빌드 사용" ;;
    processing_failed) echo "처리 실패" ;;
    setup_failed) echo "후속 설정 실패" ;;
    unconfirmed) echo "처리 미확인" ;;
    unassigned) echo "Runner 미배정" ;;
    *) echo "확인 불가" ;;
  esac
}

result_icon() {
  case "$1" in
    success) echo "✅" ;;
    failure) echo "❌" ;;
    cancelled) echo "⏹️" ;;
    skipped) echo "⏭️" ;;
    reused) echo "♻️" ;;
    processing_failed | setup_failed) echo "❌" ;;
    unconfirmed | unassigned) echo "⏳" ;;
    *) echo "❔" ;;
  esac
}

result_line() {
  local label="$1"
  local result="$2"
  printf '%s **%s** · %s' "$(result_icon "$result")" "$label" "$(display_result "$result")"
}

append_result_line() {
  local current="$1"
  local label="$2"
  local result="$3"
  local next
  next="$(result_line "$label" "$result")"

  if [ -z "$current" ]; then
    printf '%s' "$next"
  else
    printf '%s\n%s' "$current" "$next"
  fi
}

has_delivery_success="false"
has_delivery_failure="false"
has_policy_failure="false"
has_unconfirmed_processing="false"
has_setup_failure="false"
has_review_failure="false"
has_unassigned_job="false"

evaluate_delivery_result() {
  local should_run="$1"
  local result="$2"
  if [ "$should_run" != "true" ]; then return; fi
  if [ "$result" = "success" ] || [ "$result" = "reused" ]; then
    has_delivery_success="true"
  else
    has_delivery_failure="true"
  fi
}

# GitHub는 미배정 Job을 문서에 없는 abandoned로 전달하므로 사용자의 취소와 구분해 표시합니다.
# 이전 시도의 빌드를 사용하면 업로드 Job은 skipped 또는 success이므로 미실행이나 새 업로드와 구분합니다.
normalize_result() {
  local result="$1"
  local uploaded_build="${2:-}"
  if [ -n "$uploaded_build" ] && { [ "$result" = "skipped" ] || [ "$result" = "success" ]; }; then
    echo "reused"
  elif [ "$result" = "abandoned" ]; then
    echo "unassigned"
  else
    echo "$result"
  fi
}

# 처리 실패가 확인되지 않은 오류는 업로드가 남아 있으므로 실패가 아닌 미확인으로 구분합니다.
processing_status() {
  local result="$1"
  local state="$2"
  case "$result" in
    success | skipped | unassigned) echo "$result" ;;
    *)
      case "$state" in
        failed) echo "processing_failed" ;;
        ready) echo "setup_failed" ;;
        *) echo "unconfirmed" ;;
      esac
      ;;
  esac
}

# 알 수 없는 결과가 성공으로 표시되지 않도록 성공이 아닌 모든 값을 확인 대상으로 처리합니다.
evaluate_processing_status() {
  local should_run="$1"
  local delivery_result="$2"
  local status="$3"
  if [ "$should_run" != "true" ]; then return; fi
  if [ "$delivery_result" != "success" ] && [ "$delivery_result" != "reused" ]; then return; fi
  case "$status" in
    success) ;;
    processing_failed) has_delivery_failure="true" ;;
    setup_failed) has_setup_failure="true" ;;
    *) has_unconfirmed_processing="true" ;;
  esac
}

evaluate_policy_result() {
  local should_run="$1"
  local result="$2"
  if [ "$should_run" != "true" ]; then return; fi
  if [ "$result" != "success" ]; then has_policy_failure="true"; fi
}

run_development_delivery="false"
run_production_delivery="false"
run_development_policy="false"
run_production_policy="false"
run_production_review="false"

if [ "$RUN_DELIVERY" = "true" ] && [ "$RUN_DEVELOPMENT" = "true" ]; then run_development_delivery="true"; fi
if [ "$RUN_DELIVERY" = "true" ] && [ "$RUN_PRODUCTION" = "true" ]; then run_production_delivery="true"; fi
if [ "$RUN_VERSION_POLICY" = "true" ] && [ "$RUN_DEVELOPMENT" = "true" ]; then run_development_policy="true"; fi
if [ "$RUN_VERSION_POLICY" = "true" ] && [ "$RUN_PRODUCTION" = "true" ]; then run_production_policy="true"; fi

run_development_processing="false"
run_production_processing="false"
if [ "${DELIVERY_MODE:-none}" = "deploy" ]; then
  run_development_processing="$run_development_delivery"
  run_production_processing="$run_production_delivery"
  if [ "${PRODUCTION_DESTINATION:-none}" = "app_store_review" ]; then run_production_review="$run_production_delivery"; fi
fi
PREPARE_RESULT="$(normalize_result "$PREPARE_RESULT")"
DEVELOPMENT_DELIVERY_RESULT="$(normalize_result "$DEVELOPMENT_DELIVERY_RESULT" "${DEVELOPMENT_UPLOADED_BUILD:-}")"
PRODUCTION_DELIVERY_RESULT="$(normalize_result "$PRODUCTION_DELIVERY_RESULT" "${PRODUCTION_UPLOADED_BUILD:-}")"
DEVELOPMENT_POLICY_RESULT="$(normalize_result "$DEVELOPMENT_POLICY_RESULT")"
PRODUCTION_POLICY_RESULT="$(normalize_result "$PRODUCTION_POLICY_RESULT")"
production_review_result="$(normalize_result "${PRODUCTION_REVIEW_RESULT:-skipped}")"
development_processing_status="$(processing_status "$(normalize_result "${DEVELOPMENT_PROCESSING_RESULT:-skipped}")" "${DEVELOPMENT_PROCESSING_STATE:-}")"
production_processing_status="$(processing_status "$(normalize_result "${PRODUCTION_PROCESSING_RESULT:-skipped}")" "${PRODUCTION_PROCESSING_STATE:-}")"

for result in "$PREPARE_RESULT" "$DEVELOPMENT_DELIVERY_RESULT" "$PRODUCTION_DELIVERY_RESULT" \
  "$development_processing_status" "$production_processing_status" "$production_review_result" \
  "$DEVELOPMENT_POLICY_RESULT" "$PRODUCTION_POLICY_RESULT"; do
  if [ "$result" = "unassigned" ]; then has_unassigned_job="true"; fi
done

evaluate_processing_status "$run_development_processing" "$DEVELOPMENT_DELIVERY_RESULT" "$development_processing_status"
evaluate_processing_status "$run_production_processing" "$PRODUCTION_DELIVERY_RESULT" "$production_processing_status"
if [ "$run_production_review" = "true" ] &&
   [ "$production_processing_status" = "success" ] &&
   [ "$production_review_result" != "success" ]; then
  has_review_failure="true"
fi
evaluate_delivery_result "$run_development_delivery" "$DEVELOPMENT_DELIVERY_RESULT"
evaluate_delivery_result "$run_production_delivery" "$PRODUCTION_DELIVERY_RESULT"
evaluate_policy_result "$run_development_policy" "$DEVELOPMENT_POLICY_RESULT"
evaluate_policy_result "$run_production_policy" "$PRODUCTION_POLICY_RESULT"

if [ "${RUNNER_ISSUE:-none}" = "retrying" ]; then
  title="⏳ GitHub Runner를 배정받지 못했습니다."
  summary="시작하지 못한 작업을 자동으로 다시 요청합니다. 더 최신 배포가 있으면 요청하지 않습니다."
  color=16705372
elif [ "${RUNNER_ISSUE:-none}" = "exhausted" ]; then
  title="❌ 지금까지 Neki-iOS를 사랑해주셔서 감사합니다."
  summary="GitHub Runner를 배정받지 못했고 자동 재실행을 모두 사용했습니다. 잠시 후 실패한 Job을 다시 실행해 주세요."
  color=15548997
elif [ "$PREPARE_RESULT" != "success" ] || [ "$has_delivery_failure" = "true" ]; then
  title="❌ 지금까지 Neki-iOS를 사랑해주셔서 감사합니다."
  summary="요청한 작업 중 실패한 단계를 확인해 주세요."
  color=15548997
elif [ "$has_unconfirmed_processing" = "true" ]; then
  title="⚠️ 업로드는 완료됐지만 Apple의 처리 완료를 확인하지 못했습니다."
  summary="App Store Connect에서 빌드 상태를 확인한 뒤 실패한 Job만 다시 실행해 주세요."
  color=16705372
elif [ "$has_review_failure" = "true" ]; then
  title="⚠️ 앱 처리는 완료됐지만 App Store 심사 제출을 확인해주세요."
  summary="업로드한 빌드는 정상입니다. 원인을 확인한 뒤 실패한 Job만 다시 실행해 주세요."
  color=16705372
elif [ "$has_setup_failure" = "true" ]; then
  title="⚠️ 앱 처리는 완료됐지만 TestFlight 설정을 확인해주세요."
  summary="업로드한 빌드는 정상입니다. 릴리즈 노트가 반영되지 않았을 수 있으니 실패한 Job만 다시 실행해 주세요."
  color=16705372
elif [ "$has_policy_failure" = "true" ] && [ "$has_delivery_success" = "true" ]; then
  title="⚠️ 앱 배포는 완료됐지만 버전 정책 반영을 확인해주세요."
  summary="앱 처리는 완료됐지만 버전 정책 반영을 확인해야 합니다."
  color=16705372
elif [ "$has_policy_failure" = "true" ]; then
  title="❌ 지금까지 Neki-iOS를 사랑해주셔서 감사합니다."
  summary="버전 정책 반영에 실패했습니다."
  color=15548997
else
  title="✅ 우리 Neki-iOS 정상영업 합니다."
  summary="요청한 단계가 모두 정상적으로 완료되었습니다."
  color=5763719
fi

# 다른 실패와 함께 발생한 미배정은 자동 복구 대상이 아니므로 직접 재실행하도록 안내합니다.
if [ "$has_unassigned_job" = "true" ] && [ "${RUNNER_ISSUE:-}" = "none" ]; then
  summary="$summary Runner를 배정받지 못한 작업은 자동으로 재시도되지 않습니다."
fi

# 실행한 단계만 앱별로 묶어 성공·부분 성공·실패의 원인을 한눈에 구분합니다.
prepare_summary="$(result_line "입력 검증" "$PREPARE_RESULT")"
development_summary=""
production_summary=""

case "${DELIVERY_MODE:-none}" in
  validate) delivery_label="연결 검증" ;;
  deploy) delivery_label="앱 업로드" ;;
  *) delivery_label="앱 처리" ;;
esac

if [ "$run_development_delivery" = "true" ]; then
  development_summary="$(append_result_line "$development_summary" "$delivery_label" "$DEVELOPMENT_DELIVERY_RESULT")"
fi
if [ "$run_production_delivery" = "true" ]; then
  production_summary="$(append_result_line "$production_summary" "$delivery_label" "$PRODUCTION_DELIVERY_RESULT")"
fi
if [ "$run_development_processing" = "true" ]; then
  development_summary="$(append_result_line "$development_summary" "Apple 처리" "$development_processing_status")"
fi
if [ "$run_production_processing" = "true" ]; then
  production_summary="$(append_result_line "$production_summary" "Apple 처리" "$production_processing_status")"
fi
if [ "$run_production_review" = "true" ]; then
  production_summary="$(append_result_line "$production_summary" "심사 제출" "$production_review_result")"
fi
if [ "$run_development_policy" = "true" ]; then
  development_summary="$(append_result_line "$development_summary" "버전 정책" "$DEVELOPMENT_POLICY_RESULT")"
fi
if [ "$run_production_policy" = "true" ]; then
  production_summary="$(append_result_line "$production_summary" "버전 정책" "$PRODUCTION_POLICY_RESULT")"
fi

payload=$(jq -n \
  --arg title "$title" \
  --arg summary "$summary" \
  --arg operation "$OPERATION" \
  --arg target_app "${TARGET_APP:-확인 불가}" \
  --arg versions "${TARGET_VERSIONS:-입력 검증 실패}" \
  --arg update_policy "$UPDATE_POLICY_INPUT" \
  --arg prepare_summary "$prepare_summary" \
  --arg development_summary "$development_summary" \
  --arg production_summary "$production_summary" \
  --arg release_notes "$RELEASE_NOTES" \
  --arg actor "${ACTION_ACTOR:-확인 불가}" \
  --arg actor_url "${ACTION_ACTOR_URL:-}" \
  --arg run_url "${ACTION_RUN_URL:-}" \
  --arg ref_name "${ACTION_REF_NAME:-확인 불가}" \
  --arg run_number "${ACTION_RUN_NUMBER:-?}" \
  --arg run_attempt "${ACTION_RUN_ATTEMPT:-?}" \
  --argjson color "$color" \
  '($release_notes | if length > 1000 then .[0:999] + "…" else . end) as $display_notes |
  ({
    embeds: [({
      title: $title,
      color: $color,
      description: ("**" + $operation + "**\n" + $summary),
      author: ({name: ("실행자 · @" + $actor)} +
        (if $actor_url == "" then {} else {url: $actor_url} end)),
      fields: ([
        {
          name: "📦 작업 대상",
          value: ("**앱** · " + $target_app + "\n**버전** · " + $versions),
          inline: false
        },
        {name: "🧪 입력 검증", value: $prepare_summary, inline: false}
      ] + (if $development_summary == "" then [] else [
        {name: "🟣 Neki-dev", value: $development_summary, inline: false}
      ] end) + (if $production_summary == "" then [] else [
        {name: "🔵 Neki-iOS", value: $production_summary, inline: false}
      ] end) + [
        {
          name: "⚙️ 실행 설정",
          value: ("**업데이트 정책** · " + $update_policy + "\n**브랜치** · `" + $ref_name + "`"),
          inline: false
        }
      ] + (if $display_notes == "" then [] else [
        {name: "📝 릴리즈 노트", value: $display_notes, inline: false}
      ] end)),
      footer: {text: ("Run #" + $run_number + " · Attempt " + $run_attempt)}
    } + (if $run_url == "" then {} else {url: $run_url} end))]
  })')

if [ "${DISCORD_DRY_RUN:-false}" = "true" ]; then
  printf '%s\n' "$payload"
  exit 0
fi

curl --fail-with-body --silent --show-error --retry 2 --connect-timeout 10 --max-time 30 \
  -H "Content-Type: application/json" \
  -X POST \
  -d "$payload" \
  "$DISCORD_WEBHOOK_URL"
