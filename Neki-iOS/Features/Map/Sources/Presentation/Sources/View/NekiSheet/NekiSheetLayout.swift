//
//  NekiSheetLayout.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/25/26.
//

import Foundation

/// 시트 높이를 pt로 풀고, 손잡이를 끈 거리에 따른 높이와 붙을 높이를 계산합니다.
struct NekiSheetLayout {
    private enum Constants {
        /// 끌어 맞출 수 있는 범위를 넘겼을 때 더 움직일 수 있는 최대 거리입니다.
        static let overdragLimit: CGFloat = 8
        /// 이보다 짧게 움직여 붙을 때는 손가락 속도를 잇지 않습니다.
        static let minimumSettlingDistance: CGFloat = 1
        /// 붙는 애니메이션이 지나치게 튀지 않도록 제한하는 초기 속도입니다.
        static let maximumSettlingVelocity: CGFloat = 10
    }

    private struct Stage {
        let detent: NekiSheetDetent
        let height: CGFloat
    }

    /// 감춤을 뺀, 손잡이로 맞출 수 있는 높이입니다. 낮은 순서입니다.
    private let stages: [Stage]
    /// 시트를 그릴 때 기준으로 삼는 가장 높은 높이입니다.
    let maxHeight: CGFloat
    /// 끌지 않을 때의 시트 높이입니다.
    let currentHeight: CGFloat

    init(
        selection: NekiSheetDetent,
        detents: Set<NekiSheetDetent>,
        totalHeight: CGFloat,
        bottomInset: CGFloat = .zero,
        topInset: CGFloat = .zero
    ) {
        func height(of detent: NekiSheetDetent) -> CGFloat {
            detent.resolve(in: totalHeight, inset: bottomInset, topInset: topInset)
        }

        let targetHeight = height(of: selection)
        let heights = detents.map(height(of:))
        self.stages = detents
            .filter { $0 != .hidden }
            .map { Stage(detent: $0, height: height(of: $0)) }
            .sorted { $0.height < $1.height }
        self.maxHeight = heights.max() ?? totalHeight
        self.currentHeight = heights.min { abs($0 - targetHeight) < abs($1 - targetHeight) } ?? targetHeight
    }

    /// 손잡이를 끄는 동안의 시트 높이입니다.
    ///
    /// 맞출 수 있는 범위 안에서는 손가락을 그대로 따라가고, 범위를 넘으면 점점 덜 움직입니다.
    ///
    /// - Parameter translation: 손잡이를 끈 세로 거리. 아래로 끌면 양수입니다.
    func height(draggedBy translation: CGFloat) -> CGFloat {
        guard translation != .zero, let lowest = stages.first?.height, let highest = stages.last?.height else {
            return currentHeight
        }

        let draggedHeight = currentHeight - translation
        if draggedHeight > highest { return highest + resistedDistance(draggedHeight - highest) }
        if draggedHeight < lowest { return lowest - resistedDistance(lowest - draggedHeight) }
        return draggedHeight
    }

    /// 손잡이를 놓은 위치에서 가장 가까운 높이입니다. 손가락 속도는 고려하지 않습니다.
    func nearestDetent(draggedBy translation: CGFloat) -> NekiSheetDetent? {
        nearestStage(draggedBy: translation)?.detent
    }

    /// 놓는 순간의 손가락 속도를 붙는 애니메이션의 초기 속도로 바꿉니다.
    ///
    /// - Parameters:
    ///   - velocity: 손가락의 세로 속도(pt/s). 아래로 움직이면 양수입니다.
    ///   - translation: 손잡이를 끈 세로 거리
    /// - Returns: 남은 거리에 대한 비율로 나타낸 초당 속도. 붙을 높이 쪽으로 움직이면 양수입니다.
    func settlingVelocity(from velocity: CGFloat, draggedBy translation: CGFloat) -> CGFloat {
        guard let targetHeight = nearestStage(draggedBy: translation)?.height else { return .zero }

        let remainingDistance = targetHeight - height(draggedBy: translation)
        guard abs(remainingDistance) >= Constants.minimumSettlingDistance else { return .zero }

        let relativeVelocity = -velocity / remainingDistance
        return min(max(relativeVelocity, -Constants.maximumSettlingVelocity), Constants.maximumSettlingVelocity)
    }
}


// MARK: - NekiSheetLayout + Helper

private extension NekiSheetLayout {
    private func nearestStage(draggedBy translation: CGFloat) -> Stage? {
        let releasedHeight = currentHeight - translation
        return stages.min { abs($0.height - releasedHeight) < abs($1.height - releasedHeight) }
    }

    func resistedDistance(_ distance: CGFloat) -> CGFloat {
        Constants.overdragLimit * distance / (distance + Constants.overdragLimit)
    }
}
