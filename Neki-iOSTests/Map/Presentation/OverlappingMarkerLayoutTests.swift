//
//  OverlappingMarkerLayoutTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 10/16/26.
//

import CoreGraphics
import Foundation
import NMapsMap
import Testing
@testable import Neki_iOS

struct OverlappingMarkerLayoutTests {
    private let markerSize = CGSize(width: 44, height: 44)
    private let separationZoomLevel: Double = 20
    private let layoutZoomLevel: Double = 19
    private let origin = GeographicCoordinate(latitude: 37.745, longitude: 127.09)

    @Test("단독 마커는 원본 화면 좌표를 유지한다")
    func singleMarker_staysAtOrigin() {
        #expect(OverlappingMarkerLayout.offsets(count: 1, markerSize: markerSize) == [.zero])
    }

    @Test("동일 좌표 2·3·7·8개와 과밀 그룹의 상호작용 영역이 겹치지 않는다", arguments: [2, 3, 7, 8, 9, 24])
    func overlappingMarkers_keepInteractionFramesSeparated(count: Int) {
        let offsets = makeOffsets(count: count)
        let frames = offsets.map(markerFrame(at:))

        #expect(offsets.count == count)
        for firstIndex in frames.indices {
            for secondIndex in frames.indices where secondIndex > firstIndex {
                #expect(frames[firstIndex].intersects(frames[secondIndex]) == false)
            }
        }
    }

    @Test("같은 개수의 그룹은 매번 같은 배치를 사용한다")
    func sameCount_keepsStableLayout() {
        let first = makeOffsets(count: 8)
        let second = makeOffsets(count: 8)

        #expect(first == second)
    }

    @Test("8개를 넘으면 기존 위치를 반복하지 않고 바깥 원을 추가한다")
    func moreThanEightMarkers_addsOuterRing() {
        let offsets = makeOffsets(count: 9)
        let innerRadius = hypot(offsets[0].x, offsets[0].y)
        let outerRadius = hypot(offsets[8].x, offsets[8].y)

        #expect(Set(offsets.map { "\($0.x),\($0.y)" }).count == offsets.count)
        #expect(outerRadius > innerRadius)
    }

    @Test("화면 좌표의 축척은 지도 SDK와 일치한다", arguments: [14.0, 19.0, 20.0])
    @MainActor
    func screenProjection_matchesSDKScale(zoomLevel: Double) {
        let mapView = NMFMapView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let metersPerPoint = mapView.projection.metersPerPixel(atLatitude: origin.latitude, zoom: zoomLevel)
        let start = MapScreenProjection.point(for: origin, zoomLevel: zoomLevel)
        let end = MapScreenProjection.point(
            for: GeographicCoordinate(latitude: origin.latitude, longitude: origin.longitude + 0.001),
            zoomLevel: zoomLevel
        )
        let meters = 0.001 * .pi / 180 * 6_378_137 * cos(origin.latitude * .pi / 180)

        #expect(abs(Double(end.x - start.x) * metersPerPoint / meters - 1) < 0.001)
    }

    @Test("화면 좌표로 변환한 지리 좌표는 원래 값으로 되돌아온다")
    func screenProjection_roundTrips() {
        let point = MapScreenProjection.point(for: origin, zoomLevel: separationZoomLevel)
        let coordinate = MapScreenProjection.coordinate(for: point, zoomLevel: separationZoomLevel)

        #expect(abs(coordinate.latitude - origin.latitude) < 1e-9)
        #expect(abs(coordinate.longitude - origin.longitude) < 1e-9)
    }

    @Test("겹치지 않는 마커는 원본 위치에 둔다")
    func separatedMarkers_stayAtOrigin() {
        // 44pt 정사각형의 대각선(약 62.2pt)보다 멀면 지도를 어느 방향으로 돌려도 겹치지 않습니다.
        let arrangement = arrange(points: [CGPoint(x: 0, y: 0), CGPoint(x: 62.3, y: 0), CGPoint(x: 0, y: 62.3)])

        #expect(arrangement.groups.isEmpty)
        #expect(arrangement.coordinates.isEmpty)
    }

