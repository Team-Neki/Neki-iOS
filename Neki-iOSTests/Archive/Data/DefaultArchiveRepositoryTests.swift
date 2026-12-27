//
//  DefaultArchiveRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 7/3/26.
//

import Dependencies
import Foundation
import Testing
@testable import Neki_iOS

struct DefaultArchiveRepositoryTests {
    @Test("페이지 응답을 순서대로 병합하고 중복 ID를 제거한다")
    func fetchNextPhotos_mergesUniquePhotosInServerOrder() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [
            photoListResponse(ids: [1, 2], hasNext: true, totalCount: 3),
            photoListResponse(ids: [2, 3], hasNext: false, totalCount: 3)
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        let firstSnapshot = try await repository.refreshPhotos(
            scope: .all,
            size: 2,
            sortOrder: .descending
        )
        let finalSnapshot = try await repository.fetchNextPhotos(
            scope: .all,
            size: 2,
            sortOrder: .descending
        )
        let requestCount = await networkProvider.requestCount

        #expect(firstSnapshot.photos.map(\.id) == [1, 2])
        #expect(finalSnapshot.photos.map(\.id) == [1, 2, 3])
        #expect(finalSnapshot.hasNext == false)
        #expect(requestCount == 2)
    }

    @Test("같은 scope의 동일 페이지 동시 요청을 한 번만 수행한다")
    func refreshPhotos_coalescesDuplicateRequest() async throws {
        let networkProvider = ArchiveNetworkProviderStub(
            responses: [photoListResponse(ids: [1], hasNext: false, totalCount: 1)],
            delay: .milliseconds(50)
        )
        let repository = makeRepository(networkProvider: networkProvider)

        async let first = repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)
        async let second = repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)
        let snapshots = try await [first, second]
        let requestCount = await networkProvider.requestCount

        #expect(snapshots.allSatisfy { $0.photos.map(\.id) == [1] })
        #expect(requestCount == 1)
    }

    @Test("즐겨찾기 변경은 캐시된 단일 엔티티에 즉시 반영한다")
    func toggleFavorite_updatesNormalizedEntity() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [
            photoListResponse(ids: [1], hasNext: false, totalCount: 1),
            emptyResponse()
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        _ = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)
        try await repository.toggleFavorite(photoID: 1, request: true)
        let snapshot = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)
        let requestCount = await networkProvider.requestCount

        #expect(snapshot.photos.first?.isFavorite == true)
        #expect(requestCount == 2)
    }

    @Test("메모 수정은 캐시 없이 전달받은 사진 시각을 KST 무오프셋 capturedAt으로 보낸다")
    func updatePhotoMemo_withoutCachedPhoto_encodesCapturedAtAsKSTLocalSeconds() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [emptyResponse()])
        let repository = makeRepository(networkProvider: networkProvider)
        let createdAt = try ServerDateCodec().decode("2026-07-03T00:00:00Z")

        try await repository.updatePhotoMemo(photoID: 1, createdAt: createdAt, memo: "새 메모")

        let body = try #require(await networkProvider.requestBodies.last ?? nil)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
        #expect(json["capturedAt"] == "2026-07-03T09:00:00")
        #expect(json["memo"] == "새 메모")
    }

    @Test("공유 링크 발급은 사진의 저장 위치를 보내고, 링크와 같은 서버를 가리키는 썸네일 주소를 함께 돌려준다")
    func issueShareLink_returnsLinkWithThumbnailOnSameServer() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [
            shareLinkResponse(url: "https://neki-share.example.com/s/token-1?env=dev")
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        let link = try await repository.issueShareLink(storageKey: "photo-booth/1.jpg")

        let body = try #require(await networkProvider.requestBodies.last ?? nil)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
        #expect(json == ["storageKey": "photo-booth/1.jpg"])
        #expect(link.url.absoluteString == "https://neki-share.example.com/s/token-1?env=dev")
        #expect(link.thumbnailURL.absoluteString == "https://neki-share.example.com/share/token-1?env=dev")
    }

    @Test("공유 링크는 POST media/shares로 발급받는다")
    func issueShareLink_usesShareEndpoint() {
        let endpoint = ArchiveEndpoint.issueShareLink(request: .init(storageKey: "photo-booth/1.jpg"))

        #expect(endpoint.path == "media/shares")
        #expect(endpoint.method == .post)
        #expect(endpoint.networkLogPolicy == .metadataOnly)
    }

    @Test("공유받은 사진을 저장하면 사진 목록을 서버에서 다시 받는다")
    func saveReceivedPhoto_refetchesPhotos() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [
            photoListResponse(ids: [1], hasNext: false, totalCount: 1),
            emptyResponse(),
            photoListResponse(ids: [2, 1], hasNext: false, totalCount: 2)
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        _ = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)
        try await repository.saveReceivedPhoto(token: "token-1", folderID: nil)
        let body = try #require(await networkProvider.requestBodies.last ?? nil)
        let snapshot = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)

        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
        #expect(json == ["token": "token-1"])
        #expect(snapshot.photos.map(\.id) == [2, 1])
    }

    @Test("공유받은 사진을 앨범에 저장하면 앨범 번호를 함께 보내고, 그 앨범의 사진과 앨범 목록도 서버에서 다시 받는다")
    func saveReceivedPhoto_withAlbum_refetchesAlbum() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [
            photoListResponse(ids: [1], hasNext: false, totalCount: 1),
            albumListResponse(folderID: 7, photoCount: 1),
            emptyResponse(),
            photoListResponse(ids: [2, 1], hasNext: false, totalCount: 2),
            albumListResponse(folderID: 7, photoCount: 2)
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        _ = try await repository.refreshPhotos(scope: .album(7), size: 20, sortOrder: .descending)
        _ = try await repository.getAlbumList()
        try await repository.saveReceivedPhoto(token: "token-1", folderID: 7)
        let body = try #require(await networkProvider.requestBodies.last ?? nil)
        let snapshot = try await repository.refreshPhotos(scope: .album(7), size: 20, sortOrder: .descending)
        let albums = try await repository.getAlbumList()

        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["token"] as? String == "token-1")
        #expect(json["folderId"] as? Int == 7)
        #expect(snapshot.photos.map(\.id) == [2, 1])
        #expect(albums.map(\.photoCount) == [2])
    }

    @Test("공유받은 사진은 로그인 정보와 함께 POST photos/shared로 저장하고, 토큰이 든 본문은 로그에 남기지 않는다")
    func saveReceivedPhoto_usesSaveEndpoint() {
        let endpoint = SaveReceivedPhotoEndpoint(request: .init(token: "token-1", folderId: nil))

        #expect(endpoint.path == "photos/shared")
        #expect(endpoint.method == .post)
        #expect(endpoint.authorizationType == .bearer)
        #expect(endpoint.networkLogPolicy == .metadataOnly)
    }

    @Test("저장하려는 사진의 링크가 없거나 만료됐으면 더 볼 수 없는 링크로 알린다", arguments: [404, 410])
    func saveReceivedPhoto_whenLinkIsGone_throwsLinkUnavailable(statusCode: Int) async {
        let repository = makeRepository(networkProvider: signedInNetworkProvider(statusCode: statusCode))

        await #expect(throws: ReceivedPhotoError.linkUnavailable) {
            try await repository.saveReceivedPhoto(token: "token-1", folderID: nil)
        }
    }

    @Test("그 밖의 저장 실패는 링크 문제로 보지 않는다", arguments: [400, 403, 500])
    func saveReceivedPhoto_whenServerFails_throwsNetworkError(statusCode: Int) async {
        let repository = makeRepository(networkProvider: signedInNetworkProvider(statusCode: statusCode))

        await #expect(throws: NetworkError.self) {
            try await repository.saveReceivedPhoto(token: "token-1", folderID: nil)
        }
    }

    @Test("정렬 조건이 바뀌면 해당 scope만 첫 페이지부터 다시 조회한다")
    func refreshPhotos_whenSortChanges_resetsScope() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [
            photoListResponse(ids: [2, 1], hasNext: false, totalCount: 2),
            photoListResponse(ids: [1, 2], hasNext: false, totalCount: 2)
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        _ = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)
        let snapshot = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .ascending)
        let requestCount = await networkProvider.requestCount

        #expect(snapshot.photos.map(\.id) == [1, 2])
        #expect(requestCount == 2)
    }

    @Test("한 scope를 초기화해도 다른 scope가 참조하는 사진은 유지한다")
    func refreshPhotos_whenSharedPhotoExists_preservesOtherScope() async throws {
        let networkProvider = ArchiveNetworkProviderStub(responses: [
            photoListResponse(ids: [1], hasNext: false, totalCount: 1),
            photoListResponse(ids: [1], hasNext: false, totalCount: 1),
            photoListResponse(ids: [2], hasNext: false, totalCount: 1)
        ])
        let repository = makeRepository(networkProvider: networkProvider)

        _ = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .descending)
        _ = try await repository.refreshPhotos(scope: .favorites, size: 20, sortOrder: .descending)
        _ = try await repository.refreshPhotos(scope: .all, size: 20, sortOrder: .ascending)
        let favoriteSnapshot = try await repository.refreshPhotos(
            scope: .favorites,
            size: 20,
            sortOrder: .descending
        )
        let requestCount = await networkProvider.requestCount

        #expect(favoriteSnapshot.photos.map(\.id) == [1])
        #expect(favoriteSnapshot.photos.allSatisfy { $0.isFavorite })
        #expect(requestCount == 3)
    }
}

