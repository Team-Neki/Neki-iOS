#!/bin/bash

set -euo pipefail

# 같은 실행을 다시 시도할 때 이전 시도가 직접 업로드한 빌드만 재사용합니다.
# 원격의 빌드 번호만 비교하면 그 사이 다른 배포가 올린 빌드를 오인할 수 있습니다.
uploaded="false"
for ((attempt = 1; attempt < GITHUB_RUN_ATTEMPT; attempt++)); do
  conclusions="$(gh api --paginate \
    "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/attempts/$attempt/jobs?per_page=100" \
    --jq '.jobs[].steps[]? | select(.name == env.UPLOAD_STEP_NAME) | .conclusion // "unknown"')"

  while read -r conclusion; do
    case "$conclusion" in
      "" | skipped) ;;
      success) uploaded="true" ;;
      *)
        echo "::error::시도 ${attempt}의 업로드가 '${conclusion}'(으)로 끝나 업로드 여부가 불확실합니다. App Store Connect에서 빌드를 확인한 뒤 새 실행으로 배포해 주세요."
        exit 1
        ;;
    esac
  done <<< "$conclusions"
done

if [ "$uploaded" = "false" ]; then
  echo "uploaded=false" >> "$GITHUB_OUTPUT"
  exit 0
fi

record_directory="$(mktemp -d)"
if ! gh run download "$GITHUB_RUN_ID" --repo "$GITHUB_REPOSITORY" \
  --name "$UPLOAD_RECORD_NAME" --dir "$record_directory"; then
  echo "::error::이미 업로드된 실행이지만 빌드 번호 기록을 찾지 못했습니다. 중복 업로드를 막기 위해 중단합니다. App Store Connect에서 빌드를 확인해 주세요."
  exit 1
fi
build_number="$(cat "$record_directory/build_number")"
if [[ ! "$build_number" =~ ^[1-9][0-9]*$ ]]; then
  echo "::error::업로드 기록의 빌드 번호가 올바르지 않습니다"
  exit 1
fi

echo "이전 시도에서 업로드한 빌드 ${build_number}을(를) 재사용합니다."
{
  echo "uploaded=true"
  echo "build_number=$build_number"
} >> "$GITHUB_OUTPUT"
