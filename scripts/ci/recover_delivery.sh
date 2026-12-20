#!/bin/bash

set -euo pipefail

# shellcheck source=scripts/ci/runner_assignment.sh
source "$(dirname "${BASH_SOURCE[0]}")/runner_assignment.sh"

# 재실행은 Runner를 다시 요청할 뿐이므로 부족이 풀릴 시간을 점차 늘려 확보합니다.
read -r -a retry_delays <<< "${RECOVERY_DELAYS_SECONDS:-600 1800 3600}"
poll_seconds="${RECOVERY_POLL_SECONDS:-60}"
run_path="repos/$GITHUB_REPOSITORY/actions/runs/$DELIVERY_RUN_ID"
attempt="$DELIVERY_RUN_ATTEMPT"
# Job 제한(355분)에 걸려 강제 종료되기 전에 다음 Job으로 넘길 여유를 둡니다.
deadline_seconds="${RECOVERY_DEADLINE_SECONDS:-20400}"
# 기한이 지나면 진행 중이던 조회도 재시도를 멈추고 인계하도록 합니다.
GITHUB_API_DEADLINE_SECONDS="$deadline_seconds"
# 재실행을 요청할 시각입니다. 인계받은 Job이 처음부터 다시 기다리지 않도록 함께 전달합니다.
rerun_at="${RECOVERY_RERUN_AT:-}"

# 제한 시간에 가까워지면 현재 시도와 재실행 요청 시각을 다음 Job에 넘기고 종료합니다.
hand_over_at_deadline() {
  if [ "$SECONDS" -lt "$deadline_seconds" ]; then return 0; fi
  if [ "${RECOVERY_CAN_HAND_OVER:-false}" != "true" ]; then
    echo "::error::자동 복구의 최대 감시 시간을 넘겼습니다. 실행 상태를 확인한 뒤 필요하면 실패한 Job을 직접 다시 실행해 주세요."
    exit 1
  fi
  {
    echo "handover_attempt=$attempt"
    echo "rerun_at=$rerun_at"
  } >> "$GITHUB_OUTPUT"
  echo "시도 ${attempt}의 감시를 다음 Job으로 넘깁니다."
  exit 0
}

# 기한이 지나 확인하지 못했다면 다음 Job에 넘기고, 그 외에는 실패로 종료합니다.
stop_unconfirmed() {
  hand_over_at_deadline
  echo "::error::실행 상태나 재실행 요청을 확인하지 못했습니다. 실행 상태를 확인한 뒤 필요하면 실패한 Job을 직접 다시 실행해 주세요."
  exit 1
}

fetch_run_state() {
  github_get "$run_path" --jq '"\(.run_attempt) \(.status) \(.triggering_actor.login)"'
}

is_waiting_state() {
  [[ "$1" == "$attempt completed "* ]]
}

# 이 복구가 요청한 재실행이 접수된 상태인지 확인합니다.
is_own_rerun() {
  [[ "$1" == "$((attempt + 1)) "*" github-actions[bot]" ]]
}

# 더 최신 실행이 있으면 0, 없으면 1, 확인하지 못하면 2를 반환합니다.
has_newer_run() {
  local latest_number
  latest_number="$(github_get "repos/$GITHUB_REPOSITORY/actions/workflows/$DELIVERY_WORKFLOW_ID/runs?per_page=1" \
    --jq '.workflow_runs[0].run_number')" || return 2
  [ "$latest_number" -gt "$DELIVERY_RUN_NUMBER" ]
}

# 대기하는 동안에도 상태를 확인해, 사용자가 재실행하면 다음 복구 Job이 바로 이어받도록 종료합니다.
wait_before_rerun() {
  local remaining step state
  while true; do
    remaining=$((rerun_at - $(date +%s)))
    if [ "$remaining" -le 0 ]; then return 0; fi
    hand_over_at_deadline
    step="$poll_seconds"
    if [ "$step" -lt 1 ] || [ "$step" -gt "$remaining" ]; then step="$remaining"; fi
    sleep "$step"
    state="$(fetch_run_state)" || continue
    if ! is_waiting_state "$state"; then return 1; fi
  done
}

