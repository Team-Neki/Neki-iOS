//
//  FetchCollaborationFilterDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 콜라보 목록에서 고를 수 있는 필터 칩 조회
///
/// 목록 조회와 같은 조건을 보내지만 페이지는 받지 않아 요청 타입을 따로 둡니다.
enum FetchCollaborationFilterDTO {
    struct Request: Encodable {
        /// 조회 조건입니다. 조건이 없어도 `{}`로 담아야 합니다.
        let filterGroup: CollaborationFilterGroupDTO
    }

    struct Response: Decodable {
        let brandFilters: [BrandFilter]
        let statusFilters: [StatusFilter]

        enum CodingKeys: String, CodingKey {
            case brandFilters = "brandFilter"
            case statusFilters = "statusFilter"
        }

        /// 브랜드 이미지는 내려오지 않습니다. 브랜드 전체 조회에서 받은 값을 ID로 찾아 채웁니다.
        struct BrandFilter: Decodable {
            let id: Int
            let name: String
            /// 요청에 담은 조건을 모두 적용한 목록 안에 있는 이 브랜드의 콜라보 수입니다.
            let count: Int
        }

        struct StatusFilter: Decodable {
            /// `ONGOING`·`UPCOMING`·`END` 가운데 하나입니다.
            let type: String
            /// 요청에 담은 조건을 모두 적용한 목록 안에 있는 이 상태의 콜라보 수입니다.
            let count: Int
        }

        /// 모르는 진행 상태의 칩은 뺍니다.
        func toEntity() -> CollaborationFilterOptions {
            CollaborationFilterOptions(
                brands: brandFilters.map { CollaborationFilterOptions.Brand(id: $0.id, name: $0.name, count: $0.count) },
                statuses: statusFilters.compactMap { filter in
                    CollaborationStatusDTO(rawValue: filter.type).map { CollaborationFilterOptions.Status(status: $0.toEntity(), count: filter.count) }
                }
            )
        }
    }
}
