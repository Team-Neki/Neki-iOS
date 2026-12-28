//
//  Date+KST.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 11/10/26.
//

import Foundation

/// 한국 시간(Asia/Seoul) 기준 날짜입니다.
///
/// 이벤트·혜택 알림 동의 토스트처럼, 기기 시간대와 상관없이 한국 날짜를 보여 줄 때 씁니다.
struct KSTDay: Hashable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date) {
        let components = Self.calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: components.year ?? 0, month: components.month ?? 0, day: components.day ?? 0)
    }

    /// "10.20"처럼 두 자리 월과 일을 점으로 이은 문자열입니다.
    var monthDayText: String {
        String(format: "%02d.%02d", month, day)
    }

    /// "26.10.20"처럼 두 자리 연도까지 점으로 이은 문자열입니다.
    var shortYearMonthDayText: String {
        String(format: "%02d.%@", year % 100, monthDayText)
    }

    /// "토"처럼 한 글자로 줄인 요일입니다. 없는 날짜면 빈 문자열입니다.
    var weekdayText: String {
        guard let date = Self.calendar.date(from: dateComponents) else { return "" }
        return Self.weekdayTexts[Self.calendar.component(.weekday, from: date) - 1]
    }

    /// 이 날짜에서 `other`까지 남은 날 수입니다. 같은 날이면 0이고, `other`가 지난 날이면 음수입니다.
    func days(until other: KSTDay) -> Int {
        Self.calendar.dateComponents([.day], from: dateComponents, to: other.dateComponents).day ?? .zero
    }
}

extension Date {
    /// 이 시각이 속한 한국 시간 날짜입니다.
    var kstDay: KSTDay {
        KSTDay(self)
    }
}

private extension KSTDay {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }()

    /// 일요일부터 차례로 적은 요일입니다. 달력의 요일 번호(일요일 = 1) 순서와 같습니다.
    static let weekdayTexts: [String] = ["일", "월", "화", "수", "목", "금", "토"]

    var dateComponents: DateComponents {
        DateComponents(year: year, month: month, day: day)
    }
}
