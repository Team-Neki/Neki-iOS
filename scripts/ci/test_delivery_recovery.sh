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
# 응답 없이 멈춘 조회입니다.
if [ -f "$FIXTURE/get_hangs" ] && [[ " $* " != *" POST "* ]]; then rm "$FIXTURE/get_hangs"; exec sleep 20; fi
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
    echo post >> "$FIXTURE/posts"
    # 요청이 실패하는 동안 사용자의 재실행, 새 배포, 조회 장애가 발생한 상황입니다.
    if [ -f "$FIXTURE/user_rerun_on_post" ]; then echo 2 > "$FIXTURE/current"; echo user > "$FIXTURE/actor"; exit 1; fi
    if [ -f "$FIXTURE/newer_run_on_post" ]; then echo '{"workflow_runs":[{"run_number":11}]}' > "$FIXTURE/latest.json"; exit 1; fi
    if [ -f "$FIXTURE/outage_on_post" ]; then echo 99 > "$FIXTURE/get_failures"; exit 1; fi
    if [ -f "$FIXTURE/post_rejected" ]; then exit 1; fi
    next=$(($(cat "$FIXTURE/current") + 1))
    echo "$next" > "$FIXTURE/current"
    echo 'github-actions[bot]' > "$FIXTURE/actor"
    echo "$next" >> "$FIXTURE/reruns"
    # 재실행 직후 사용자가 더 새로운 시도를 시작한 상황입니다.
    if [ -f "$FIXTURE/takeover" ]; then echo $((next + 1)) > "$FIXTURE/current"; echo user > "$FIXTURE/actor"; fi
    if [ -f "$FIXTURE/running_after_post" ]; then echo 999 > "$FIXTURE/running_polls"; fi
    # 요청은 접수되었지만 응답 없이 멈춘 상황입니다.
    if [ -f "$FIXTURE/post_hangs" ]; then rm "$FIXTURE/post_hangs"; exec sleep 20; fi
    if [ -f "$FIXTURE/post_response_lost" ]; then exit 1; fi
    exit 0
    ;;
  */attempts/*/jobs*) attempt="${path#*/attempts/}"; file="$FIXTURE/jobs_${attempt%%/*}.json" ;;
  */check-runs/*)
    id="${path#*/check-runs/}"
    file="$FIXTURE/annotations_${id%%/*}.json"
    # 주석이 늦게 조회되는 상황입니다.
    if [ -f "$FIXTURE/annotation_lag" ]; then rm "$FIXTURE/annotation_lag"; echo '[]' > "$FIXTURE/empty.json"; file="$FIXTURE/empty.json"; fi
    # 다른 실패 주석이 먼저, 미배정 주석이 나중에 조회되는 상황입니다.
    if [ -f "$FIXTURE/annotation_split" ]; then
      rm "$FIXTURE/annotation_split"
      echo '[{"annotation_level":"failure","message":"The operation was canceled."}]' > "$FIXTURE/partial.json"
      file="$FIXTURE/partial.json"
    fi
    ;;
  */workflows/*) file="$FIXTURE/latest.json" ;;
  */actions/runs/*)
    # 이어받은 시도가 실행 중인 상황입니다. 남은 횟수만큼 실행 중으로 응답합니다.
    status=completed
    if [ -s "$FIXTURE/running_polls" ] && [ "$(cat "$FIXTURE/running_polls")" -gt 0 ]; then
      status=in_progress
      echo $(($(cat "$FIXTURE/running_polls") - 1)) > "$FIXTURE/running_polls"
    fi
    printf '{"run_attempt":%s,"status":"%s","triggering_actor":{"login":"%s"}}' "$(cat "$FIXTURE/current")" "$status" "$(cat "$FIXTURE/actor")" > "$FIXTURE/run.json"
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
  echo user > "$FIXTURE/actor"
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
# 하위 스크립트의 실패가 출력 비교에 가려지지 않도록 종료 상태를 결과에 포함합니다.
recover() {
  "$SCRIPT_DIR/recover_delivery.sh" > "$FIXTURE/log" || { echo "exit=$?"; return; }
  tr '\n' ' ' < "$FIXTURE/reruns"
}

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
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; touch "$FIXTURE/annotation_split"
expect "waits for an unassigned annotation after another failure" "$(recover)" "2 "
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; touch "$FIXTURE/post_response_lost"
expect "does not repeat an accepted rerun" "$(recover)" "2 "
fixture; jobs 1 "$unassigned"; touch "$FIXTURE/takeover"
expect "yields to a user rerun while watching" "$(recover)" "2 "
fixture; jobs 1 "$unassigned"; touch "$FIXTURE/post_rejected"
expect "reports a rejected rerun" "$(recover)" "exit=1"
grep -q '직접 다시 실행' "$FIXTURE/log"
posts() { wc -l < "$FIXTURE/posts" | tr -d ' '; }
fixture; jobs 1 "$unassigned"; jobs 2 "$unassigned"; touch "$FIXTURE/user_rerun_on_post"
expect "yields when the user reruns during a failed request" "$(recover)" ""
expect "does not request again after a user rerun" "$(posts)" "1"
fixture; jobs 1 "$unassigned"; touch "$FIXTURE/newer_run_on_post"
expect "yields to a newer delivery before retrying" "$(recover)" ""
expect "does not request again after a newer delivery" "$(posts)" "1"
fixture; jobs 1 "$unassigned"; touch "$FIXTURE/outage_on_post"
expect "fails when the request result is unknown" "$(recover)" "exit=1"
expect "does not request again in an unknown state" "$(posts)" "1"
fixture; jobs 1 "$unassigned"; jobs 2 "$unassigned"; jobs 3 "$passed"; echo 2 > "$FIXTURE/current"
expect "hands over to the next recovery job" "$(DELIVERY_RUN_ATTEMPT=2 recover)" "3 "
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"
expect "waits before requesting" "$(RECOVERY_DELAYS_SECONDS="1 1 1" recover)" "2 "
fixture; jobs 1 "$unassigned"
output() { sed -n "s/^$1=//p" "$GITHUB_OUTPUT"; }
before="$(date +%s)"
expect "hands over while waiting to request" "$(RECOVERY_DELAYS_SECONDS="60 60 60" RECOVERY_POLL_SECONDS=1 RECOVERY_DEADLINE_SECONDS=3 RECOVERY_CAN_HAND_OVER=true recover)" ""
expect "passes the current attempt" "$(output handover_attempt)" "1"
rerun_at="$(output rerun_at)"
if [ "$rerun_at" -lt $((before + 60)) ] || [ "$rerun_at" -gt $(($(date +%s) + 60)) ]; then echo "unexpected rerun time: $rerun_at" >&2; exit 1; fi
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; started="$SECONDS"
expect "resumes the remaining wait" "$(RECOVERY_DELAYS_SECONDS="60 60 60" RECOVERY_RERUN_AT=$(($(date +%s) + 2)) RECOVERY_RESUMED=true recover)" "2 "
if [ $((SECONDS - started)) -ge 30 ]; then echo "the full delay was applied again" >&2; exit 1; fi
fixture; jobs 1 "$unassigned"; touch "$FIXTURE/running_after_post"
expect "hands over while watching a rerun" "$(RECOVERY_POLL_SECONDS=1 RECOVERY_DEADLINE_SECONDS=3 RECOVERY_CAN_HAND_OVER=true recover)" "2 "
expect "passes the rerun attempt" "$(output handover_attempt)" "2"
expect "does not pass a used rerun time" "$(output rerun_at)" ""
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; touch "$FIXTURE/get_hangs"
expect "retries a hanging query" "$(GITHUB_API_TIMEOUT_SECONDS=2 recover)" "2 "
fixture; jobs 1 "$unassigned"; jobs 2 "$passed"; touch "$FIXTURE/post_hangs"
expect "confirms a hanging request before retrying" "$(GITHUB_API_TIMEOUT_SECONDS=2 recover)" "2 "
expect "does not repeat a hanging request" "$(posts)" "1"
# 응답이 멈춘 채 기한을 넘겨도 인계하고, 다음 Job은 접수된 재실행을 사용자의 개입으로 오인하지 않아야 합니다.
fixture; jobs 1 "$unassigned"; jobs 2 "$unassigned"; jobs 3 "$passed"; touch "$FIXTURE/post_hangs"
expect "hands over after a hanging request" "$(GITHUB_API_TIMEOUT_SECONDS=4 RECOVERY_DEADLINE_SECONDS=4 RECOVERY_CAN_HAND_OVER=true recover)" "2 "
expect "passes the unconfirmed attempt" "$(output handover_attempt)" "1"
expect "continues the accepted rerun" "$(RECOVERY_RERUN_AT="$(output rerun_at)" RECOVERY_RESUMED=true recover)" "2 3 "
expect "requests once per attempt" "$(posts)" "2"
fixture; jobs 1 "$unassigned"; jobs 2 "$unassigned"; jobs 3 "$passed"; echo 2 > "$FIXTURE/current"; echo 3 > "$FIXTURE/running_polls"
expect "resumes a running attempt" "$(DELIVERY_RUN_ATTEMPT=2 RECOVERY_RESUMED=true recover)" "3 "
fixture; for n in 1 2 3 4; do jobs "$n" "$unassigned"; done; echo 3 > "$FIXTURE/current"
expect "keeps the retry limit after handover" "$(DELIVERY_RUN_ATTEMPT=3 RECOVERY_RESUMED=true recover)" "4 "
fixture; jobs 1 "$unassigned"; echo 2 > "$FIXTURE/current"
expect "resumed job yields to a user rerun" "$(RECOVERY_RESUMED=true recover)" ""
fixture; jobs 1 "$unassigned"
expect "last job reports the deadline" "$(RECOVERY_RESUMED=true RECOVERY_DEADLINE_SECONDS=0 recover)" "exit=1"
# 업로드 후 처리 확인 Job이 미배정된 경우도 같은 기준으로 복구합니다.
processing_unassigned='{"id":7,"conclusion":"cancelled","labels":["ubuntu-latest"],"steps":[]}'
skipped='{"id":6,"conclusion":"skipped","labels":["ubuntu-latest"],"steps":[]}'
running='{"id":5,"conclusion":null,"labels":["ubuntu-latest"],"steps":[]}'
fixture; jobs 1 "$unassigned"; jobs 2 "$passed,$processing_unassigned,$skipped"; jobs 3 "$passed"
expect "recovers an unassigned follow-up job" "$(recover)" "2 3 "

report() {
  GITHUB_RUN_ATTEMPT="$1" "$SCRIPT_DIR/report_runner_issue.sh" || { echo "exit=$?"; return; }
  cat "$GITHUB_OUTPUT"
}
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
