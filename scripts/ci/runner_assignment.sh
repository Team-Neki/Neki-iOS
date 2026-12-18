#!/bin/bash

# Runner 미배정 판정을 알림과 자동 복구가 같은 기준으로 사용하기 위한 공통 함수입니다.

MAX_AUTOMATIC_RETRIES=3

# 실패·취소된 Job이 모두 "단계를 하나도 실행하지 못한 미배정"일 때만 성공합니다.
# 사용자가 대기 중 취소한 Job도 단계가 없으므로 GitHub의 미배정 메시지까지 확인합니다.
attempt_is_unassigned() {
  local run_id="$1"
  local attempt="$2"
  local failed_jobs job_id step_count annotations

  failed_jobs="$(gh api --paginate \
    "repos/$GITHUB_REPOSITORY/actions/runs/$run_id/attempts/$attempt/jobs?per_page=100" \
    --jq '.jobs[] | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out") | "\(.id) \(.steps | length)"')" || return 2
  if [ -z "$failed_jobs" ]; then return 1; fi

  while read -r job_id step_count; do
    if [ "$step_count" != "0" ]; then return 1; fi
    annotations="$(gh api "repos/$GITHUB_REPOSITORY/check-runs/$job_id/annotations" --jq '.[].message')" || return 2
    if [[ "$annotations" != *"was not acquired by Runner"* ]]; then return 1; fi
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