    @Test("마커가 없거나 하나면 배치하지 않는다", arguments: [0, 1])
    func fewMarkers_needNoArrangement(count: Int) {
        let arrangement = arrange(points: Array(repeating: .zero, count: count))

        #expect(arrangement.groups.isEmpty)
        #expect(arrangement.coordinates.isEmpty)
    }

    @Test("상호작용 영역이 조금이라도 겹치면 같은 그룹으로 묶는다")
    func slightlyOverlappingMarkers_joinSameGroup() {
        #expect(arrange(points: [.zero, CGPoint(x: 43.9, y: 43.9)]).groups == [[id(0), id(1)]])
    }

    @Test("회전하지 않은 지도에서 떨어져 있어도 회전하면 겹치는 마커는 함께 묶는다")
    func markersCollidingOnlyWhenRotated_joinSameGroup() {
        let points = [CGPoint.zero, CGPoint(x: 45, y: 0)]
        let arrangement = arrange(points: points)

        #expect(arrangement.groups == [[id(0), id(1)]])
        for bearing in stride(from: 0.0, to: 360, by: 15) {
            #expect(collisionCount(
                points: points,
                arrangement: arrangement,
                zoomLevel: separationZoomLevel,
                bearing: bearing
            ) == 0)
        }
    }

    @Test("민락점처럼 1m보다 조금 떨어진 네 지점은 펼쳐지는 줌부터 겹치지 않는다")
    func minrakBooths_areSeparatedFromLayoutZoom() {
        // 최대 줌 화면에서 잰 포토그레이, 포토랩플러스, 플랜비스튜디오, 포토이즘의 상대 위치입니다.
        let points = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: -11.7, y: -13.9),
            CGPoint(x: 19, y: -9.5),
            CGPoint(x: 14.5, y: -30.7)
        ]
        let arrangement = arrange(points: points)

        #expect(arrangement.groups == [(0..<4).map(id)])
        #expect(collisionCount(points: points, arrangement: arrangement, zoomLevel: separationZoomLevel) == 0)
        #expect(collisionCount(points: points, arrangement: arrangement, zoomLevel: layoutZoomLevel) == 0)
    }

    @Test("같은 좌표의 마커는 최대 줌에서 겹치지 않는다", arguments: [2, 3, 7, 8, 9, 24])
    func sameCoordinateMarkers_areSeparated(count: Int) {
        let points = Array(repeating: CGPoint.zero, count: count)
        let arrangement = arrange(points: points)

        #expect(arrangement.groups.map(\.count) == [count])
        #expect(collisionCount(points: points, arrangement: arrangement, zoomLevel: separationZoomLevel) == 0)
    }

    @Test("펼친 그룹이 주변 마커와 겹치면 함께 묶어 다시 배치한다")
    func expandedGroupCollidingWithNeighbor_absorbsNeighbor() {
        // 세 번째 마커는 원본 위치에서는 겹치지 않지만, 두 마커가 위아래로 펼쳐지면 겹칩니다.
        let points = [CGPoint.zero, CGPoint.zero, CGPoint(x: 0, y: 60)]
        let arrangement = arrange(points: points)

        #expect(arrangement.groups == [(0..<3).map(id)])
        #expect(collisionCount(points: points, arrangement: arrangement, zoomLevel: separationZoomLevel) == 0)
    }

    @Test("일렬로 이어진 마커도 최대 줌에서 겹치지 않는다")
    func chainedMarkers_areSeparated() {
        let points = (0..<10).map { CGPoint(x: Double($0) * 34, y: 0) }
        let arrangement = arrange(points: points)

        #expect(collisionCount(points: points, arrangement: arrangement, zoomLevel: separationZoomLevel) == 0)
    }

    @Test("무작위로 밀집한 마커도 최대 줌에서 지도 방향과 무관하게 겹치지 않는다")
    func randomDenseMarkers_areSeparated() {
        var generator = SeededGenerator(state: 463)

        for _ in 0..<300 {
            let spread = Double.random(in: 20...400, using: &generator)
            let points = (0..<Int.random(in: 2...16, using: &generator)).map { _ in
                CGPoint(
                    x: Double.random(in: 0...spread, using: &generator),
                    y: Double.random(in: 0...spread, using: &generator)
                )
            }
            let arrangement = arrange(points: points)

            for bearing in stride(from: 0.0, to: 90, by: 15) {
                #expect(collisionCount(
                    points: points,
                    arrangement: arrangement,
                    zoomLevel: separationZoomLevel,
                    bearing: bearing
                ) == 0)
            }
        }
    }

    @Test("그룹은 원본 좌표의 중심 둘레에 배치한다")
    func group_isArrangedAroundCenter() {
        let arrangement = arrange(points: [CGPoint(x: 0, y: 0), CGPoint(x: 20, y: 10)])
        let points = [id(0), id(1)].compactMap { arrangement.coordinates[$0] }.map(relativePoint)

        #expect(points.count == 2)
        #expect(abs(points.reduce(0) { $0 + $1.x } / 2 - 10) < 0.01)
        #expect(abs(points.reduce(0) { $0 + $1.y } / 2 - 5) < 0.01)
    }

    @Test("식별자와 좌표의 짝이 같으면 등록 순서가 달라도 배치가 같다")
    func reorderedInput_keepsArrangement() {
        let entries = (0..<12).map { (id($0), coordinate(at: CGPoint(x: Double($0 * 7 % 5) * 20, y: Double($0) * 9))) }
        let first = arrange(Dictionary(uniqueKeysWithValues: entries))
        let second = arrange(Dictionary(uniqueKeysWithValues: entries.reversed()))

        #expect(first.groups.isEmpty == false)
        #expect(first == second)
    }

    @Test("그룹 구성이 바뀌면 기존 마커의 클러스터 등록 정보도 교체한다")
    func changedGroup_replacesExistingMarkerRegistration() {
        let previousPosition = NMGLatLng(lat: 37.4979, lng: 127.0276)
        let updatedPosition = NMGLatLng(lat: 37.4980, lng: 127.0276)
        let previousTag = NaverMapRepresentable.BoothClusterTag(
            brandID: 1,
            overlappingGroupID: ["B", "C"]
        )
        let updatedTag = NaverMapRepresentable.BoothClusterTag(
            brandID: 1,
            overlappingGroupID: ["A", "B", "C"]
        )
        let key = NaverMapRepresentable.BoothClusteringKey(
            identifier: "B",
            position: previousPosition,
            tag: previousTag
        )

        #expect(key.matches(position: previousPosition, tag: previousTag))
        #expect(key.matches(position: updatedPosition, tag: updatedTag) == false)
    }

    @Test("근접 그룹은 브랜드가 달라도 분리 줌 전까지 거리 기반 클러스터링을 유지한다")
    func nearbyGroupWithDifferentBrands_usesDistanceClustering() {
        let firstBrand = NaverMapRepresentable.BoothClusterTag(brandID: 1)
        let secondBrand = NaverMapRepresentable.BoothClusterTag(brandID: 2)
        let firstGroupTag = NaverMapRepresentable.BoothClusterTag(
            brandID: 1,
            overlappingGroupID: ["A", "B"]
        )
        let secondGroupTag = NaverMapRepresentable.BoothClusterTag(
            brandID: 2,
            overlappingGroupID: ["A", "B"]
        )

        #expect(NaverMapRepresentable.ClusterStrategy.shouldUseDefaultDistance(
            zoom: 18,
            firstTag: firstGroupTag,
            secondTag: secondGroupTag
        ))
        #expect(NaverMapRepresentable.ClusterStrategy.shouldUseDefaultDistance(
            zoom: 19,
            firstTag: firstGroupTag,
            secondTag: secondGroupTag
        ) == false)
        #expect(NaverMapRepresentable.ClusterStrategy.shouldUseDefaultDistance(
            zoom: 19,
            firstTag: firstGroupTag,
            secondTag: NaverMapRepresentable.BoothClusterTag(
                brandID: 1,
                overlappingGroupID: ["A", "B"]
            )
        ) == false)
        #expect(NaverMapRepresentable.ClusterStrategy.shouldUseDefaultDistance(
            zoom: 18,
            firstTag: firstGroupTag,
            secondTag: firstBrand
        ))
        #expect(NaverMapRepresentable.ClusterStrategy.shouldUseDefaultDistance(
            zoom: 18,
            firstTag: firstBrand,
            secondTag: secondBrand
        ) == false)
        #expect(firstBrand == firstGroupTag)
        #expect(
            NaverMapRepresentable.BoothClusterTag(
                brandID: nil,
                overlappingGroupID: ["A", "B"]
            ) != NaverMapRepresentable.BoothClusterTag(
                brandID: nil,
                overlappingGroupID: ["C", "D"]
            )
        )
    }

    @Test("선택한 마커는 어느 줌에서도 클러스터링하지 않는다", arguments: [12, 14, 18, 19])
    func selectedMarker_isExcludedFromClustering(zoom: Int) {
        let selected = NaverMapRepresentable.BoothClusterTag(
            brandID: 1,
            overlappingGroupID: ["A", "B"],
            isSelected: true
        )
        let sibling = NaverMapRepresentable.BoothClusterTag(brandID: 1, overlappingGroupID: ["A", "B"])

        #expect(NaverMapRepresentable.ClusterStrategy.shouldUseDefaultDistance(
            zoom: zoom,
            firstTag: selected,
            secondTag: sibling
        ) == false)
        #expect(NaverMapRepresentable.ClusterStrategy.shouldUseDefaultDistance(
            zoom: zoom,
            firstTag: sibling,
            secondTag: selected
        ) == false)
    }

    @Test("선택이 바뀌면 이전 마커와 새로 고른 마커의 클러스터 등록 정보만 교체한다")
    func changedSelection_replacesOnlyAffectedMarkerRegistrations() {
        let booths = ["A", "B", "C"].map { makePhotoBooth(id: $0) }
        let position = NMGLatLng(lat: 37.4979, lng: 127.0276)
        let previousTags = NaverMapRepresentable.BoothClusterTag.tags(
            for: booths,
            overlappingGroups: [["A", "B", "C"]],
            selectedBoothID: "A"
        )
        let updatedTags = NaverMapRepresentable.BoothClusterTag.tags(
            for: booths,
            overlappingGroups: [["A", "B", "C"]],
            selectedBoothID: "B"
        )
        let replacedIDs = booths.map(\.id).filter { id in
            guard let previousTag = previousTags[id], let updatedTag = updatedTags[id] else { return true }
            return NaverMapRepresentable.BoothClusteringKey(identifier: id, position: position, tag: previousTag)
                .matches(position: position, tag: updatedTag) == false
        }

        #expect(replacedIDs == ["A", "B"])
    }

    @Test("좌표가 그대로여도 속한 그룹이 바뀌면 마커의 클러스터 등록 정보를 교체한다")
    func changedGroupOnly_replacesExistingMarkerRegistration() {
        let position = NMGLatLng(lat: 37.4979, lng: 127.0276)
        let previousTag = NaverMapRepresentable.BoothClusterTag(brandID: 1, overlappingGroupID: ["A", "B"])
        let updatedTag = NaverMapRepresentable.BoothClusterTag(brandID: 1, overlappingGroupID: ["A", "B", "C"])
        let key = NaverMapRepresentable.BoothClusteringKey(identifier: "A", position: position, tag: previousTag)

        #expect(key.matches(position: position, tag: previousTag))
        #expect(key.matches(position: position, tag: updatedTag) == false)
    }

    @Test("마커와 무관한 상세 정보 변경은 표현 상태를 갱신하지 않는다")
    func nonVisualBoothChanges_keepMarkerPresentationState() {
        let original = makePhotoBooth(address: "기존 주소", nearbyDistance: nil)
        let changed = makePhotoBooth(address: "변경된 주소", nearbyDistance: GeographicDistance(meters: 120))

        #expect(PhotoBoothMarkerPresentationState(booth: original) == PhotoBoothMarkerPresentationState(booth: changed))
    }

    @Test("즐겨찾기 변경은 마커 표현 상태를 갱신한다")
    func favoriteChange_updatesMarkerPresentationState() {
        let normal = makePhotoBooth(isFavorite: false)
        let favorite = makePhotoBooth(isFavorite: true)

        #expect(PhotoBoothMarkerPresentationState(booth: normal) != PhotoBoothMarkerPresentationState(booth: favorite))
    }

    private func id(_ index: Int) -> String {
        String(format: "source:%02d", index)
    }

    /// 최대 줌에서 기준 좌표로부터 떨어진 화면 거리(pt)로 지리 좌표를 만듭니다.
    private func coordinate(at point: CGPoint) -> GeographicCoordinate {
        let originPoint = MapScreenProjection.point(for: origin, zoomLevel: separationZoomLevel)
        return MapScreenProjection.coordinate(
            for: CGPoint(x: originPoint.x + point.x, y: originPoint.y + point.y),
            zoomLevel: separationZoomLevel
        )
    }

    private func relativePoint(for coordinate: GeographicCoordinate) -> CGPoint {
        let originPoint = MapScreenProjection.point(for: origin, zoomLevel: separationZoomLevel)
        let point = MapScreenProjection.point(for: coordinate, zoomLevel: separationZoomLevel)
        return CGPoint(x: point.x - originPoint.x, y: point.y - originPoint.y)
    }

    private func arrange(points: [CGPoint]) -> OverlappingMarkerArrangement<String> {
        arrange(Dictionary(uniqueKeysWithValues: points.enumerated().map { (id($0.offset), coordinate(at: $0.element)) }))
    }

    private func arrange(_ coordinates: [String: GeographicCoordinate]) -> OverlappingMarkerArrangement<String> {
        OverlappingMarkerArranger.arrange(
            coordinates: coordinates,
            markerSize: markerSize,
            separationZoomLevel: separationZoomLevel,
            layoutZoomLevel: layoutZoomLevel
        )
    }

    /// 지정한 줌과 지도 방향에서 상호작용 영역이 겹치는 마커 쌍의 수를 셉니다. 좌표 변환 오차로 맞닿은 영역은 겹침으로 보지 않습니다.
    private func collisionCount(
        points: [CGPoint],
        arrangement: OverlappingMarkerArrangement<String>,
        zoomLevel: Double,
        bearing: Double = .zero
    ) -> Int {
        let tolerance: CGFloat = 0.001
        let center = MapScreenProjection.point(for: origin, zoomLevel: zoomLevel)
        let rotation = CGAffineTransform(rotationAngle: bearing * .pi / 180)
        let displayPoints = points.enumerated().map { index, point in
            let displayPoint = MapScreenProjection.point(
                for: arrangement.coordinates[id(index)] ?? coordinate(at: point),
                zoomLevel: zoomLevel
            )
            return CGPoint(x: displayPoint.x - center.x, y: displayPoint.y - center.y).applying(rotation)
        }
        return displayPoints.indices.reduce(into: 0) { count, first in
            for second in displayPoints.indices where second > first {
                let isColliding = abs(displayPoints[first].x - displayPoints[second].x) < markerSize.width - tolerance
                    && abs(displayPoints[first].y - displayPoints[second].y) < markerSize.height - tolerance
                if isColliding { count += 1 }
            }
        }
    }

    private func makeOffsets(count: Int) -> [CGPoint] {
        OverlappingMarkerLayout.offsets(count: count, markerSize: markerSize)
    }

    private func markerFrame(at offset: CGPoint) -> CGRect {
        CGRect(
            x: offset.x - markerSize.width / 2,
            y: offset.y - markerSize.height,
            width: markerSize.width,
            height: markerSize.height
        )
    }

    private func makePhotoBooth(
        id: String = "source:A:1",
        address: String = "주소",
        nearbyDistance: GeographicDistance? = nil,
        isFavorite: Bool = false
    ) -> PhotoBooth {
        PhotoBooth(
            id: id,
            brand: PhotoBoothBrand(
                id: 1,
                name: "브랜드",
                englishName: "Brand",
                imageURL: URL(string: "https://example.com/brand.png")
            ),
            name: "강남점",
            coordinate: GeographicCoordinate(latitude: 37.4979, longitude: 127.0276),
            address: address,
            nearbyDistance: nearbyDistance,
            isFavorite: isFavorite
        )
    }
}

/// 실행할 때마다 같은 난수를 만들어 실패를 재현할 수 있게 합니다.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
