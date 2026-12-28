//
//  DefaultCollaborationRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/28/26.
//

import Dependencies
import Foundation
import Testing
@testable import Neki_iOS

struct DefaultCollaborationRepositoryTests {
    @Test("목록은 조건·페이지·크기를 담아 요청하고, 내려온 순서와 다음 페이지 여부를 그대로 돌려준다")
    func fetchCollaborations_requestsPageAndKeepsServerOrder() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        { "collaborations": [\(Self.item(id: 2, status: "UPCOMING")), \(Self.item(id: 1, status: "ONGOING"))], "hasNext": true }
        """)
        let filter = CollaborationListFilter(brandIDs: [3])

        let page = try await makeRepository(networkProvider).fetchCollaborations(filter: filter, page: 1, size: 20)

        let endpoint = try #require(await networkProvider.endpoints.first)
        let expectedBody: [String: Any] = [
            "filterGroup": ["brandFilter": ["brands": [["brandId": 3]]]],
            "page": 1,
            "size": 20
        ]
        #expect(endpoint.path == "/v1/collaborations")
        #expect(try bodyObject(of: endpoint) == expectedBody as NSDictionary)
        #expect(page.collaborations.map(\.id) == [2, 1])
        #expect(page.collaborations.map(\.status) == [.upcoming, .ongoing])
        #expect(page.hasNext)
    }

    @Test("콜라보 한 건의 이름·이미지·브랜드·기간·새 콜라보 표시를 읽는다")
    func fetchCollaborations_readsEveryField() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        {
          "collaborations": [{
            "collaborationId": 15,
            "collaborationImageUrl": "https://example.com/collaboration/15.jpg",
            "collaborationName": "겨울 눈사람 한정 프레임",
            "brandId": 1,
            "brandName": "포토이즘",
            "brandImageUrl": "https://example.com/logo/photoism.png",
            "status": "END",
            "startDate": "2026-09-04T00:00:00",
            "endDate": "2026-11-08T23:59:59",
            "isNew": true
          }],
          "hasNext": false
        }
        """)

        let page = try await makeRepository(networkProvider).fetchCollaborations(filter: CollaborationListFilter(), page: 0, size: 20)

        // 시간대 표시가 없는 서버 날짜는 한국 시각입니다.
        #expect(page == CollaborationPage(
            collaborations: [
                Collaboration(
                    id: 15,
                    name: "겨울 눈사람 한정 프레임",
                    imageURL: URL(string: "https://example.com/collaboration/15.jpg"),
                    brand: CollaborationBrand(id: 1, name: "포토이즘", imageURL: URL(string: "https://example.com/logo/photoism.png")),
                    status: .ended,
                    startDate: try ServerDateCodec().decode("2026-09-03T15:00:00Z"),
                    endDate: try ServerDateCodec().decode("2026-11-08T14:59:59Z"),
                    isNew: true
                )
            ],
            hasNext: false
        ))
    }

    @Test("날짜와 로고가 null이거나 빠져 있어도 콜라보를 돌려준다")
    func fetchCollaborations_withoutDatesAndLogo_keepsCollaborations() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        {
          "collaborations": [
            { "collaborationId": 1, "collaborationImageUrl": "https://example.com/1.jpg", "collaborationName": "기간 미정", "brandId": 1, "brandName": "포토이즘", "brandImageUrl": null, "status": "ONGOING", "startDate": null, "endDate": null, "isNew": false },
            { "collaborationId": 2, "collaborationImageUrl": "https://example.com/2.jpg", "collaborationName": "값이 빠진 콜라보", "brandId": 2, "brandName": "하루필름", "status": "ONGOING", "isNew": false }
          ],
          "hasNext": false
        }
        """)

        let page = try await makeRepository(networkProvider).fetchCollaborations(filter: CollaborationListFilter(), page: 0, size: 20)

        #expect(page.collaborations.map(\.id) == [1, 2])
        #expect(page.collaborations.allSatisfy { $0.startDate == nil && $0.endDate == nil && $0.brand.imageURL == nil })
    }

    @Test("날짜·로고·새 콜라보 표시를 읽지 못해도 그 값만 비우고 콜라보는 돌려준다")
    func fetchCollaborations_withUnreadableDisplayValues_keepsCollaboration() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        {
          "collaborations": [
            { "collaborationId": 1, "collaborationImageUrl": "https://example.com/1.jpg", "collaborationName": "값이 이상한 콜라보", "brandId": 1, "brandName": "포토이즘", "brandImageUrl": 7, "status": "UPCOMING", "startDate": "곧 오픈", "endDate": 20261108, "isNew": "Y" },
            \(Self.item(id: 2, status: "ONGOING"))
          ],
          "hasNext": false
        }
        """)

        let page = try await makeRepository(networkProvider).fetchCollaborations(filter: CollaborationListFilter(), page: 0, size: 20)

        let collaboration = try #require(page.collaborations.first)
        #expect(page.collaborations.map(\.id) == [1, 2])
        #expect(collaboration.name == "값이 이상한 콜라보")
        #expect(collaboration.status == .upcoming)
        #expect(collaboration.startDate == nil)
        #expect(collaboration.endDate == nil)
        #expect(collaboration.brand.imageURL == nil)
        #expect(collaboration.isNew == false)
    }

    @Test("모르는 진행 상태의 콜라보만 빼고 나머지는 돌려준다")
    func fetchCollaborations_withUnknownStatus_dropsOnlyThatCollaboration() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        { "collaborations": [\(Self.item(id: 1, status: "ONGOING")), \(Self.item(id: 2, status: "PAUSED")), \(Self.item(id: 3, status: "END"))], "hasNext": false }
        """)

        let page = try await makeRepository(networkProvider).fetchCollaborations(filter: CollaborationListFilter(), page: 0, size: 20)

        #expect(page.collaborations.map(\.id) == [1, 3])
        #expect(page.collaborations.map(\.status) == [.ongoing, .ended])
    }

    @Test("배너는 내려온 순서대로 돌려주고, 진행 중인 콜라보가 없으면 빈 목록이다")
    func fetchBanners_keepsServerOrder() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        { "collaborations": [\(Self.item(id: 9, status: "ONGOING")), \(Self.item(id: 4, status: "ONGOING"))] }
        """)
        let emptyNetworkProvider = CollaborationNetworkProviderStub(data: #"{ "collaborations": [] }"#)

        let banners = try await makeRepository(networkProvider).fetchBanners()
        let emptyBanners = try await makeRepository(emptyNetworkProvider).fetchBanners()

        let endpoint = try #require(await networkProvider.endpoints.first)
        #expect(endpoint.path == "/v1/collaborations/banners")
        #expect(endpoint.method == .get)
        #expect(banners.map(\.id) == [9, 4])
        #expect(emptyBanners.isEmpty)
    }

    @Test("필터 칩은 조건을 담아 요청하고, 브랜드와 진행 상태별 건수를 돌려준다")
    func fetchFilterOptions_returnsBrandAndStatusCounts() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        {
          "brandFilter": [{ "id": 1, "name": "포토이즘", "count": 3 }, { "id": 2, "name": "하루필름", "count": 0 }],
          "statusFilter": [{ "type": "ONGOING", "count": 2 }, { "type": "UPCOMING", "count": 1 }, { "type": "PAUSED", "count": 4 }, { "type": "END", "count": 0 }]
        }
        """)
        let filter = CollaborationListFilter(brandIDs: [1], statuses: [.ongoing, .upcoming])

        let options = try await makeRepository(networkProvider).fetchFilterOptions(filter: filter)

        let endpoint = try #require(await networkProvider.endpoints.first)
        let expectedBody: [String: Any] = [
            "filterGroup": [
                "brandFilter": ["brands": [["brandId": 1]]],
                "statusFilter": ["statuses": [["type": "ONGOING"], ["type": "UPCOMING"]]]
            ] as [String: Any]
        ]
        #expect(endpoint.path == "/v1/collaborations/filter")
        #expect(try bodyObject(of: endpoint) == expectedBody as NSDictionary)
        // 모르는 진행 상태의 칩은 뺍니다.
        #expect(options == CollaborationFilterOptions(
            brands: [.init(id: 1, name: "포토이즘", count: 3), .init(id: 2, name: "하루필름", count: 0)],
            statuses: [.init(status: .ongoing, count: 2), .init(status: .upcoming, count: 1), .init(status: .ended, count: 0)]
        ))
    }

    @Test("상세는 이미지를 순서대로 돌려주고 첫 장을 대표 이미지로 쓴다")
    func fetchDetail_readsEveryField() async throws {
        let networkProvider = CollaborationNetworkProviderStub(data: """
        {
          "collaborationId": 15,
          "collaborationImages": [{ "imageUrl": "https://example.com/15/1.jpg" }, { "imageUrl": "https://example.com/15/2.jpg" }],
          "collaborationName": "겨울 눈사람 한정 프레임",
          "brandId": 1,
          "brandImageUrl": "https://example.com/logo/photoism.png",
          "brandName": "포토이즘",
          "status": "UPCOMING",
          "startDate": "2026-12-06T00:00:00",
          "endDate": null,
          "isNew": true,
          "description": "눈사람과 함께 찍는 겨울 한정 프레임",
          "sourceUrl": "https://www.instagram.com/p/example",
          "sourceType": "INSTAGRAM"
        }
        """)

        let detail = try await makeRepository(networkProvider).fetchDetail(id: 15)

        let endpoint = try #require(await networkProvider.endpoints.first)
        #expect(endpoint.path == "/v1/collaborations/15")
        #expect(endpoint.method == .get)
        #expect(detail == CollaborationDetail(
            collaboration: Collaboration(
                id: 15,
                name: "겨울 눈사람 한정 프레임",
                imageURL: URL(string: "https://example.com/15/1.jpg"),
                brand: CollaborationBrand(id: 1, name: "포토이즘", imageURL: URL(string: "https://example.com/logo/photoism.png")),
                status: .upcoming,
                startDate: try ServerDateCodec().decode("2026-12-05T15:00:00Z"),
                endDate: nil,
                isNew: true
            ),
            imageURLs: [URL(string: "https://example.com/15/1.jpg"), URL(string: "https://example.com/15/2.jpg")].compactMap { $0 },
            description: "눈사람과 함께 찍는 겨울 한정 프레임",
            sourceURL: URL(string: "https://www.instagram.com/p/example"),
            sourceType: .instagram
        ))
    }

    @Test("본문·원문 링크·기간이 없는 상세도 돌려주고, 모르는 원문 종류는 비워 둔다")
    func fetchDetail_withoutOptionalValues_keepsDetail() async throws {
        let withoutValues = CollaborationNetworkProviderStub(data: """
        { "collaborationId": 1, "collaborationImages": [{ "imageUrl": "https://example.com/1.jpg" }], "collaborationName": "기간 미정", "brandId": 1, "brandName": "포토이즘", "status": "ONGOING", "isNew": false }
        """)
        let unknownSourceType = CollaborationNetworkProviderStub(data: """
        { "collaborationId": 2, "collaborationImages": [{ "imageUrl": "https://example.com/2.jpg" }], "collaborationName": "블로그 원문", "brandId": 1, "brandName": "포토이즘", "status": "ONGOING", "isNew": false, "sourceUrl": "https://example.com/post/2", "sourceType": "BLOG" }
        """)

        let detail = try await makeRepository(withoutValues).fetchDetail(id: 1)
        let detailWithUnknownSourceType = try await makeRepository(unknownSourceType).fetchDetail(id: 2)

        #expect(detail.collaboration.startDate == nil)
        #expect(detail.collaboration.endDate == nil)
        #expect(detail.description == nil)
        #expect(detail.sourceURL == nil)
        #expect(detail.sourceType == nil)
        #expect(detailWithUnknownSourceType.sourceURL == URL(string: "https://example.com/post/2"))
        #expect(detailWithUnknownSourceType.sourceType == nil)
    }

    @Test("없거나 더는 볼 수 없는 콜라보의 상세는 notFound로 알린다")
    func fetchDetail_whenCollaborationIsGone_throwsNotFound() async {
        let errors: [NetworkError] = [.badRequestError(resultCode: "D-04"), .notFound]

        for error in errors {
            let networkProvider = CollaborationNetworkProviderStub(error: error)

            await #expect(throws: CollaborationError.notFound) {
                try await makeRepository(networkProvider).fetchDetail(id: 15)
            }
        }
    }

    @Test("다른 이유로 실패한 상세 요청은 없는 콜라보로 보지 않는다")
    func fetchDetail_whenRequestFailsForOtherReason_throwsNetworkError() async {
        let errors: [NetworkError] = [.badRequestError(resultCode: "D-01"), .badRequestError(resultCode: nil), .internalServerError]

        for error in errors {
            let networkProvider = CollaborationNetworkProviderStub(error: error)

            await #expect(throws: NetworkError.self) {
                try await makeRepository(networkProvider).fetchDetail(id: 15)
            }
        }
    }

    @Test("내용이 빈 응답과 모르는 진행 상태의 상세는 실패로 알린다")
    func fetch_withUnusableResponse_throwsNetworkError() async {
        let emptyNetworkProvider = CollaborationNetworkProviderStub(data: nil)
        let unknownStatusNetworkProvider = CollaborationNetworkProviderStub(data: """
        { "collaborationId": 1, "collaborationImages": [{ "imageUrl": "https://example.com/1.jpg" }], "collaborationName": "멈춘 콜라보", "brandId": 1, "brandName": "포토이즘", "status": "PAUSED", "isNew": false }
        """)
        let repository = makeRepository(emptyNetworkProvider)

        await #expect(throws: NetworkError.self) {
            try await repository.fetchCollaborations(filter: CollaborationListFilter(), page: 0, size: 20)
        }
        await #expect(throws: NetworkError.self) {
            try await repository.fetchFilterOptions(filter: CollaborationListFilter())
        }
        await #expect(throws: NetworkError.self) {
            try await repository.fetchBanners()
        }
        await #expect(throws: NetworkError.self) {
            try await repository.fetchDetail(id: 1)
        }
        await #expect(throws: NetworkError.self) {
            try await makeRepository(unknownStatusNetworkProvider).fetchDetail(id: 1)
        }
    }
}

private extension DefaultCollaborationRepositoryTests {
    func makeRepository(_ networkProvider: any NetworkProvider) -> DefaultCollaborationRepository {
        withDependencies {
            $0.networkProvider = networkProvider
        } operation: {
            DefaultCollaborationRepository()
        }
    }

    /// 요청 body를 실제 요청과 같은 인코더로 인코딩한 뒤, 키 순서와 상관없이 비교할 수 있도록 객체로 되돌립니다.
    func bodyObject(of endpoint: CollaborationEndpoint) throws -> NSDictionary {
        let body = try #require(endpoint.body)
        let data = try CollaborationEndpoint.defaultEncoder.encode(body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    /// 목록·배너 응답의 콜라보 한 건입니다.
    static func item(id: Int, status: String) -> String {
        """
        { "collaborationId": \(id), "collaborationImageUrl": "https://example.com/\(id).jpg", "collaborationName": "콜라보 \(id)", "brandId": 1, "brandName": "포토이즘", "brandImageUrl": null, "status": "\(status)", "startDate": "2026-12-01T00:00:00", "endDate": null, "isNew": false }
        """
    }
}

/// 받은 요청을 모으고, 정해 둔 `data`나 오류로 답합니다. 날짜는 실제 요청과 같은 규칙으로 읽습니다.
private actor CollaborationNetworkProviderStub: NetworkProvider {
    private(set) var endpoints: [CollaborationEndpoint] = []
    private let data: String?
    private let error: NetworkError?

    /// - Parameter data: 응답의 `data`입니다. `nil`이면 `null`로 답합니다.
    init(data: String?) {
        self.data = data
        self.error = nil
    }

    init(error: NetworkError) {
        self.data = nil
        self.error = error
    }

    func requestVoid(endpoint: Endpoint) async throws {
        throw NetworkError.networkFail
    }

    func request(endpoint: Endpoint) async throws -> BaseResponseDTO<EmptyData> {
        throw NetworkError.networkFail
    }

    func request<T: Decodable>(endpoint: Endpoint) async throws -> BaseResponseDTO<T> {
        if let endpoint = endpoint as? CollaborationEndpoint { endpoints.append(endpoint) }
        if let error { throw error }
        let response = """
        {
          "resultCode": "D-0",
          "message": "OK",
          "data": \(data ?? "null")
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = ServerDateCodec.dateDecodingStrategy
        return try decoder.decode(BaseResponseDTO<T>.self, from: Data(response.utf8))
    }
}
