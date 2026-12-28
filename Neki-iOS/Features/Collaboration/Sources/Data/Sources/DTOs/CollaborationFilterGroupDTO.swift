//
//  CollaborationFilterGroupDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 콜라보 목록 요청과 필터 칩 요청이 함께 쓰는 조회 조건입니다.
///
/// 조건이 하나도 없어도 요청에 꼭 있어야 하는 필드라, 그때는 `{}`로 담아 보냅니다.
struct CollaborationFilterGroupDTO: Encodable {
    /// `nil`이면 키째 빠지고, 서버는 모든 브랜드를 조회합니다.
    let brandFilter: BrandFilter?
    /// `nil`이면 키째 빠지고, 서버는 모든 진행 상태를 조회합니다.
    let statusFilter: StatusFilter?
    /// `nil`이면 키째 빠지고, 서버는 아무 콜라보도 빼지 않습니다.
    let excludeCollaborationFilter: ExcludeCollaborationFilter?

    struct BrandFilter: Encodable {
        let brands: [Brand]
    }

    struct Brand: Encodable {
        let brandID: Int

        enum CodingKeys: String, CodingKey {
            case brandID = "brandId"
        }
    }

    struct StatusFilter: Encodable {
        let statuses: [Status]
    }

    struct Status: Encodable {
        let type: String
    }

    struct ExcludeCollaborationFilter: Encodable {
        let collaborations: [ExcludedCollaboration]
    }

    struct ExcludedCollaboration: Encodable {
        let collaborationID: Int

        enum CodingKeys: String, CodingKey {
            case collaborationID = "collaborationId"
        }
    }
}


// MARK: - CollaborationFilterGroupDTO + Entity

extension CollaborationFilterGroupDTO {
    /// 조건을 요청에 담을 모양으로 바꿉니다.
    ///
    /// 비어 있는 조건은 키째 빼고, 값은 늘 같은 순서로 담아 같은 조건이면 같은 요청이 되게 합니다.
    init(_ filter: CollaborationListFilter) {
        let brands = filter.brandIDs.sorted().map(Brand.init(brandID:))
        let statuses = CollaborationStatus.allCases
            .filter { filter.statuses.contains($0) }
            .map { Status(type: CollaborationStatusDTO($0).rawValue) }
        let excluded = filter.excludedCollaborationIDs.sorted().map(ExcludedCollaboration.init(collaborationID:))

        self.init(
            brandFilter: brands.isEmpty ? nil : BrandFilter(brands: brands),
            statusFilter: statuses.isEmpty ? nil : StatusFilter(statuses: statuses),
            excludeCollaborationFilter: excluded.isEmpty ? nil : ExcludeCollaborationFilter(collaborations: excluded)
        )
    }
}
