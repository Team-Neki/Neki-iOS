//
//  DefaultQRCodeFailureReportHistoryRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation

actor DefaultQRCodeFailureReportHistoryRepository: QRCodeFailureReportHistoryRepository {
    private static let storageKey = "QRCodeFailureReportHistory"

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
    }

    func hasSentToday(_ delivery: QRCodeFailureReportDelivery, for report: QRCodeFailureReport) -> Bool {
        todayHistory()[Self.key(delivery, for: report)] != nil
    }

    func markSent(_ delivery: QRCodeFailureReportDelivery, for report: QRCodeFailureReport) {
        var history = todayHistory()
        history[Self.key(delivery, for: report)] = now()
        defaults.set(history, forKey: Self.storageKey)
    }
}

private extension DefaultQRCodeFailureReportHistoryRepository {
    /// 지난 기록은 쓸 일이 없어 다음 저장 때 함께 사라집니다.
    func todayHistory() -> [String: Date] {
        let history = defaults.dictionary(forKey: Self.storageKey) as? [String: Date] ?? [:]
        let today = now()
        return history.filter { calendar.isDate($0.value, inSameDayAs: today) }
    }

    static func key(_ delivery: QRCodeFailureReportDelivery, for report: QRCodeFailureReport) -> String {
        "\(delivery)|\(report.deduplicationKey)"
    }
}
