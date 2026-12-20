# frozen_string_literal: true

require "yaml"

root = File.expand_path("../..", __dir__)
deploy = YAML.load_file(File.join(root, ".github/workflows/deploy.yml"))
recovery = YAML.load_file(File.join(root, ".github/workflows/recover-delivery.yml"))
jobs = deploy.fetch("jobs")

# 조건에 이름이 있는지만 보지 않고, 취소되지 않은 실행에서 실제 결과를 계산합니다.
def evaluate_condition(condition, values)
  expression = condition.gsub("!cancelled()", "true").gsub(/needs(?:\.\w+)+/) { |name| values.fetch(name).inspect }
  # 저장소의 워크플로에서 읽은 비교식만 계산합니다.
  abort "unsupported condition: #{condition}" unless expression.match?(/\A(?:true|"\w*"|'\w*'|==|!=|&&|\|\||[()\s])+\z/)
  eval(expression.gsub(/\s+/, " ")) # rubocop:disable Security/Eval
end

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
  # 두 조회가 다른 이름을 찾으면 한쪽만 업로드를 인식해 중복 업로드로 이어질 수 있습니다.
  early_lookup = jobs.fetch("prepare").fetch("steps").find { |step| step["id"] == "#{target}_upload" }
  lookup = steps.find { |step| step["id"] == "previous" }
  abort "#{target}: upload lookups must match" unless early_lookup["env"] == lookup["env"] && early_lookup["run"] == lookup["run"]
  %W[prepare #{target}_delivery].each do |name|
    permissions = jobs.fetch(name).fetch("permissions")
    abort "#{name}: previous upload lookup needs read access" unless permissions.values_at("actions", "checks") == %w[read read]
  end
  # 업로드 Job을 건너뛴 재실행에서도 처리 확인이 실행되어야 합니다.
  condition = jobs.fetch("#{target}_processing").fetch("if")
  [
    ["direct upload", "success", "", true],
    ["reused by prepare", "skipped", "2", true],
    ["upload failure", "failure", "", false],
    ["unassigned", "abandoned", "", false],
    ["skipped without build", "skipped", "", false]
  ].each do |scenario, result, uploaded_build, expected|
    values = {
      "needs.prepare.result" => "success",
      "needs.prepare.outputs.delivery_mode" => "deploy",
      "needs.prepare.outputs.run_#{target}" => "true",
      "needs.prepare.outputs.#{target}_uploaded_build" => uploaded_build,
      "needs.#{target}_delivery.result" => result
    }
    abort "#{target}: unexpected processing condition for #{scenario}" unless evaluate_condition(condition, values) == expected
  end

  policy_needs = jobs.fetch("#{target}_version_policy").fetch("needs")
  abort "#{target}: policy must wait for processing" unless policy_needs.include?("#{target}_processing")
end
abort "review must wait for processing" unless jobs.fetch("production_review").fetch("needs").include?("production_processing")
missing = jobs.keys - ["notify"] - jobs.fetch("notify").fetch("needs")
abort "notify must cover every job: #{missing.join(', ')}" unless missing.empty?

# 건너뛴 선행 Job이 있으면 기본 조건이 거짓이 되므로 후속 Job은 실행 조건을 명시해야 합니다.
(jobs.keys.grep(/_processing\z|_review\z|_version_policy\z/)).each do |name|
  abort "#{name}: explicit status condition is required" unless jobs.fetch(name).fetch("if").include?("!cancelled()")
end

# 존재하지 않는 Job·단계·출력 참조는 실행 중 빈 값이 되므로 미리 확인합니다.
jobs.each do |name, job|
  text = job.to_s
  needs = Array(job["needs"])
  text.scan(/needs\.(\w+)\.(result|outputs\.(\w+))/) do |dependency, _, output|
    abort "#{name}: #{dependency} is missing in needs" unless needs.include?(dependency)
    next unless output

    abort "#{name}: unknown output #{dependency}.#{output}" unless jobs.fetch(dependency).fetch("outputs").key?(output)
  end
  step_ids = job.fetch("steps").filter_map { |step| step["id"] }
  text.scan(/steps\.(\w+)\./).flatten.uniq.each do |id|
    abort "#{name}: unknown step #{id}" unless step_ids.include?(id)
  end
  job.fetch("steps").each do |step|
    script = step["run"].to_s[%r{scripts/ci/\w+\.sh}]
    abort "#{name}: #{script} is not executable" if script && !File.executable?(File.join(root, script))
  end
end

# YAML 1.1은 on 키를 true로 해석합니다.
trigger = recovery.fetch(true).fetch("workflow_run")
abort "recovery must watch the delivery workflow" unless trigger.fetch("workflows") == [deploy.fetch("name")]
abort "recovery must not be started manually" if recovery.fetch(true).key?("workflow_dispatch")
unless recovery.dig("concurrency", "group").to_s.include?("workflow_run.id")
  abort "recovery must be exclusive per delivery run"
end
first, continued = recovery.fetch("jobs").values_at("recover", "recover_continued")
first_env, continued_env = [first, continued].map { |job| job.fetch("steps").last.fetch("env") }
unless first.dig("outputs", "handover_attempt") && first_env["RECOVERY_CAN_HAND_OVER"] &&
       continued["needs"] == "recover" && continued["if"].include?("handover_attempt != ''") &&
       continued_env["DELIVERY_RUN_ATTEMPT"].include?("needs.recover.outputs.handover_attempt") &&
       first.dig("outputs", "rerun_at") && continued_env["RECOVERY_RERUN_AT"].to_s.include?("needs.recover.outputs.rerun_at") &&
       continued_env["RECOVERY_RESUMED"] && !continued_env.key?("RECOVERY_CAN_HAND_OVER")
  abort "recovery must hand over before the job limit"
end
abort "recovery must not receive secrets" if recovery.to_s.include?("secrets.")

puts "Delivery workflow contract: passed"
