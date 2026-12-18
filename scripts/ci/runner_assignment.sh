#!/bin/bash

# Runner 미배정 판정을 알림과 자동 복구가 같은 기준으로 사용하기 위한 공통 함수입니다.

# shellcheck source=scripts/ci/github_api.sh
source "$(dirname "${BASH_SOURCE[0]}")/github_api.sh"

MAX_AUTOMATIC_RETRIES=3
UNASSIGNED_MESSAGE="was not acquired by Runner"

# Job이 끝난 직후에는 주석의 일부만 조회될 수 있어 미배정 메시지가 없으면 잠시 후 다시 확인합니다.
fetch_job_annotations() {
  local job_id="$1"
  local attempt annotations
  for attempt in 1 2 3; do
    annotations="$(github_get --paginate "repos/$GITHUB_REPOSITORY/check-runs/$job_id/annotations?per_page=100" \
      --jq '.[] | select(.annotation_level == "failure") | .message')" || return 1
    if [[ "$annotations" == *"$UNASSIGNED_MESSAGE"* ]] || [ "$attempt" -eq 3 ]; then break; fi
    sleep "${GITHUB_API_RETRY_SECONDS:-5}"
  done
  printf '%s\n' "$annotations"
}

# 성공하지 못한 Job이 모두 "단계를 하나도 실행하지 못한 미배정"일 때만 성공합니다.
# 사용자가 대기 중 취소한 Job도 단계가 없으므로 GitHub의 미배정 메시지까지 확인합니다.
attempt_is_unassigned() {
  local run_id="$1"
  local attempt="$2"
  local failed_jobs job_id step_count annotations

  # 문서에 없는 결과값이 전달될 수 있어 실패 목록이 아니라 정상 결과를 제외하는 방식으로 찾습니다.
  failed_jobs="$(github_get --paginate \
    "repos/$GITHUB_REPOSITORY/actions/runs/$run_id/attempts/$attempt/jobs?per_page=100" \
    --jq '.jobs[] | select(.conclusion != null and (.conclusion | IN("success", "skipped", "neutral") | not)) | "\(.id) \(.steps | length)"')" || return 2
  if [ -z "$failed_jobs" ]; then return 1; fi

  while read -r job_id step_count; do
    if [ "$step_count" != "0" ]; then return 1; fi
    annotations="$(fetch_job_annotations "$job_id")" || return 2
    if [[ "$annotations" != *"$UNASSIGNED_MESSAGE"* ]]; then return 1; fi
  done <<< "$failed_jobs"
}

# 지정한 시도부터 거꾸로 연속된 미배정 횟수를 출력합니다.
count_unassigned_streak() {
  local run_id="$1"
  local attempt="$2"
  local streak=0
  local status

  while [ "$attempt" -ge 1 ]; do
    status=0
    attempt_is_unassigned "$run_id" "$attempt" || status=$?
    if [ "$status" -eq 2 ]; then return 2; fi
    if [ "$status" -ne 0 ]; then break; fi
    streak=$((streak + 1))
    attempt=$((attempt - 1))
  done
  echo "$streak"
}
