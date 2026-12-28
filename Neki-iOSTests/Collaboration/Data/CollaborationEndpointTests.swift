//
//  CollaborationEndpointTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct CollaborationEndpointTests {
    @Test("목록과 필터 칩은 POST로, 배너와 상세는 body 없이 GET으로 요청한다")
    func endpoints_usePathAndMethod() {
        let filterGroup = CollaborationFilterGroupDTO(CollaborationListFilter())
        let posts: [(endpoint: CollaborationEndpoint, path: String)] = [
            (.fetchCollaborations(dto: .init(filterGroup: filterGroup, page: 0, size: 20)), "/v1/collaborations"),
            (.fetchFilter(dto: .init(filterGroup: filterGroup)), "/v1/collaborations/filter")
        ]
        let gets: [(endpoint: CollaborationEndpoint, path: String)] = [
            (.fetchBanners, "/v1/collaborations/banners"),
            (.fetchDetail(id: 7), "/v1/collaborations/7")
        ]

        for (endpoint, path) in posts {
            #expect(endpoint.path == path)
            #expect(endpoint.method == .post)
            #expect(endpoint.authorizationType == .bearer)
        }
        for (endpoint, path) in gets {
            #expect(endpoint.path == path)
            #expect(endpoint.method == .get)
            #expect(endpoint.body == nil)
            #expect(endpoint.authorizationType == .bearer)
        }
    }

    @Test("조건이 없어도 filterGroup을 {}로 담고 페이지 번호와 크기를 함께 보낸다")
    func fetchCollaborations_withoutFilter_sendsEmptyFilterGroup() throws {
        let endpoint = CollaborationEndpoint.fetchCollaborations(dto: .init(
            filterGroup: CollaborationFilterGroupDTO(CollaborationListFilter()),
            page: 0,
            size: 20
        ))

        let expectedBody: [String: Any] = [
            "filterGroup": [String: Any](),
            "page": 0,
            "size": 20
        ]
        #expect(try bodyObject(of: endpoint) == expectedBody as NSDictionary)
    }

    @Test("브랜드·진행 상태·뺄 콜라보를 서버가 받는 모양으로, 늘 같은 순서로 담는다")
    func fetchCollaborations_withFilter_sendsEachConditionInFixedOrder() throws {
        let filter = CollaborationListFilter(
            brandIDs: [12, 3],
            statuses: [.ended, .upcoming, .ongoing],
            excludedCollaborationIDs: [40, 7]
        )
        let endpoint = CollaborationEndpoint.fetchCollaborations(dto: .init(
            filterGroup: CollaborationFilterGroupDTO(filter),
            page: 2,
            size: 20
        ))

        let expectedBody: [String: Any] = [
            "filterGroup": [
                "brandFilter": ["brands": [["brandId": 3], ["brandId": 12]]],
                "statusFilter": ["statuses": [["type": "ONGOING"], ["type": "UPCOMING"], ["type": "END"]]],
                "excludeCollaborationFilter": ["collaborations": [["collaborationId": 7], ["collaborationId": 40]]]
            ] as [String: Any],
            "page": 2,
            "size": 20
        ]
        #expect(try bodyObject(of: endpoint) == expectedBody as NSDictionary)
    }

    @Test("필터 칩 요청은 조건만 담고 페이지는 담지 않는다")
    func fetchFilter_sendsFilterGroupOnly() throws {
        let filter = CollaborationListFilter(statuses: [.ongoing, .upcoming])
        let endpoint = CollaborationEndpoint.fetchFilter(dto: .init(filterGroup: CollaborationFilterGroupDTO(filter)))

        let expectedBody: [String: Any] = [
            "filterGroup": [
                "statusFilter": ["statuses": [["type": "ONGOING"], ["type": "UPCOMING"]]]
            ]
        ]
        #expect(try bodyObject(of: endpoint) == expectedBody as NSDictionary)
    }
}

private extension CollaborationEndpointTests {
    /// 요청 body를 실제 요청과 같은 인코더로 인코딩한 뒤, 키 순서와 상관없이 비교할 수 있도록 객체로 되돌립니다.
    func bodyObject(of endpoint: CollaborationEndpoint) throws -> NSDictionary {
        let body = try #require(endpoint.body)
        let data = try CollaborationEndpoint.defaultEncoder.encode(body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }
}
