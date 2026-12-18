#!/bin/bash

set -euo pipefail

# GitHub API를 호출하지 않도록 gh를 시나리오별 응답으로 대체합니다.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/bin"

cat > "$WORK/bin/gh" <<'GH'
#!/bin/bash
set -euo pipefail
# 일시 오류: 남은 횟수만큼 조회를 실패시킵니다.
if [ -s "$FIXTURE/get_failures" ] && [[ " $* " != *" POST "* ]]; then
  left="$(cat "$FIXTURE/get_failures")"
  if [ "$left" -gt 0 ]; then echo $((left - 1)) > "$FIXTURE/get_failures"; exit 1; fi
fi
filter=""
path=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --jq) filter="$2"; shift ;;
    repos/*) path="$1" ;;
  esac
  shift
done
case "$path" in
  */rerun-failed-jobs)
    if [ -f "$FIXTURE/post_rejected" ]; then exit 1; fi
    next=$(($(cat "$FIXTURE/current") + 1))
    echo "$next" > "$FIXTURE/current"
    echo "$next" >> "$FIXTURE/reruns"
    # 재실행 직후 사용자가 더 새로운 시도를 시작한 상황입니다.
    if [ -f "$FIXTURE/takeover" ]; then echo $((next + 1)) > "$FIXTURE/current"; fi
    if [ -f "$FIXTURE/post_response_lost" ]; then exit 1; fi
    exit 0
    ;;
  */attempts/*/jobs*) attempt="${path#*/attempts/}"; file="$FIXTURE/jobs_${attempt%%/*}.json" ;;
  */check-runs/*)
    id="${path#*/check-runs/}"
    file="$FIXTURE/annotations_${id%%/*}.json"
    # 주석이 늦게 조회되는 상황입니다.
    if [ -f "$FIXTURE/annotation_lag" ]; then rm "$FIXTURE/annotation_lag"; echo '[]' > "$FIXTURE/empty.json"; file="$FIXTURE/empty.json"; fi
    ;;
  */workflows/*) file="$FIXTURE/latest.json" ;;
  */actions/runs/*)
    printf '{"run_attempt":%s,"status":"completed"}' "$(cat "$FIXTURE/current")" > "$FIXTURE/run.json"
    file="$FIXTURE/run.json"
    ;;
esac
jq -r "$filter" "$file"
GH
chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH" GITHUB_REPOSITORY=owner/repo GITHUB_RUN_ID=1 GITHUB_RUN_ATTEMPT=1
export UPLOAD_STEP_NAME="Neki-iOS App Store Connect 업로드" BUILD_NUMBER_TITLE="Neki-iOS 업로드 빌드 번호"
export DELIVERY_RUN_ID=1 DELIVERY_RUN_NUMBER=10 DELIVERY_RUN_ATTEMPT=1 DELIVERY_WORKFLOW_ID=5
export RECOVERY_DELAYS_SECONDS="0 0 0" RECOVERY_POLL_SECONDS=0 GITHUB_API_RETRY_SECONDS=0

fixture() {
  FIXTURE="$(mktemp -d "$WORK/case.XXXX")"
  export FIXTURE GITHUB_OUTPUT="$FIXTURE/output"
  touch "$GITHUB_OUTPUT" "$FIXTURE/reruns"
  echo 1 > "$FIXTURE/current"
  echo '{"workflow_runs":[{"run_number":10}]}' > "$FIXTURE/latest.json"
  echo '[{"annotation_level":"notice","message":"Due to capacity constraints"},{"annotation_level":"failure","message":"The job was not acquired by Runner of type hosted even after multiple attempts"}]' > "$FIXTURE/annotations_7.json"
  echo '[{"annotation_level":"failure","message":"The run was canceled by @user."}]' > "$FIXTURE/annotations_8.json"
}
jobs() { echo "{\"jobs\":[$2]}" > "$FIXTURE/jobs_$1.json"; }
unassigned='{"id":7,"conclusion":"cancelled","labels":["macos-latest"],"steps":[]}'
user_cancelled='{"id":8,"conclusion":"cancelled","labels":["macos-latest"],"steps":[]}'
build_failure='{"id":9,"conclusion":"failure","labels":["macos-latest"],"steps":[{"name":"build","conclusion":"failure"}]}'
passed='{"id":3,"conclusion":"success","labels":["macos-latest"],"steps":[{"name":"build","conclusion":"success"}]}'
upload() { echo "{\"id\":${2:-4},\"conclusion\":\"failure\",\"labels\":[\"macos-latest\"],\"steps\":[{\"name\":\"$UPLOAD_STEP_NAME\",\"conclusion\":$1}]}"; }

expect() {
  if [ "$2" != "$3" ]; then
    echo "$1: expected '$3', got '$2'" >&2
    exit 1
  fi
}
recover() { "$SCRIPT_DIR/recover_delivery.sh" > "$FIXTURE/log"; tr '\n' ' ' < "$FIXTURE/reruns"; }

fixture; jobs 1 "$passed,$unassigned"; jobs 2 "$passed"
expect "recovers after one rerun" "$(recover)" "2 "
fixture; for n in 1 2 3 4; do jobs "$n" "$unassigned"; done
expect "stops after three reruns" "$(recover)" "2 3 4 "
fixture; jobs 1 "$user_cancelled"
expect "ignores user cancellation" "$(recover)" ""
fixture; jobs 1 "$build_failure"
expect "ignores build failure" "$(recover)" ""
fixture; jobs 1 "$unassigned,$build_failure"
expect "ignores mixed failure" "$(recover)" ""
fixture; jobs 1 "$unassigned"; echo '{"workflow_runs":[{"run_number":11}]}' > "$FIXTURE/latest.json"
expect "yields to newer delivery" "$(recover)" ""
fixture; jobs 1 "$unassigned"; echo 2 > "$FIXTURE/current"
expect "yields to manual rerun" "$(recover)" ""

fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; echo 2 > "$FIXTURE/get_failures"
expect "survives transient API errors" "$(recover)" "2 "
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; touch "$FIXTURE/annotation_lag"
expect "waits for late annotations" "$(recover)" "2 "
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; touch "$FIXTURE/post_response_lost"
expect "does not repeat an accepted rerun" "$(recover)" "2 "
fixture; jobs 1 "$unassigned"; touch "$FIXTURE/takeover"
expect "yields to a user rerun while watching" "$(recover)" "2 "
fixture; jobs 1 "$unassigned"; touch "$FIXTURE/post_rejected"
if "$SCRIPT_DIR/recover_delivery.sh" > "$FIXTURE/log" 2>&1; then echo "rejected rerun must fail" >&2; exit 1; fi
grep -q '직접 다시 실행' "$FIXTURE/log"
# 업로드 후 처리 확인 Job이 미배정된 경우도 같은 기준으로 복구합니다.
processing_unassigned='{"id":7,"conclusion":"cancelled","labels":["ubuntu-latest"],"steps":[]}'
skipped='{"id":6,"conclusion":"skipped","labels":["ubuntu-latest"],"steps":[]}'
running='{"id":5,"conclusion":null,"labels":["ubuntu-latest"],"steps":[]}'
fixture; jobs 1 "$unassigned"; jobs 2 "$passed,$processing_unassigned,$skipped"; jobs 3 "$passed"
expect "recovers an unassigned follow-up job" "$(recover)" "2 3 "

report() { GITHUB_RUN_ATTEMPT="$1" "$SCRIPT_DIR/report_runner_issue.sh"; cat "$GITHUB_OUTPUT"; }
fixture; jobs 1 "$unassigned"
expect "reports retrying" "$(report 1)" "runner_issue=retrying"
fixture; jobs 1 "$passed,$unassigned,$skipped,$running"
expect "ignores the running notification job" "$(report 1)" "runner_issue=retrying"
fixture; jobs 1 "$passed,$skipped,$running"
expect "reports none on success" "$(report 1)" "runner_issue=none"
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; jobs 3 "$unassigned"
expect "resets the streak after an assigned attempt" "$(report 3)" "runner_issue=retrying"
fixture; for n in 1 2 3 4; do jobs "$n" "$unassigned"; done
expect "reports exhausted" "$(report 4)" "runner_issue=exhausted"
fixture; jobs 1 "$user_cancelled"
expect "reports none" "$(report 1)" "runner_issue=none"

check_upload() {
  if GITHUB_RUN_ATTEMPT="$1" "$SCRIPT_DIR/check_previous_upload.sh" > "$FIXTURE/log"; then
    tr '\n' ' ' < "$GITHUB_OUTPUT"
  else
    echo blocked
  fi
}
fixture
expect "first attempt" "$(check_upload 1)" "uploaded=false "
fixture; jobs 1 "$unassigned"
expect "never started" "$(check_upload 2)" "uploaded=false "
fixture; jobs 1 "$(upload '"skipped"')"
expect "upload skipped" "$(check_upload 2)" "uploaded=false "
capacity_notice='{"title":"","message":"macOS runners may experience longer queue times."}'
record() { echo "[$capacity_notice,{\"title\":\"$BUILD_NUMBER_TITLE\",\"message\":\"$2\"}]" > "$FIXTURE/annotations_$1.json"; }
fixture; jobs 1 "$(upload '"success"')"; record 4 12
expect "reuses own upload" "$(check_upload 2)" "uploaded=true build_number=12 "
fixture; jobs 1 "$(upload '"success"')"; jobs 2 "$(upload '"skipped"' 5)"; record 4 12
expect "reuses upload after repeated full reruns" "$(check_upload 3)" "uploaded=true build_number=12 "
fixture; jobs 1 "$(upload '"success"')"; jobs 2 "$(upload '"success"' 5)"; record 4 12; echo '[]' > "$FIXTURE/annotations_5.json"
expect "uses the job that uploaded" "$(check_upload 3)" "uploaded=true build_number=12 "
fixture; jobs 1 "$unassigned"; jobs 2 "$(upload '"success"')"; record 4 12
expect "reuses upload of a later attempt" "$(check_upload 3)" "uploaded=true build_number=12 "
fixture; jobs 1 "$(upload '"success"')"; echo "[$capacity_notice]" > "$FIXTURE/annotations_4.json"
expect "missing record" "$(check_upload 2)" "blocked"
fixture; jobs 1 "$(upload '"success"')"; record 4 ""
expect "invalid record" "$(check_upload 2)" "blocked"
fixture; jobs 1 "$(upload '"success"')"; record 4 12; echo 2 > "$FIXTURE/get_failures"
expect "upload lookup survives transient errors" "$(check_upload 2)" "uploaded=true build_number=12 "
fixture; jobs 1 "$(upload '"success"')"; record 4 12; echo 9 > "$FIXTURE/get_failures"
expect "upload lookup blocks on persistent errors" "$(check_upload 2)" "blocked"
fixture; jobs 1 "$(upload '"success"')"; jobs 2 "$unassigned"; record 4 2
expect "reuses upload after an unassigned rerun" "$(check_upload 3)" "uploaded=true build_number=2 "
fixture; jobs 1 "$(upload '"cancelled"')"
expect "interrupted upload" "$(check_upload 2)" "blocked"
fixture; jobs 1 "$(upload null)"
expect "unknown upload" "$(check_upload 2)" "blocked"

echo "Delivery recovery: all scenarios passed"