private extension DefaultArchiveRepositoryTests {
    func makeRepository(networkProvider: NetworkProvider) -> DefaultArchiveRepository {
        withDependencies {
            $0.networkProvider = networkProvider
        } operation: {
            DefaultArchiveRepository()
        }
    }

    /// 로그인한 상태에서 모든 요청에 `statusCode`로 답하는 서버와 통신합니다.
    func signedInNetworkProvider(statusCode: Int) -> DefaultNetworkProvider {
        DefaultNetworkProvider(
            session: ScriptedURLSession { _ in statusCode },
            credentialBroker: SignedInCredentialBrokerStub(),
            reportCredentialFailure: { _, _ in }
        )
    }

    func photoListResponse(
        ids: [Int],
        hasNext: Bool,
        totalCount: Int
    ) -> Data {
        let items = ids.map {
            """
            {
              "photoId": \($0),
              "imageUrl": "https://example.com/\($0).jpg",
              "folderId": null,
              "favorite": false,
              "contentType": "image/jpeg",
              "createdAt": "2026-07-03T00:00:00Z",
              "memo": null,
              "width": 1080,
              "height": 1440
            }
            """
        }.joined(separator: ",")

        return Data(
            """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "items": [\(items)],
                "hasNext": \(hasNext),
                "totalCount": \(totalCount)
              }
            }
            """.utf8
        )
    }

