# frozen_string_literal: true

require "yaml"

root = File.expand_path("../..", __dir__)
deploy = YAML.load_file(File.join(root, ".github/workflows/deploy.yml"))
recovery = YAML.load_file(File.join(root, ".github/workflows/recover-delivery.yml"))
jobs = deploy.fetch("jobs")

# 이름이 어긋나면 재실행에서 이전 업로드를 찾지 못해 중복 업로드가 발생합니다.
%w[development production].each do |target|
  steps = jobs.fetch("#{target}_delivery").fetch("steps")
  step_name = steps.find { |step| step["id"] == "previous" }.fetch("env").fetch("UPLOAD_STEP_NAME")
  abort "#{target}: upload step name mismatch" unless steps.find { |step| step["id"] == "upload" }["name"] == step_name

  # 기록의 제목이 다르거나 업로드보다 늦으면 재실행에서 빌드 번호를 복원하지 못합니다.
  title = steps.find { |step| step["id"] == "previous" }.fetch("env").fetch("BUILD_NUMBER_TITLE")
  record_index = steps.index { |step| step["run"].to_s.include?("::notice title=#{title}::$BUILD_NUMBER") }
  upload_index = steps.index { |step| step["id"] == "upload" }
  abort "#{target}: build number must be recorded before upload" unless record_index && record_index < upload_index
  unless steps[record_index]["if"] == steps[upload_index]["if"]
    abort "#{target}: record and upload conditions must match"
  end
  permissions = jobs.fetch("#{target}_delivery").fetch("permissions")
  abort "#{target}: previous upload lookup needs read access" unless permissions.values_at("actions", "checks") == %w[read read]

  policy_needs = jobs.fetch("#{target}_version_policy").fetch("needs")
  abort "#{target}: policy must wait for processing" unless policy_needs.include?("#{target}_processing")
end
abort "review must wait for processing" unless jobs.fetch("production_review").fetch("needs").include?("production_processing")
missing = jobs.keys - ["notify"] - jobs.fetch("notify").fetch("needs")
abort "notify must cover every job: #{missing.join(', ')}" unless missing.empty?

# YAML 1.1은 on 키를 true로 해석합니다.
trigger = recovery.fetch(true).fetch("workflow_run")
abort "recovery must watch the delivery workflow" unless trigger.fetch("workflows") == [deploy.fetch("name")]
abort "recovery must not be started manually" if recovery.fetch(true).key?("workflow_dispatch")
abort "recovery must not receive secrets" if recovery.to_s.include?("secrets.")

puts "Delivery workflow contract: passed"