# 접수되면 0, 실패하거나 결과를 알 수 없으면 1, 사용자의 재실행이나 새 배포에 양보하면 2를 반환합니다.
request_rerun() {
  local try state status
  for try in 1 2 3; do
    # 응답만 실패했을 수 있으므로 매번 상태를 확인하고, 알 수 없으면 다시 요청하지 않습니다.
    state="$(fetch_run_state)" || return 1
    if ! is_waiting_state "$state"; then
      if [ "$try" -gt 1 ] && is_own_rerun "$state"; then return 0; fi
      return 2
    fi
    status=0
    has_newer_run || status=$?
    if [ "$status" -eq 0 ]; then return 2; fi
    if [ "$status" -eq 2 ]; then return 1; fi

    if gh_api --method POST "$run_path/rerun-failed-jobs" --silent; then return 0; fi
    sleep "${GITHUB_API_RETRY_SECONDS:-5}"
  done

  state="$(fetch_run_state)" || return 1
  if is_waiting_state "$state"; then return 1; fi
  if is_own_rerun "$state"; then return 0; fi
  return 2
}

# 현재 시도가 끝나면 0, 사용자가 더 새로운 시도를 시작했으면 1을 반환합니다.
# 처리 확인 등 후속 Job도 미배정될 수 있으므로 macOS Job이 시작되어도 끝까지 확인합니다.
wait_for_attempt() {
  local state
  while true; do
    hand_over_at_deadline
    sleep "$poll_seconds"
    state="$(fetch_run_state)" || continue
    # 접수 여부를 확인하지 못하고 인계된 요청이 실제로는 접수된 상황입니다.
    if is_own_rerun "$state"; then
      attempt=$((attempt + 1))
      rerun_at=""
    fi
    if [ "${state%% *}" -gt "$attempt" ]; then return 1; fi
    if is_waiting_state "$state"; then return 0; fi
  done
}

# 이어받은 시도는 아직 실행 중일 수 있으므로 끝날 때까지 먼저 기다립니다.
if [ "${RECOVERY_RESUMED:-false}" = "true" ] && ! wait_for_attempt; then
  echo "사용자가 시작한 재실행이 있어 자동 복구를 종료합니다."
  exit 0
fi

while true; do
  # 앞선 복구 Job을 기다리는 동안 이미 다음 시도로 넘어갔을 수 있습니다.
  state="$(fetch_run_state)" || stop_unconfirmed
  if ! is_waiting_state "$state"; then
    echo "시도 ${attempt} 이후의 재실행이 있어 자동 복구를 종료합니다."
    exit 0
  fi

  streak="$(count_unassigned_streak "$DELIVERY_RUN_ID" "$attempt")" || stop_unconfirmed
  if [ "$streak" -eq 0 ]; then
    echo "시도 ${attempt}은(는) Runner 미배정으로 끝나지 않았으므로 자동 복구를 마칩니다."
    exit 0
  fi
  if [ "$streak" -gt "$MAX_AUTOMATIC_RETRIES" ]; then
    echo "::warning::자동 재실행 ${MAX_AUTOMATIC_RETRIES}회를 모두 사용했습니다. 이후에는 직접 재실행해 주세요."
    exit 0
  fi

  if [ -z "$rerun_at" ]; then rerun_at=$(($(date +%s) + retry_delays[streak - 1])); fi
  echo "Runner 미배정 ${streak}회째: $((rerun_at - $(date +%s)))초 뒤 재실행을 요청합니다."
  if ! wait_before_rerun; then
    echo "대기 중 다른 재실행이 시작되어 자동 복구를 종료합니다."
    exit 0
  fi

  status=0
  request_rerun || status=$?
  if [ "$status" -eq 2 ]; then
    echo "::notice::다른 재실행이나 더 최신 배포 실행이 있어 자동 복구를 종료합니다."
    exit 0
  fi
  if [ "$status" -ne 0 ]; then stop_unconfirmed; fi
  attempt=$((attempt + 1))
  rerun_at=""
  if ! wait_for_attempt; then
    echo "사용자가 시작한 재실행이 있어 자동 복구를 종료합니다."
    exit 0
  fi
done
