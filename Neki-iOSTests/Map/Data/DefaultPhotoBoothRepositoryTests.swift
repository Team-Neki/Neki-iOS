//
//  DefaultPhotoBoothRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 9/24/26.
//

import Dependencies
import Foundation
import Testing
@testable import Neki_iOS

struct DefaultPhotoBoothRepositoryTests {
    @Test("연결이 끊겨 실패한 검색은 네트워크 실패로 바꾼다")
    func searchCandidates_mapsConnectionLostToNetworkFailure() async {
        let networkProvider = ThrowingNetworkProviderStub(
            error: NetworkError.unknownError(URLError(.notConnectedToInternet))
        )
        let repository = makeRepository(networkProvider: networkProvider)

        await #expect(throws: PhotoBoothSearchFailure.network) {
            try await repository.searchCandidates(keyword: "홍대", type: .region, page: .zero, size: 10, origin: nil)
        }
    }

    @Test("따로 분류하지 않은 상태 코드로 실패한 검색은 기타 실패로 바꾼다")
    func searchCandidates_mapsUnexpectedStatusCodeToUnknownFailure() async {
        let repository = makeRepository(networkProvider: ThrowingNetworkProviderStub(error: NetworkError.networkFail))

        await #expect(throws: PhotoBoothSearchFailure.unknown) {
            try await repository.searchCandidates(keyword: "홍대", type: .region, page: .zero, size: 10, origin: nil)
        }
    }

    @Test("취소는 검색 실패로 바꾸지 않는다")
    func searchCandidates_keepsCancellation() async {
        let repository = makeRepository(networkProvider: ThrowingNetworkProviderStub(error: CancellationError()))

        await #expect(throws: CancellationError.self) {
            try await repository.searchCandidates(keyword: "홍대", type: .region, page: .zero, size: 10, origin: nil)
        }
    }

    @Test(
        "자동완성은 종류에 맞는 경로로 요청하고 응답을 그 종류의 후보로 바꾼다",
        arguments: zip(
            [PhotoBoothSearchCandidateType.region, .subwayStation, .photoBooth],
            ["/search/completion/regions", "/search/completion/stations", "/search/completion/photo-booths"]
        )
    )
    func searchCandidates_requestsCompletionPathOfType(type: PhotoBoothSearchCandidateType, path: String) async throws {
        let networkProvider = RecordingNetworkProviderStub(responses: [
            path: """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "items": [{ "keyword": "강남", "distanceKm": null }],
                "hasNext": false,
                "totalCount": 1,
                "filterGroup": {}
              }
            }
            """
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        let page = try await repository.searchCandidates(keyword: "강남", type: type, page: .zero, size: 20, origin: nil)

        #expect(await networkProvider.requestedPaths == [path])
        #expect(page.type == type)
        #expect(page.candidates.map(\.type) == [type])
    }

    @Test(
        "기준 좌표는 역·부스 자동완성에만 위도·경도로 담고 지역 자동완성에는 담지 않는다",
        arguments: zip([PhotoBoothSearchCandidateType.region, .subwayStation, .photoBooth], [false, true, true])
    )
    func searchCandidates_sendsOriginOnlyForStationsAndPhotoBooths(type: PhotoBoothSearchCandidateType, sendsOrigin: Bool) async throws {
        let emptyResponse = """
        {
          "resultCode": "D-0",
          "message": "OK",
          "data": { "items": [], "hasNext": false, "totalCount": 0, "filterGroup": {} }
        }
        """
        let networkProvider = RecordingNetworkProviderStub(responses: [
            "/search/completion/regions": emptyResponse,
            "/search/completion/stations": emptyResponse,
            "/search/completion/photo-booths": emptyResponse
        ])
        let repository = makeRepository(networkProvider: networkProvider)
        let origin = GeographicCoordinate(latitude: 37.4979, longitude: 127.0276)

        _ = try await repository.searchCandidates(keyword: "강남", type: type, page: .zero, size: 20, origin: origin)

        // 지역은 거리를 내려주지 않으므로 위치를 보내지 않습니다.
        let query = try #require(await networkProvider.requestedQueries.first ?? nil)
        #expect(query["latitude"] == (sendsOrigin ? "37.4979" : nil))
        #expect(query["longitude"] == (sendsOrigin ? "127.0276" : nil))
    }

    @Test("V2 즐겨찾기 목록과 같은 문자열 ID로 온 검색 결과 부스는 즐겨찾기 캐시를 따라 하트를 켠다")
    func readSearchResultPhotoBooths_marksPhotoBoothInV2FavoritesAsFavorite() async throws {
        let networkProvider = RecordingNetworkProviderStub(responses: [
            "/photo-booths/brand": """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": [{ "id": 1, "name": "포토이즘", "code": "PHOTOISM", "imageUrl": "" }]
            }
            """,
            "/v2/photo-booths/favorite": """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "items": [
                  {
                    "id": "source:PHOTOISM:1768232303",
                    "brandName": "포토이즘",
                    "branchName": "강남1호점",
                    "address": "서울 강남구 강남대로 396",
                    "longitude": 127.0276,
                    "latitude": 37.4979
                  }
                ]
              }
            }
            """,
            "/search/photo-booths": """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "items": [
                  {
                    "id": "source:PHOTOISM:1768232303",
                    "brandName": "포토이즘",
                    "brandCode": "PHOTOISM",
                    "branchName": "강남1호점",
                    "address": "서울 강남구 강남대로 396",
                    "latitude": 37.4979,
                    "longitude": 127.0276,
                    "distance": null,
                    "favorite": false
                  },
                  {
                    "id": "source:PHOTOISM:1768232304",
                    "brandName": "포토이즘",
                    "brandCode": "PHOTOISM",
                    "branchName": "강남2호점",
                    "address": "서울 강남구 테헤란로 101",
                    "latitude": 37.4985,
                    "longitude": 127.0281,
                    "distance": null,
                    "favorite": false
                  }
                ]
              }
            }
            """
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        // 지도 화면이 나타나면 즐겨찾기 목록으로 캐시를 채우고, 그 뒤의 검색 결과 하트는 검색 응답 대신 이 캐시를 따릅니다.
        _ = try await repository.readFavoritePhotoBooths()
        let photoBooths = try await repository.readSearchResultPhotoBooths(
            keyword: "강남역 2호선",
            filterGroup: PhotoBoothSearchFilterGroup(),
            userCoordinate: nil
        )

        #expect(photoBooths.map(\.id) == ["source:PHOTOISM:1768232303", "source:PHOTOISM:1768232304"])
        #expect(photoBooths.map(\.isFavorite) == [true, false])
    }

    @Test("즐겨찾기 목록을 받기 전에는 지도 부스 응답의 favorite으로 하트를 켠다")
    func readPhotoBooths_beforeFavoritesLoaded_usesFavoriteOfResponse() async throws {
        let networkProvider = RecordingNetworkProviderStub(responses: [
            "/photo-booths/brand": """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": [{ "id": 1, "name": "포토이즘", "code": "PHOTOISM", "imageUrl": "" }]
            }
            """,
            "/v2/photo-booths/polygon": """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "items": [
                  {
                    "id": "source:PHOTOISM:1768232303",
                    "brandName": "포토이즘",
                    "branchName": "강남1호점",
                    "address": "서울 강남구 강남대로 396",
                    "longitude": 127.0276,
                    "latitude": 37.4979,
                    "favorite": true
                  },
                  {
                    "id": "source:PHOTOISM:1768232304",
                    "brandName": "포토이즘",
                    "branchName": "강남2호점",
                    "address": "서울 강남구 테헤란로 101",
                    "longitude": 127.0281,
                    "latitude": 37.4985,
                    "favorite": false
                  }
                ]
              }
            }
            """
        ])
        let repository = makeRepository(networkProvider: networkProvider)
        let bounds = GeographicBoundingBox(minLatitude: 37.49, minLongitude: 127.02, maxLatitude: 37.51, maxLongitude: 127.04)

        var photoBooths: [PhotoBooth] = []
        for try await chunk in await repository.readPhotoBooths(in: bounds, userCoordinate: nil) {
            photoBooths += chunk
        }

        #expect(photoBooths.map(\.id) == ["source:PHOTOISM:1768232303", "source:PHOTOISM:1768232304"])
        #expect(photoBooths.map(\.isFavorite) == [true, false])
    }

    @Test("영역 조회는 받은 사용자 위치를 요청의 userLocation에 담고, 위치가 없으면 키를 뺀다")
    func readPhotoBooths_sendsUserCoordinateAsUserLocation() async throws {
        let networkProvider = RecordingNetworkProviderStub(responses: regionResponses())
        let repository = makeRepository(networkProvider: networkProvider)

        for try await _ in await repository.readPhotoBooths(in: gangnamBounds, userCoordinate: userCoordinate) {}
        for try await _ in await repository.readPhotoBooths(in: seochonBounds, userCoordinate: nil) {}

        let polygonBodies = try await networkProvider.requestedBodies(forPath: "/v2/photo-booths/polygon").map { try jsonObject($0) }
        #expect(polygonBodies.count == 2)
        #expect(polygonBodies.first?["userLocation"] as? [String: Double] == ["latitude": 37.4979, "longitude": 127.0276])
        #expect(polygonBodies.last?.keys.contains("userLocation") == false)
    }

    @Test("지역 조회 거리는 응답의 distance 대신 요청에 담은 사용자 위치에서 부스까지 잰 값을 쓴다")
    func readPhotoBooths_measuresDistanceFromUserCoordinate() async throws {
        let distanceFormatter = DistanceFormatterStub(distance: GeographicDistance(meters: 123.4))
        let repository = makeRepository(
            networkProvider: RecordingNetworkProviderStub(responses: regionResponses(distance: 999)),
            distanceFormatter: distanceFormatter
        )

        var photoBooths: [PhotoBooth] = []
        for try await chunk in await repository.readPhotoBooths(in: gangnamBounds, userCoordinate: userCoordinate) {
            photoBooths += chunk
        }

        #expect(photoBooths.map(\.nearbyDistance) == [GeographicDistance(meters: 123.4)])
        #expect(distanceFormatter.measuredPairs.value == [
            .init(source: userCoordinate, destination: GeographicCoordinate(latitude: 37.4985, longitude: 127.0281))
        ])
    }

    @Test("위치 없이 조회하면 응답에 distance가 있어도 거리를 두지 않는다")
    func readPhotoBooths_withoutUserCoordinate_hasNoDistance() async throws {
        let distanceFormatter = DistanceFormatterStub(distance: GeographicDistance(meters: 123.4))
        let repository = makeRepository(
            networkProvider: RecordingNetworkProviderStub(responses: regionResponses(distance: 999)),
            distanceFormatter: distanceFormatter
        )

        var photoBooths: [PhotoBooth] = []
        for try await chunk in await repository.readPhotoBooths(in: gangnamBounds, userCoordinate: nil) {
            photoBooths += chunk
        }

        #expect(photoBooths.count == 1)
        #expect(photoBooths.first?.nearbyDistance == nil)
        #expect(distanceFormatter.measuredPairs.value.isEmpty)
    }

    @Test("같은 영역을 같은 위치로 다시 조회하면 지역 캐시로 답하고, 위치가 다르거나 위치 없이 조회하면 서버에 다시 묻는다")
    func readPhotoBooths_cachesRegionPerUserCoordinate() async throws {
        let networkProvider = RecordingNetworkProviderStub(responses: regionResponses())
        let repository = makeRepository(networkProvider: networkProvider)
        let movedCoordinate = GeographicCoordinate(latitude: 37.4989, longitude: 127.0276)

        let readCoordinates: [GeographicCoordinate?] = [userCoordinate, userCoordinate, movedCoordinate, userCoordinate, nil, nil]
        for readCoordinate in readCoordinates {
            for try await _ in await repository.readPhotoBooths(in: gangnamBounds, userCoordinate: readCoordinate) {}
        }

        let requestedUserLocations = try await networkProvider.requestedBodies(forPath: "/v2/photo-booths/polygon")
            .map { try jsonObject($0)["userLocation"] as? [String: Double] }
        #expect(requestedUserLocations == [
            ["latitude": 37.4979, "longitude": 127.0276],
            ["latitude": 37.4989, "longitude": 127.0276],
            nil
        ])
    }
}

