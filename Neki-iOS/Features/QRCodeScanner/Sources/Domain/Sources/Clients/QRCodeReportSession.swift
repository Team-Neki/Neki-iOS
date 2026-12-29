//
//  QRCodeReportSession.swift
//  Neki-iOS
//
//  Created by SwainYun on 10/30/26.
//

import Foundation

/// 같은 실패를 앱 실행당 한 번만 처리합니다.
actor QRCodeReportSession {
    typealias Key = QRCodeFailureReport.DeduplicationKey

    private let runsSerially: Bool
    private var reservedKeys: Set<Key> = []
    private var tail: Task<Void, Never>?

    /// - Parameter runsSerially: `true`이면 서로 다른 실패도 하나씩 차례로 처리합니다.
    init(runsSerially: Bool) { self.runsSerially = runsSerially }

    /// - Parameter work: 처리를 마쳤는지 반환합니다. `false`이면 예약을 풀어 다음 스캔에서 다시 시도할 수 있게 합니다.
    func enqueueOnce(key: Key, work: @escaping @Sendable () async -> Bool) {
        guard reservedKeys.insert(key).inserted else { return }

        let previous = runsSerially ? tail : nil
        tail = Task(priority: .utility) { [weak self] in
            await previous?.value
            let isFinished = await work()
            await self?.finish(key: key, isFinished: isFinished)
        }
    }

    private func finish(key: Key, isFinished: Bool) {
        if isFinished == false { reservedKeys.remove(key) }
    }
}
