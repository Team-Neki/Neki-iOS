//
//  CollaborationEndpoint.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

enum CollaborationEndpoint {
    case fetchCollaborations(dto: FetchCollaborationsDTO.Request)
    case fetchFilter(dto: FetchCollaborationFilterDTO.Request)
    case fetchBanners
    case fetchDetail(id: Collaboration.ID)
}


// MARK: - CollaborationEndpoint + Endpoint

extension CollaborationEndpoint: Endpoint {
    var authorizationType: AuthorizationType { .bearer }

    var contentType: HTTPContentType { .json }

    var path: String {
        switch self {
        case .fetchCollaborations: return "/v1/collaborations"
        case .fetchFilter: return "/v1/collaborations/filter"
        case .fetchBanners: return "/v1/collaborations/banners"
        case let .fetchDetail(id): return "/v1/collaborations/\(id)"
        }
    }

    var method: HTTPMethodType {
        switch self {
        // 조회이지만 조건을 body로 받아서 POST입니다.
        case .fetchCollaborations, .fetchFilter: return .post
        case .fetchBanners, .fetchDetail: return .get
        }
    }

    var body: (any Encodable)? {
        switch self {
        case let .fetchCollaborations(dto): return dto
        case let .fetchFilter(dto): return dto
        case .fetchBanners, .fetchDetail: return nil
        }
    }
}
