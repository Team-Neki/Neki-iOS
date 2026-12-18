# frozen_string_literal: true

# App Store Connect의 빌드 처리 상태를 판정합니다.
# Fastlane의 기본 대기는 PROCESSING이 아니면 완료로 보아 FAILED·INVALID도 통과시키므로 직접 판정합니다.
module BuildProcessing
  POLL_INTERVAL_SECONDS = 30
  # 정상 처리는 5분 안에 끝나므로 15분을 넘으면 지연으로 알리고, 60분에 미확인으로 종료합니다.
  DELAY_NOTICE_SECONDS = 15 * 60
  TIMEOUT_SECONDS = 60 * 60
  # App Store Connect의 일시 장애를 견디도록 연속 오류를 약 10분까지 허용합니다.
  MAX_CONSECUTIVE_ERRORS = 20

  FAILED_PROCESSING_STATES = %w[FAILED INVALID].freeze
  READY_INTERNAL_STATES = %w[READY_FOR_BETA_TESTING IN_BETA_TESTING].freeze
  FAILED_INTERNAL_STATES = %w[PROCESSING_EXCEPTION MISSING_EXPORT_COMPLIANCE EXPIRED].freeze

  # 심사 대기 이후의 상태에서는 같은 버전을 다시 제출하지 않습니다.
  SUBMITTED_VERSION_STATES = %w[
    WAITING_FOR_REVIEW
    IN_REVIEW
    ACCEPTED
    PENDING_APPLE_RELEASE
    PENDING_DEVELOPER_RELEASE
    PROCESSING_FOR_DISTRIBUTION
    READY_FOR_DISTRIBUTION
    REPLACED_WITH_NEW_VERSION
  ].freeze

  Snapshot = Struct.new(
    :upload_state, :processing_state, :internal_state, :external_state,
    keyword_init: true
  ) do
    def to_s
      "업로드=#{upload_state || '조회 안 됨'}, 빌드 처리=#{processing_state || '조회 안 됨'}, " \
        "내부 테스트=#{internal_state || '조회 안 됨'}, 외부 테스트=#{external_state || '조회 안 됨'}"
    end
  end

  # 업로드 이력이 여러 개면 성공했거나 진행 중인 이력을 우선합니다.
  def self.select_upload_state(states)
    states.find { |state| state != "FAILED" } || states.first
  end

  # 심사 항목에 추가된 뒤 제출 전에 중단된 버전은 Fastlane이 편집 대상으로 찾지 못하므로 이어서 제출합니다.
  def self.review_action(version_state:, selected_build:, build_number:)
    in_review_flow = version_state == "READY_FOR_REVIEW" || SUBMITTED_VERSION_STATES.include?(version_state)
    return :submit unless in_review_flow
    return :conflict unless selected_build == build_number

    version_state == "READY_FOR_REVIEW" ? :resume : :already_submitted
  end

  # 외부 테스트 상태는 내부 테스트만 사용하는 배포의 완료 조건이 아니므로 기록만 합니다.
  def self.evaluate(snapshot, require_internal_testing:)
    return :failed if snapshot.upload_state == "FAILED"
    return :failed if FAILED_PROCESSING_STATES.include?(snapshot.processing_state)
    return :pending unless snapshot.processing_state == "VALID"
    return :ready unless require_internal_testing
    return :failed if FAILED_INTERNAL_STATES.include?(snapshot.internal_state)
    return :ready if READY_INTERNAL_STATES.include?(snapshot.internal_state)

    :pending
  end

  # 조회 블록을 반복 호출하고 :ready, :failed, :unconfirmed 중 하나를 반환합니다.
  def self.wait(
    require_internal_testing:,
    log:,
    on_delay:,
    clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) },
    sleeper: ->(seconds) { sleep(seconds) }
  )
    started_at = clock.call
    delay_notified = false
    consecutive_errors = 0

    loop do
      begin
        snapshot = yield
        consecutive_errors = 0
        log.call(snapshot.to_s)
        result = evaluate(snapshot, require_internal_testing: require_internal_testing)
        # 제한은 기다리는 시간이므로, 마지막 조회에서 결과가 확정되면 미확인으로 바꾸지 않습니다.
        return result unless result == :pending
      rescue StandardError => error
        consecutive_errors += 1
        raise if agreement_error?(error) || consecutive_errors >= MAX_CONSECUTIVE_ERRORS

        log.call("상태 조회 실패(#{consecutive_errors}/#{MAX_CONSECUTIVE_ERRORS}): #{error.message}")
      end

      elapsed = clock.call - started_at
      return :unconfirmed if elapsed >= TIMEOUT_SECONDS

      if elapsed >= DELAY_NOTICE_SECONDS && !delay_notified
        delay_notified = true
        on_delay.call
      end
      sleeper.call(POLL_INTERVAL_SECONDS)
    end
  end

  # 계약 미동의·만료는 재시도로 해결되지 않으므로 다른 조회 오류와 구분합니다.
  def self.agreement_error?(error)
    # Spaceship은 계약 오류를 전용 예외로 구분합니다.
    return true if error.class.name.to_s.end_with?("ProgramLicenseAgreementUpdated")

    error.message.to_s.match?(/required agreement is missing or has expired/i)
  end
end
