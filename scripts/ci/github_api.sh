#!/bin/bash

# 응답이 없는 호출이 Job 제한 시간까지 이어지지 않도록 시간을 제한합니다.
# macOS Runner에는 timeout이 없을 수 있으며, 이때는 Job의 제한 시간을 따릅니다.
gh_api() {
  if command -v timeout > /dev/null; then
    timeout -k 5 "${GITHUB_API_TIMEOUT_SECONDS:-60}" gh api "$@"
  else
    gh api "$@"
  fi
}

# 일시적인 GitHub API 오류가 복구나 중복 업로드 판정을 중단시키지 않도록 조회를 다시 시도합니다.
# 호출하는 스크립트에 종료 기한이 있으면, 기한이 지난 뒤에는 새로 조회하지 않고 실패를 반환합니다.
github_get() {
  local attempt output
  for attempt in 1 2 3; do
    if [ -n "${GITHUB_API_DEADLINE_SECONDS:-}" ] && [ "$SECONDS" -ge "$GITHUB_API_DEADLINE_SECONDS" ]; then return 1; fi
    if output="$(gh_api "$@")"; then
      printf '%s\n' "$output"
      return 0
    fi
    if [ "$attempt" -lt 3 ]; then sleep "${GITHUB_API_RETRY_SECONDS:-5}"; fi
  done
  return 1
}
