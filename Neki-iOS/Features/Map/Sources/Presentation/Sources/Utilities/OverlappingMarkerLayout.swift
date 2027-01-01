//
//  OverlappingMarkerLayout.swift
//  Neki-iOS
//
//  Created by SwainYun on 10/16/26.
//

import CoreGraphics
import Foundation

/// 지도 SDK와 같은 축척으로 지리 좌표와 화면 좌표(pt)를 변환합니다.
enum MapScreenProjection {
    /// 네이버 지도 SDK는 줌 0에서 지구 전체를 한 변이 512pt인 정사각형에 그립니다.
    private static let tileSize: Double = 512

    /// 지정한 줌에서 세계 지도의 왼쪽 위를 원점으로 하는 화면 좌표를 계산합니다.
    static func point(for coordinate: GeographicCoordinate, zoomLevel: Double) -> CGPoint {
        let worldSize = worldSize(zoomLevel: zoomLevel)
        let latitude = coordinate.latitude * .pi / 180
        return CGPoint(
            x: (coordinate.longitude + 180) / 360 * worldSize,
            y: (1 - asinh(tan(latitude)) / .pi) / 2 * worldSize
        )
    }

    /// 지정한 줌의 화면 좌표를 지리 좌표로 되돌립니다.
    static func coordinate(for point: CGPoint, zoomLevel: Double) -> GeographicCoordinate {
        let worldSize = worldSize(zoomLevel: zoomLevel)
        return GeographicCoordinate(
            latitude: atan(sinh(.pi * (1 - 2 * Double(point.y) / worldSize))) * 180 / .pi,
            longitude: Double(point.x) / worldSize * 360 - 180
        )
    }

    private static func worldSize(zoomLevel: Double) -> Double {
        tileSize * pow(2, zoomLevel)
    }
}

/// 화면에서 겹치는 마커의 그룹과 분산된 표시 좌표입니다.
struct OverlappingMarkerArrangement<ID: Hashable & Comparable>: Equatable {
    /// 함께 분산한 마커의 식별자 묶음입니다. 각 묶음은 식별자 순서로 정렬되어 있습니다.
    let groups: [[ID]]
    /// 분산한 마커의 표시 좌표입니다. 원본 위치에 그대로 두는 마커는 담지 않습니다.
    let coordinates: [ID: GeographicCoordinate]
}

/// 화면에 표시될 위치가 겹치는 마커를 그룹으로 묶고, 서로 겹치지 않는 위치에 배치합니다.
enum OverlappingMarkerArranger {
    /// 표시 위치가 겹치는 마커나 그룹을 합쳐 다시 배치하고, 겹침이 없어질 때까지 반복합니다.
    ///
    /// 그룹은 합쳐지기만 하고 나뉘지 않으므로 반복은 항상 끝납니다.
    ///
    /// - Parameters:
    ///   - coordinates: 식별자별 원본 좌표
    ///   - markerSize: 마커마다 확보할 상호작용 영역
    ///   - separationZoomLevel: 모든 마커가 겹치지 않아야 하는 줌
    ///   - layoutZoomLevel: 그룹 안의 마커를 `markerSize` 간격으로 배치할 줌. `separationZoomLevel`보다 클 수 없습니다.
    static func arrange<ID: Hashable & Comparable>(
        coordinates: [ID: GeographicCoordinate],
        markerSize: CGSize,
        separationZoomLevel: Double,
        layoutZoomLevel: Double
    ) -> OverlappingMarkerArrangement<ID> {
        let ids = Array(coordinates.keys)
        let origins = coordinates.values.map { MapScreenProjection.point(for: $0, zoomLevel: separationZoomLevel) }
        let layoutScale = CGFloat(pow(2, separationZoomLevel - layoutZoomLevel))
        var displayPoints = origins
        var disjointSet = DisjointSet(count: ids.count)
        var groups: [[Int]] = []

        while mergeCollisions(of: displayPoints, markerSize: markerSize, into: &disjointSet) {
            // 입력 순서와 무관하게 같은 배치가 나오도록 식별자 순서로 정렬합니다.
            groups = disjointSet.groups()
                .map { group in group.sorted { ids[$0] < ids[$1] } }
                .sorted { ids[$0[0]] < ids[$1[0]] }
            for group in groups {
                let points = arrangedPoints(
                    around: group.map { origins[$0] },
                    markerSize: markerSize,
                    layoutScale: layoutScale
                )
                for (index, point) in zip(group, points) { displayPoints[index] = point }
            }
        }

        return OverlappingMarkerArrangement(
            groups: groups.map { group in group.map { ids[$0] } },
            coordinates: groups.joined().reduce(into: [:]) { result, index in
                result[ids[index]] = MapScreenProjection.coordinate(
                    for: displayPoints[index],
                    zoomLevel: separationZoomLevel
                )
            }
        )
    }

    /// 그룹의 중심 둘레에 마커를 배치합니다.
    private static func arrangedPoints(
        around origins: [CGPoint],
        markerSize: CGSize,
        layoutScale: CGFloat
    ) -> [CGPoint] {
        let count = CGFloat(origins.count)
        let center = CGPoint(
            x: origins.reduce(.zero) { $0 + $1.x } / count,
            y: origins.reduce(.zero) { $0 + $1.y } / count
        )
        return OverlappingMarkerLayout.offsets(count: origins.count, markerSize: markerSize, minimumGap: .zero)
            .map { CGPoint(x: center.x + $0.x * layoutScale, y: center.y + $0.y * layoutScale) }
    }