    func albumListResponse(folderID: Int, photoCount: Int) -> Data {
        Data(
            """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "items": [
                  {
                    "folderId": \(folderID),
                    "name": "여행",
                    "latestImageUrl": null,
                    "totalCount": \(photoCount)
                  }
                ]
              }
            }
            """.utf8
        )
    }

    func shareLinkResponse(url: String) -> Data {
        Data(
            """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {
                "token": "token-1",
                "url": "\(url)",
                "expiresAt": "2026-12-11T12:00:00"
              }
            }
            """.utf8
        )
    }

    func emptyResponse() -> Data {
        Data(
            """
            {
              "resultCode": "D-0",
              "message": "OK",
              "data": {}
            }
            """.utf8
        )
    }
}

private actor ArchiveNetworkProviderStub: NetworkProvider {
    private var responses: [Data]
    private let delay: Duration?
    private(set) var requestCount = 0
    private(set) var requestBodies: [Data?] = []

    init(responses: [Data], delay: Duration? = nil) {
        self.responses = responses
        self.delay = delay
    }

    func requestVoid(endpoint: Endpoint) async throws {}

    func request(endpoint: Endpoint) async throws -> BaseResponseDTO<EmptyData> {
        requestBodies.append(try endpoint.asURLRequest().httpBody)
        return try await decodeNextResponse()
    }

    func request<T: Decodable>(endpoint: Endpoint) async throws -> BaseResponseDTO<T> {
        requestBodies.append(try endpoint.asURLRequest().httpBody)
        return try await decodeNextResponse()
    }

    private func decodeNextResponse<T: Decodable>() async throws -> BaseResponseDTO<T> {
        if let delay { try await Task.sleep(for: delay) }
        guard responses.isEmpty == false else { throw NetworkError.responseError }
        requestCount += 1
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = ServerDateCodec.dateDecodingStrategy
        return try decoder.decode(BaseResponseDTO<T>.self, from: responses.removeFirst())
    }
}

/// 로그인 정보가 늘 유효한 것처럼 요청을 그대로 보내게 합니다.
private struct SignedInCredentialBrokerStub: NetworkCredentialBroker {
    let credentialGeneration = UUID()

    func isCurrent(generation: UUID) async -> Bool { true }

    func isUsable(generation: UUID, revision: UUID) async -> Bool { true }

    func store(_ tokens: AuthTokens, matchingGeneration generation: UUID) async throws {}

    func removeCredentials(matchingGeneration generation: UUID) async throws -> Bool { true }

    func performAuthenticatedRequest(
        using provider: any NetworkProvider,
        generation: UUID,
        operation: @Sendable (AuthTokens, UUID) async throws -> Data
    ) async throws -> Data {
        try await operation(AuthTokens(accessToken: "access", refreshToken: "refresh", issuedAt: Date()), UUID())
    }
}