private extension DefaultPhotoBoothRepositoryTests {
    /// 지역 조회는 사용자 위치가 있으면 거리를 재므로, 거리 계산기도 함께 넣습니다. 따로 주지 않으면 앱과 같은 계산기를 씁니다.
    func makeRepository(
        networkProvider: NetworkProvider,
        distanceFormatter: any DistanceFormatting = PhotoBoothDistanceFormatter()
    ) -> DefaultPhotoBoothRepository {
        withDependencies {
            $0.networkProvider = networkProvider
            $0.distanceFormatter = distanceFormatter
        } operation: {
            DefaultPhotoBoothRepository()
        }
    }

    /// 요청 body JSON을 키로 값을 찾을 수 있는 사전으로 되돌립니다. body가 없으면 빈 사전입니다.
    func jsonObject(_ body: Data?) throws -> [String: Any] {
        guard let body else { return [:] }
        return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    var userCoordinate: GeographicCoordinate {
        GeographicCoordinate(latitude: 37.4979, longitude: 127.0276)
    }

    var gangnamBounds: GeographicBoundingBox {
        GeographicBoundingBox(minLatitude: 37.49, minLongitude: 127.02, maxLatitude: 37.51, maxLongitude: 127.04)
    }

    /// 강남과 겹치지 않아 지역 캐시를 따로 쓰는 영역입니다.
    var seochonBounds: GeographicBoundingBox {
        GeographicBoundingBox(minLatitude: 37.57, minLongitude: 126.96, maxLatitude: 37.59, maxLongitude: 126.98)
    }

    /// 브랜드 하나와 그 브랜드 부스 하나를 돌려주는 응답입니다. `distance`는 서버가 잰 거리(m)입니다.
    func regionResponses(distance: Int? = nil) -> [String: String] {
        [
            "/photo-booths/brand": """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": [{ "id": 1, "name": "포토이즘", "code": "PHOTOISM", "imageUrl": "" }]
            }
            """,
            "/v2/photo-booths/polygon": """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "items": [
                  {
                    "id": "source:PHOTOISM:1768232303",
                    "brandName": "포토이즘",
                    "branchName": "강남1호점",
                    "address": "서울 강남구 강남대로 396",
                    "longitude": 127.0281,
                    "latitude": 37.4985,
                    "distance": \(distance.map(String.init) ?? "null"),
                    "favorite": false
                  }
                ]
              }
            }
            """
        ]
    }
}

private actor ThrowingNetworkProviderStub: NetworkProvider {
    private let error: any Error

    init(error: any Error) {
        self.error = error
    }

    func requestVoid(endpoint: Endpoint) async throws {
        throw error
    }

    func request(endpoint: Endpoint) async throws -> BaseResponseDTO<EmptyData> {
        throw error
    }

    func request<T: Decodable>(endpoint: Endpoint) async throws -> BaseResponseDTO<T> {
        throw error
    }
}

/// 받은 두 좌표를 기록하고, 정해 둔 거리를 돌려주는 거리 계산기입니다.
private final class DistanceFormatterStub: DistanceFormatting, Sendable {
    struct MeasuredPair: Equatable {
        let source: GeographicCoordinate
        let destination: GeographicCoordinate
    }

