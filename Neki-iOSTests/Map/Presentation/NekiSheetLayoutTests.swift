//
//  NekiSheetLayoutTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/25/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct NekiSheetLayoutTests {
    private let low = NekiSheetDetent.absolute(100)
    private let middle = NekiSheetDetent.absolute(300)

    @Test("끌지 않으면 고른 높이로 그린다")
    func height_withoutDrag_returnsCurrentHeight() {
        let layout = makeLayout(selection: middle)

        #expect(layout.maxHeight == 700)
        #expect(layout.currentHeight == 300)
        #expect(layout.height(draggedBy: .zero) == 300)
    }

    @Test("목록에 없는 높이를 고르면 가장 가까운 높이로 그린다")
    func currentHeight_withUnknownSelection_usesClosestHeight() {
        #expect(makeLayout(selection: .absolute(280)).currentHeight == 300)
    }

    @Test("맞출 수 있는 범위 안에서는 손가락을 그대로 따라간다", arguments: [-400, -150, 50, 200])
    func height_withinRange_followsFinger(translation: CGFloat) {
        #expect(makeLayout(selection: middle).height(draggedBy: translation) == 300 - translation)
    }

    @Test("범위를 넘겨 끌면 저항이 걸려 조금만 움직인다")
    func height_beyondRange_isResisted() {
        let layout = makeLayout(selection: middle)
        let belowLowest = layout.height(draggedBy: 1_000)
        let aboveHighest = layout.height(draggedBy: -1_000)

        #expect(belowLowest < 100 && belowLowest > 90)
        #expect(aboveHighest > 700 && aboveHighest < 710)
    }

    @Test("놓은 위치에서 가장 가까운 높이에 붙는다", arguments: [
        (CGFloat(99), NekiSheetDetent.absolute(300)),
        (CGFloat(101), NekiSheetDetent.absolute(100)),
        (CGFloat(-199), NekiSheetDetent.absolute(300)),
        (CGFloat(-201), NekiSheetDetent.large),
        (CGFloat(-1_000), NekiSheetDetent.large)
    ])
    func nearestDetent_returnsClosest(translation: CGFloat, expected: NekiSheetDetent) {
        #expect(makeLayout(selection: middle).nearestDetent(draggedBy: translation) == expected)
    }

    @Test("끝까지 내려도 감춤 높이에는 붙지 않는다")
    func nearestDetent_neverReturnsHidden() {
        #expect(makeLayout(selection: low).nearestDetent(draggedBy: 1_000) == low)
    }

    @Test("붙을 높이 쪽으로 움직이면 양수, 반대쪽이면 음수 속도를 이어받는다")
    func settlingVelocity_isRelativeToRemainingDistance() {
        let layout = makeLayout(selection: middle)

        // 100pt 올린 뒤 놓으면 100pt를 되돌아 내려가야 한다.
        #expect(layout.settlingVelocity(from: 200, draggedBy: -100) == 2)
        #expect(layout.settlingVelocity(from: -200, draggedBy: -100) == -2)
    }

    @Test("남은 거리가 거의 없거나 속도가 지나치게 빠르면 이어받는 속도를 제한한다")
    func settlingVelocity_isLimited() {
        let layout = makeLayout(selection: middle)

        #expect(layout.settlingVelocity(from: 5_000, draggedBy: 0.5) == .zero)
        #expect(layout.settlingVelocity(from: 50_000, draggedBy: -100) == 10)
    }
}


// MARK: - NekiSheetLayoutTests + Helper

private extension NekiSheetLayoutTests {
    /// 아래 여백 100, 위 여백 100을 뺀 최대 높이가 700인 시트입니다.
    func makeLayout(selection: NekiSheetDetent) -> NekiSheetLayout {
        NekiSheetLayout(
            selection: selection,
            detents: [low, middle, .large, .hidden],
            totalHeight: 900,
            bottomInset: 100,
            topInset: 100
        )
    }
}
