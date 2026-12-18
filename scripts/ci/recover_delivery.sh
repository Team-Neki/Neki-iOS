#!/bin/bash

set -euo pipefail

# shellcheck source=scripts/ci/runner_assignment.sh
source "$(dirname "${BASH_SOURCE[0]}")/runner_assignment.sh"

# 재실행은 Runner를 다시 요청할 뿐이므로 부족이 풀릴 시간을 점차 늘려 확보합니다.
read -r -a retry_delays <<< "${RECOVERY_DELAYS_SECONDS:-600 1800 3600}"
poll_seconds="${RECOVERY_POLL_SECONDS:-60}"
run_path="repos/$GITHUB_REPOSITORY/actions/runs/$DELIVERY_RUN_ID"
attempt="$DELIVERY_RUN_ATTEMPT"

# 새 시도가 끝나면 0, macOS Job이 모두 시작되어 더 지켜볼 필요가 없으면 1을 반환합니다.
wait_for_attempt() {
  local state jobs
  while true; do
    sleep "$poll_seconds"
    state="$(gh api "$run_path" --jq '"\(.run_attempt) \(.status)"')" || continue
    if [ "$state" = "$attempt completed" ]; then return 0; fi
    if [ "${state%% *}" != "$attempt" ]; then continue; fi

    jobs="$(gh api --paginate "$run_path/attempts/$attempt/jobs?per_page=100" \
      --jq '.jobs[] | select((.labels | index("macos-latest")) and .conclusion != "skipped") | (.steps | length)')" || continue
    if [ -n "$jobs" ] && ! grep -qx '0' <<< "$jobs"; then return 1; fi
  done
}

while true; do
  streak="$(count_unassigned_streak "$DELIVERY_RUN_ID" "$attempt")"
  if [ "$streak" -eq 0 ]; then
    echo "Runner 미배정으로만 실패한 실행이 아니므로 자동 재실행하지 않습니다."
    exit 0
  fi
  if [ "$streak" -gt "$MAX_AUTOMATIC_RETRIES" ]; then
    echo "::warning::자동 재실행 ${MAX_AUTOMATIC_RETRIES}회를 모두 사용했습니다. 이후에는 직접 재실행해 주세요."
    exit 0
  fi

  delay="${retry_delays[$((streak - 1))]}"
  echo "Runner 미배정 ${streak}회째: ${delay}초 뒤 재실행을 요청합니다."
  sleep "$delay"

  # 기다리는 동안 사용자가 재실행했거나 새 배포를 시작했다면 오래된 요청을 되살리지 않습니다.
  state="$(gh api "$run_path" --jq '"\(.run_attempt) \(.status)"')"
  if [ "$state" != "$attempt completed" ]; then
    echo "이미 다른 재실행이 시작되어 자동 복구를 종료합니다."
    exit 0
  fi
  latest_number="$(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/$DELIVERY_WORKFLOW_ID/runs?per_page=1" \
    --jq '.workflow_runs[0].run_number')"
  if [ "$latest_number" -gt "$DELIVERY_RUN_NUMBER" ]; then
    echo "::notice::더 최신 배포 실행이 있어 자동 복구를 종료합니다."
    exit 0
  fi

  gh api --method POST "$run_path/rerun-failed-jobs" --silent
  attempt=$((attempt + 1))
  if ! wait_for_attempt; then
    echo "Runner가 배정되어 자동 복구를 마칩니다."
    exit 0
  fi
done
