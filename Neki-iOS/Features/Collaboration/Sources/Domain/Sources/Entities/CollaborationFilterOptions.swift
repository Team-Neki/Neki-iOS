//
//  CollaborationFilterOptions.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

/// 콜라보 목록에서 고를 수 있는 필터 칩입니다.
///
/// 건수는 요청에 담은 조건을 모두 적용한 목록 안에서 센 값입니다.
struct CollaborationFilterOptions: Equatable, Sendable {
    /// 브랜드 칩입니다. 순서는 지도의 브랜드 필터와 같습니다.
    let brands: [Brand]
    /// 진행 상태 칩입니다.
    let statuses: [Status]

    struct Brand: Identifiable, Equatable, Sendable {
        /// 지도의 브랜드와 같은 ID입니다. 로고는 내려오지 않아, 브랜드 전체 조회 결과에서 이 ID로 찾습니다.
        let id: PhotoBoothBrand.ID
        let name: String
        /// 이 브랜드의 콜라보 수입니다. 다른 브랜드만 고른 상태에서는 0입니다.
        let count: Int
    }

    struct Status: Equatable, Sendable {
        let status: CollaborationStatus
        let count: Int
    }
}
