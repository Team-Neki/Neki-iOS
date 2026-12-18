# frozen_string_literal: true

require_relative "../../fastlane/build_processing"

def snapshot(upload: "COMPLETE", processing: "VALID", internal: "READY_FOR_BETA_TESTING", external: "PROCESSING")
  BuildProcessing::Snapshot.new(
    upload_state: upload, processing_state: processing, internal_state: internal, external_state: external
  )
end

def expect(scenario, actual, expected)
  abort "#{scenario}: expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
end

def evaluate(testflight: true, **states)
  BuildProcessing.evaluate(snapshot(**states), require_internal_testing: testflight)
end

expect("external processing is ignored", evaluate, :ready)
expect("in beta testing", evaluate(internal: "IN_BETA_TESTING"), :ready)
expect("processing", evaluate(processing: "PROCESSING"), :pending)
expect("not listed", evaluate(upload: nil, processing: nil, internal: nil), :pending)
expect("internal processing", evaluate(internal: "PROCESSING"), :pending)
expect("missing beta detail", evaluate(internal: nil), :pending)
expect("review ignores internal state", evaluate(testflight: false, internal: "PROCESSING"), :ready)
expect("upload failed", evaluate(upload: "FAILED", processing: nil), :failed)
%w[FAILED INVALID].each { |state| expect(state, evaluate(processing: state), :failed) }
%w[PROCESSING_EXCEPTION MISSING_EXPORT_COMPLIANCE EXPIRED].each do |state|
  expect(state, evaluate(internal: state), :failed)
end

# 실제로 기다리지 않도록 시계와 대기를 주입합니다.
def simulate(&fetch)
  now = 0
  notices = []
  result = BuildProcessing.wait(
    require_internal_testing: true,
    log: ->(_) {},
    on_delay: -> { notices << now },
    clock: -> { now },
    sleeper: ->(seconds) { now += seconds }
  ) { fetch.call(now) }
  [result, notices, now]
end

pending = snapshot(processing: "PROCESSING")
expect("normal", simulate { |now| now < 240 ? pending : snapshot }, [:ready, [], 240])
expect("delayed", simulate { |now| now < 1200 ? pending : snapshot }, [:ready, [900], 1200])
expect("unconfirmed", simulate { pending }, [:unconfirmed, [900], 3600])
expect("confirmed by the final query", simulate { |now| now < 3600 ? pending : snapshot }, [:ready, [900], 3600])
expect("transient errors", simulate { |now| now < 120 ? raise("503") : snapshot }, [:ready, [], 120])

calls = 0
begin
  simulate { calls += 1; raise "503" }
  abort "persistent errors must be raised"
rescue RuntimeError
  expect("persistent error calls", calls, BuildProcessing::MAX_CONSECUTIVE_ERRORS)
end

calls = 0
begin
  simulate { calls += 1; raise "A required agreement is missing or has expired." }
  abort "agreement errors must be raised"
rescue RuntimeError
  expect("agreement error calls", calls, 1)
end

expect("outage under ten minutes", simulate { |now| now < 540 ? raise("503") : snapshot }, [:ready, [], 540])

ProgramLicenseAgreementUpdated = Class.new(StandardError)
expect("agreement class", BuildProcessing.agreement_error?(ProgramLicenseAgreementUpdated.new("x")), true)
expect("other error", BuildProcessing.agreement_error?(StandardError.new("503")), false)

expect("no upload", BuildProcessing.select_upload_state([]), nil)
expect("failed upload", BuildProcessing.select_upload_state(["FAILED"]), "FAILED")
expect("prefers active upload", BuildProcessing.select_upload_state(%w[FAILED COMPLETE]), "COMPLETE")

def review(state, selected)
  BuildProcessing.review_action(version_state: state, selected_build: selected, build_number: "2")
end
expect("new version", review(nil, nil), :submit)
expect("editable version", review("PREPARE_FOR_SUBMISSION", "1"), :submit)
expect("rejected version", review("REJECTED", "2"), :submit)
expect("interrupted submission", review("READY_FOR_REVIEW", "2"), :resume)
expect("other build ready", review("READY_FOR_REVIEW", "1"), :conflict)
BuildProcessing::SUBMITTED_VERSION_STATES.each do |state|
  expect("#{state} same build", review(state, "2"), :already_submitted)
  expect("#{state} other build", review(state, "1"), :conflict)
end

puts "Build processing: all scenarios passed"
