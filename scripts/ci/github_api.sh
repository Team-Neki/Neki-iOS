#!/bin/bash

# 일시적인 GitHub API 오류가 복구나 중복 업로드 판정을 중단시키지 않도록 조회를 다시 시도합니다.
github_get() {
  local attempt output
  for attempt in 1 2 3; do
    if output="$(gh api "$@")"; then
      printf '%s\n' "$output"
      return 0
    fi
    if [ "$attempt" -lt 3 ]; then sleep "${GITHUB_API_RETRY_SECONDS:-5}"; fi
  done
  return 1
}
