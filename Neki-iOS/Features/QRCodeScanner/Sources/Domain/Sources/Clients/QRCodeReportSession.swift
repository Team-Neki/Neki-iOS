//
//  QRCodeReportSession.swift
//  Neki-iOS
//
//  Created by SwainYun on 10/30/26.
//

import Foundation

/// 같은 실패는 앱 실행당 한 번만, 서로 다른 실패는 하나씩 차례로 처리합니다.
actor QRCodeReportSession {
    typealias Key = QRCodeFailureReport.DeduplicationKey

    private var reservedKeys: Set<Key> = []
    private var tail: Task<Void, Never>?

    /// - Parameter work: 성공 여부를 반환합니다. 실패하면 예약을 풀어 다음 스캔에서 다시 시도할 수 있게 합니다.
    func enqueueOnce(key: Key, work: @escaping @Sendable () async -> Bool) {
        guard reservedKeys.insert(key).inserted else { return }

        let previous = tail
        tail = Task(priority: .utility) { [weak self] in
            await previous?.value
            let succeeded = await work()
            await self?.finish(key: key, succeeded: succeeded)
        }
    }

    private func finish(key: Key, succeeded: Bool) {
        if succeeded == false { reservedKeys.remove(key) }
    }
}
