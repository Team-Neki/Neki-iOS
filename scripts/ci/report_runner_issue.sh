#!/bin/bash

set -euo pipefail

# shellcheck source=scripts/ci/runner_assignment.sh
source "$(dirname "${BASH_SOURCE[0]}")/runner_assignment.sh"

streak="$(count_unassigned_streak "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT")"
runner_issue="none"
if [ "$streak" -gt "$MAX_AUTOMATIC_RETRIES" ]; then
  runner_issue="exhausted"
elif [ "$streak" -gt 0 ]; then
  runner_issue="retrying"
fi
echo "runner_issue=$runner_issue" >> "$GITHUB_OUTPUT"