    let measuredPairs = LockIsolated<[MeasuredPair]>([])
    private let distance: GeographicDistance

    init(distance: GeographicDistance) {
        self.distance = distance
    }

    func distance(from source: GeographicCoordinate, to destination: GeographicCoordinate) -> GeographicDistance {
        measuredPairs.withValue { $0.append(MeasuredPair(source: source, destination: destination)) }
        return distance
    }

    func distance(from meters: Double) -> GeographicDistance {
        GeographicDistance(meters: meters)
    }

    func string(from distance: GeographicDistance) -> String {
        ""
    }
}

/// 받은 요청의 경로·쿼리·body를 기록하고, 경로마다 준비한 응답 JSON을 돌려주는 스텁입니다.
private actor RecordingNetworkProviderStub: NetworkProvider {
    private let responses: [String: String]
    private(set) var requestedPaths: [String] = []
    private(set) var requestedQueries: [[String: String]?] = []
    private var requestedBodies: [Data?] = []

    init(responses: [String: String]) {
        self.responses = responses
    }

    /// 그 경로로 보낸 요청의 body(JSON)를 보낸 순서대로 돌려줍니다.
    func requestedBodies(forPath path: String) -> [Data?] {
        zip(requestedPaths, requestedBodies).filter { $0.0 == path }.map(\.1)
    }

    func requestVoid(endpoint: Endpoint) async throws {
        throw NetworkError.networkFail
    }

    func request(endpoint: Endpoint) async throws -> BaseResponseDTO<EmptyData> {
        throw NetworkError.networkFail
    }

    func request<T: Decodable>(endpoint: Endpoint) async throws -> BaseResponseDTO<T> {
        requestedPaths.append(endpoint.path)
        requestedQueries.append(endpoint.queryParameters)
        requestedBodies.append(try endpoint.body.map { try JSONEncoder().encode($0) })
        guard let response = responses[endpoint.path] else { throw NetworkError.networkFail }
        return try JSONDecoder().decode(BaseResponseDTO<T>.self, from: Data(response.utf8))
    }
}