    /// 겹치는 마커의 그룹을 합치고, 새로 합친 그룹이 있는지 반환합니다.
    private static func mergeCollisions(
        of points: [CGPoint],
        markerSize: CGSize,
        into disjointSet: inout DisjointSet
    ) -> Bool {
        let sortedIndices = points.indices.sorted { points[$0].y < points[$1].y }
        var hasMerged = false

        for (offset, firstIndex) in sortedIndices.enumerated() {
            for secondIndex in sortedIndices.dropFirst(offset + 1) {
                if points[secondIndex].y - points[firstIndex].y >= markerSize.height { break }
                guard abs(points[secondIndex].x - points[firstIndex].x) < markerSize.width else { continue }
                if disjointSet.union(firstIndex, secondIndex) { hasMerged = true }
            }
        }
        return hasMerged
    }
}

/// 합쳐진 인덱스의 묶음을 관리합니다.
private struct DisjointSet {
    private var parents: [Int]

    init(count: Int) {
        parents = Array(0..<count)
    }

    /// 두 인덱스의 묶음을 합치고, 서로 다른 묶음이었는지 반환합니다.
    mutating func union(_ firstIndex: Int, _ secondIndex: Int) -> Bool {
        let firstRoot = root(of: firstIndex)
        let secondRoot = root(of: secondIndex)
        guard firstRoot != secondRoot else { return false }
        parents[max(firstRoot, secondRoot)] = min(firstRoot, secondRoot)
        return true
    }

    /// 둘 이상이 합쳐진 묶음을 반환합니다. 묶음의 순서는 정해져 있지 않습니다.
    func groups() -> [[Int]] {
        Dictionary(grouping: parents.indices, by: { root(of: $0) }).values.filter { $0.count > 1 }
    }

    private func root(of index: Int) -> Int {
        var current = index
        while parents[current] != current { current = parents[current] }
        return current
    }
}

/// 같은 위치에서 시작하는 마커의 상호작용 영역이 겹치지 않도록 화면 오프셋을 계산합니다.
enum OverlappingMarkerLayout {
    /// 첫 번째 원에 배치할 최대 마커 수입니다.
    /// 2~3개의 일반적인 중첩은 작은 원 하나로 처리하고, 과밀 그룹은 여러 원으로 확장합니다.
    private static let firstRingCapacity = 8

    static func offsets(count: Int, markerSize: CGSize, minimumGap: CGFloat) -> [CGPoint] {
        guard count > 1,
              markerSize.width.isFinite,
              markerSize.height.isFinite,
              markerSize.width > .zero,
              markerSize.height > .zero,
              minimumGap.isFinite,
              minimumGap >= .zero
        else {
            return count == 1 ? [.zero] : []
        }

        var result: [CGPoint] = []
        result.reserveCapacity(count)

        var remainingCount = count
        var ringIndex = 0

        while remainingCount > .zero {
            let capacity = firstRingCapacity * (ringIndex + 1)
            let itemCount = min(remainingCount, capacity)
            let startAngle = -.pi / 2 + (ringIndex.isMultiple(of: 2) ? .zero : .pi / Double(itemCount))
            let radius = minimumRadius(
                itemCount: itemCount,
                startAngle: startAngle,
                markerSize: markerSize,
                minimumGap: minimumGap,
                existingOffsets: result
            )
            result.append(contentsOf: offsets(count: itemCount, radius: radius, startAngle: startAngle))

            remainingCount -= itemCount
            ringIndex += 1
        }

        return result
    }

    private static func minimumRadius(
        itemCount: Int,
        startAngle: Double,
        markerSize: CGSize,
        minimumGap: CGFloat,
        existingOffsets: [CGPoint]
    ) -> CGFloat {
        var lowerBound: CGFloat = .zero
        var upperBound = max(markerSize.width, markerSize.height)

        while hasCollision(
            offsets: existingOffsets + offsets(
                count: itemCount,
                radius: upperBound,
                startAngle: startAngle
            ),
            markerSize: markerSize,
            minimumGap: minimumGap
        ) {
            upperBound *= 2
        }

        for _ in 0..<20 {
            let candidate = (lowerBound + upperBound) / 2
            let candidateOffsets = existingOffsets + offsets(count: itemCount, radius: candidate, startAngle: startAngle)
            if hasCollision(offsets: candidateOffsets, markerSize: markerSize, minimumGap: minimumGap) {
                lowerBound = candidate
            } else {
                upperBound = candidate
            }
        }

        return upperBound
    }

    private static func offsets(count: Int, radius: CGFloat, startAngle: Double) -> [CGPoint] {
        (0..<count).map { index in
            let angle = startAngle + 2 * .pi * Double(index) / Double(count)
            return CGPoint(x: radius * CGFloat(cos(angle)), y: radius * CGFloat(sin(angle)))
        }
    }

    private static func hasCollision(
        offsets: [CGPoint],
        markerSize: CGSize,
        minimumGap: CGFloat
    ) -> Bool {
        let frames = offsets.map {
            // NMFMarker의 기본 앵커 (0.5, 1.0)를 기준으로 상호작용 영역을 계산합니다.
            CGRect(
                x: $0.x - markerSize.width / 2,
                y: $0.y - markerSize.height,
                width: markerSize.width,
                height: markerSize.height
            )
            .insetBy(dx: -minimumGap / 2, dy: -minimumGap / 2)
        }

        for firstIndex in frames.indices {
            for secondIndex in frames.indices where secondIndex > firstIndex {
                if frames[firstIndex].intersects(frames[secondIndex]) { return true }
            }
        }
        return false
    }
}
