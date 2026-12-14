//
//  Collaboration+Period.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

extension Collaboration {
    /// 카드에 적는 기간입니다. 날짜는 한국 시간 기준입니다.
    ///
    /// - 오픈 예정: `12.06(토) 오픈`
    /// - 시작일과 종료일을 앎: `26.09.04 – 26.11.08`
    /// - 종료일을 모름: `26.08.01 – 미정`
    /// - 시작일을 모름: `~ 26.11.08`
    /// - 둘 다 모름: `미정`
    var cardPeriodText: String {
        periodText { $0.shortYearMonthDayText }
    }

    /// 배너에 적는 기간입니다. 카드와 같은 규칙에서 연도만 뺍니다(`09.04 – 11.08`).
    var bannerPeriodText: String {
        periodText { $0.monthDayText }
    }

    private func periodText(dayText: (KSTDay) -> String) -> String {
        let startDay = startDate?.kstDay
        let endDay = endDate?.kstDay
        if status == .upcoming, let startDay {
            return "\(startDay.monthDayText)(\(startDay.weekdayText)) 오픈"
        }
        switch (startDay, endDay) {
        case let (startDay?, endDay?): return "\(dayText(startDay)) – \(dayText(endDay))"
        case let (startDay?, nil): return "\(dayText(startDay)) – 미정"
        case let (nil, endDay?): return "~ \(dayText(endDay))"
        case (nil, nil): return "미정"
        }
    }
}
