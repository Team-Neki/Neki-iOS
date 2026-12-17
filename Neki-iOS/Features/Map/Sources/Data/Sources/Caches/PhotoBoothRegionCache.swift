//
//  PhotoBoothRegionCache.swift
//  Neki-iOS
//
//  Created by SwainYun on 8/30/26.
//

import Foundation

/// 확장된 지도 영역별 포토부스 조회 결과와 캐시 메타데이터를 보관합니다.
///
/// 조회 시 주입된 신선도 정책을 적용하여 데이터를 구분하며,
/// 데이터 갱신과 fallback 사용 여부는 Repository급에서 결정합니다.
/// 순서와 거리는 조회에 쓴 사용자 위치에 따라 달라지므로, 영역이 같아도 위치가 다르면 따로 보관합니다.
final class PhotoBoothRegionCache {
    private final class Key: NSObject {
        let bounds: GeographicBoundingBox
        /// 조회에 쓴 사용자 위치입니다. 위치 없이 조회했으면 `nil`입니다.
        let userCoordinate: GeographicCoordinate?

        init(bounds: GeographicBoundingBox, userCoordinate: GeographicCoordinate?) {
            self.bounds = bounds
            self.userCoordinate = userCoordinate
        }

        override var hash: Int {
            var hasher = Hasher()
            hasher.combine(bounds.minLatitude)
            hasher.combine(bounds.minLongitude)
            hasher.combine(bounds.maxLatitude)
            hasher.combine(bounds.maxLongitude)
            hasher.combine(userCoordinate)
            return hasher.finalize()
        }

        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? Key else { return false }
            return bounds == other.bounds && userCoordinate == other.userCoordinate
        }
    }

    private final class Entry {
        let snapshot: PhotoBoothRegionCacheSnapshot

        init(snapshot: PhotoBoothRegionCacheSnapshot) {
            self.snapshot = snapshot
        }
    }

    private let storage: NSCache<Key, Entry>
    private let freshnessPolicy: any PhotoBoothCacheFreshnessPolicy

    init(configuration: PhotoBoothCacheConfiguration) {
        let storage = NSCache<Key, Entry>()
        storage.countLimit = configuration.maximumRegionCount
        storage.totalCostLimit = configuration.maximumPhotoBoothCount
        self.storage = storage
        freshnessPolicy = configuration.freshnessPolicy
    }

    func lookup(bounds: GeographicBoundingBox, userCoordinate: GeographicCoordinate?, now: Date) -> PhotoBoothRegionCacheLookup {
        guard let entry = storage.object(forKey: Key(bounds: bounds, userCoordinate: userCoordinate)) else { return .missing }
        guard freshnessPolicy.isFresh(metadata: entry.snapshot.metadata, now: now) else { return .stale(entry.snapshot) }
        return .fresh(entry.snapshot)
    }

    func insert(
        _ photoBooths: [PhotoBooth],
        for bounds: GeographicBoundingBox,
        userCoordinate: GeographicCoordinate?,
        metadata: PhotoBoothCacheMetadata
    ) {
        let snapshot = PhotoBoothRegionCacheSnapshot(photoBooths: photoBooths, metadata: metadata)
        storage.setObject(
            Entry(snapshot: snapshot),
            forKey: Key(bounds: bounds, userCoordinate: userCoordinate),
            cost: max(photoBooths.count, 1)
        )
    }

    func removeAll() {
        storage.removeAllObjects()
    }
}
