#!/bin/bash

set -euo pipefail

payload=$(jq -n \
  --arg app "$TARGET_APP" \
  --arg version "$MARKETING_VERSION($BUILD_NUMBER)" \
  --arg run_url "$ACTION_RUN_URL" \
  '{embeds: [{
    title: "⏳ Apple의 빌드 처리가 지연되고 있습니다.",
    color: 16705372,
    url: $run_url,
    description: ("**" + $app + " " + $version + "**\n업로드는 완료됐습니다. 처리 상태를 최대 60분까지 계속 확인합니다.")
  }]}')

if [ "${DISCORD_DRY_RUN:-false}" = "true" ]; then
  printf '%s\n' "$payload"
  exit 0
fi

curl --fail-with-body --silent --show-error --retry 2 --connect-timeout 10 --max-time 30 \
  -H "Content-Type: application/json" \
  -X POST \
  -d "$payload" \
  "$DISCORD_WEBHOOK_URL"
