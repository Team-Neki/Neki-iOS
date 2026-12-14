//
//  CollaborationBadge.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 콜라보 카드 이미지 위에 붙는 배지입니다. 카드 하나에 하나만 붙습니다.
enum CollaborationBadge: Equatable, Sendable {
    /// 종료일이 다가왔습니다. `daysLeft`가 0이면 오늘 종료합니다.
    case endingSoon(daysLeft: Int)
    /// 오픈일이 다가왔습니다. `daysLeft`가 0이면 오늘 오픈합니다.
    case openingSoon(daysLeft: Int)
    /// 새 콜라보입니다.
    case new

    /// 종료·오픈 배지를 붙이기 시작하는 남은 날 수입니다. 3일 전부터 당일까지 붙습니다.
    static let countdownDays: Int = 3

    var text: String {
        switch self {
        case .endingSoon(daysLeft: 0): "오늘 종료"
        case let .endingSoon(daysLeft): "\(daysLeft)일 뒤 종료"
        case .openingSoon(daysLeft: 0): "오늘 오픈"
        case let .openingSoon(daysLeft): "\(daysLeft)일 뒤 오픈"
        case .new: "NEW"
        }
    }
}

extension Collaboration {
    /// `today`에 카드에 붙일 배지입니다. 종료 임박, 오픈 임박, 새 콜라보 순으로 먼저 맞는 하나만 고릅니다.
    ///
    /// 종료일을 모르는 콜라보에는 종료 배지를 붙이지 않습니다. 종료된 콜라보에는 날짜 배지를 붙이지 않습니다.
    func badge(on today: KSTDay) -> CollaborationBadge? {
        if status != .ended {
            if let daysLeft = countdown(to: endDate, from: today) { return .endingSoon(daysLeft: daysLeft) }
            if let daysLeft = countdown(to: startDate, from: today) { return .openingSoon(daysLeft: daysLeft) }
        }
        return isNew ? .new : nil
    }

    /// `date`가 `today`부터 배지를 붙이는 기간 안에 있으면 남은 날 수를, 아니면 `nil`을 돌려줍니다.
    private func countdown(to date: Date?, from today: KSTDay) -> Int? {
        guard let date else { return nil }
        let daysLeft = today.days(until: date.kstDay)
        return (0...CollaborationBadge.countdownDays).contains(daysLeft) ? daysLeft : nil
    }
}
