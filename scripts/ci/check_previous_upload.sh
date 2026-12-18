#!/bin/bash

set -euo pipefail

# shellcheck source=scripts/ci/github_api.sh
source "$(dirname "${BASH_SOURCE[0]}")/github_api.sh"

# 같은 실행을 다시 시도할 때 이전 시도가 직접 업로드한 빌드만 재사용합니다.
# 원격의 빌드 번호만 비교하면 그 사이 다른 배포가 올린 빌드를 오인할 수 있습니다.
uploaded_job_id=""
for ((attempt = 1; attempt < GITHUB_RUN_ATTEMPT; attempt++)); do
  uploads="$(github_get --paginate \
    "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/attempts/$attempt/jobs?per_page=100" \
    --jq '.jobs[] | .id as $id | .steps[]? | select(.name == env.UPLOAD_STEP_NAME) | "\($id) \(.conclusion // "unknown")"')"

  while read -r job_id conclusion; do
    case "$conclusion" in
      "" | skipped) ;;
      success)
        # 실패한 Job만 재실행하면 성공한 Job이 이후 시도에도 나타나므로 실제로 업로드한 첫 Job을 사용합니다.
        if [ -z "$uploaded_job_id" ]; then uploaded_job_id="$job_id"; fi
        ;;
      *)
        echo "::error::시도 ${attempt}의 업로드가 '${conclusion}'(으)로 끝나 업로드 여부가 불확실합니다. App Store Connect에서 빌드를 확인한 뒤 새 실행으로 배포해 주세요."
        exit 1
        ;;
    esac
  done <<< "$uploads"
done

if [ -z "$uploaded_job_id" ]; then
  echo "uploaded=false" >> "$GITHUB_OUTPUT"
  exit 0
fi

build_number="$(github_get --paginate "repos/$GITHUB_REPOSITORY/check-runs/$uploaded_job_id/annotations?per_page=100" \
  --jq '.[] | select(.title == env.BUILD_NUMBER_TITLE) | .message')"
if [[ ! "$build_number" =~ ^[1-9][0-9]*$ ]]; then
  echo "::error::이미 업로드된 실행이지만 빌드 번호 기록을 확인하지 못했습니다. 중복 업로드를 막기 위해 중단합니다. App Store Connect에서 빌드를 확인한 뒤 새 실행으로 배포해 주세요."
  exit 1
fi

echo "이전 시도에서 업로드한 빌드 ${build_number}을(를) 재사용합니다."
{
  echo "uploaded=true"
  echo "build_number=$build_number"
} >> "$GITHUB_OUTPUT"
