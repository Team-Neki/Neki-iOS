//
//  ArchiveFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 10/29/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

@MainActor
struct ArchiveFeatureTests {
    @Test("아카이브 첫 화면이 보일 때마다 화면 진입을 남긴다")
    func onAppear_logsArchivingViewEveryTime() async {
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let store = Store(initialState: ArchiveFeature.State()) {
            ArchiveFeature()
        } withDependencies: {
            $0.analyticsClient.logEvent = { event in
                guard let event = event as? ArchiveAnalyticsEvent else { return }
                events.withValue { $0.append(event) }
            }
            // 화면이 보이면 앨범과 사진을 불러오므로, 조회는 실패로 바로 끝냅니다.
            $0.archiveClient.getFavoriteAlbumInfo = { throw ArchiveFailure() }
            $0.archiveClient.getAlbumList = { throw ArchiveFailure() }
            $0.archiveClient.refreshPhotos = { _, _, _ in throw ArchiveFailure() }
        }

        await store.send(.onAppear).finish()
        await store.send(.onAppear).finish()

        #expect(events.value == [.archivingView, .archivingView])
    }

    @Test("갤러리·공유에서 고른 사진은 직접 업로드 방식으로 앨범 묻기 팝업에 넘긴다")
    func processUploadImages_asksForAlbumAsDirectUpload() {
        let image = ImageUploadEntity(data: Data([0x01]), format: .jpeg)
        let store = Store(initialState: ArchiveFeature.State()) { ArchiveFeature() }

        store.send(.processUploadImages(entities: [image], appGroupID: nil))

        guard case let .images(images, uploadMethod) = store.selectUploadAlbum?.source else {
            Issue.record("고른 사진이 앨범 묻기 팝업에 넘어가지 않았습니다.")
            return
        }
        #expect(images.map(\.id) == [image.id])
        #expect(uploadMethod == .direct)
    }

    @Test("사진 추가 버튼을 누를 때마다 메뉴를 열고 닫고, 어두운 배경을 누르면 닫는다")
    func addPhotoMenu_togglesAndDismisses() {
        let store = Store(initialState: ArchiveFeature.State()) { ArchiveFeature() }
        #expect(store.isAddPhotoMenuPresented == false)

        store.send(.onTapAddPhoto)
        #expect(store.isAddPhotoMenuPresented)

        store.send(.onTapAddPhoto)
        #expect(store.isAddPhotoMenuPresented == false)

        store.send(.onTapAddPhoto)
        store.send(.dismissAddPhotoMenu)
        #expect(store.isAddPhotoMenuPresented == false)
    }

    @Test("툴팁이 떠 있을 때 사진 추가 버튼을 누르면, 툴팁을 닫고 메뉴를 바로 연다")
    func onTapAddPhoto_whileTooltipIsShown_dismissesTooltipAndOpensMenu() {
        let store = Store(initialState: ArchiveFeature.State()) { ArchiveFeature() }
        // 저장된 값이라 다른 테스트가 먼저 닫았을 수 있어, 툴팁이 떠 있는 상태를 직접 만듭니다.
        store.$showTooltip.withLock { $0 = true }

        store.send(.onTapAddPhoto)

        #expect(store.showTooltip == false)
        #expect(store.isAddPhotoMenuPresented)
    }

    @Test("사진 추가 메뉴에서 고르면 메뉴를 닫고, 고른 방법을 위 화면에 요청한다")
    func addPhotoMenuSelection_dismissesMenuAndRequests() async {
        let requests = LockIsolated<[String]>([])
        let store = Store(initialState: ArchiveCoordinator.State()) {
            ArchiveCoordinator()
            Reduce { _, action in
                switch action {
                case .delegate(.requestQRScan): requests.withValue { $0.append("qr") }
                case .delegate(.requestGallery): requests.withValue { $0.append("gallery") }
                default: break
                }
                return .none
            }
        }

        store.send(.root(.onTapAddPhoto))
        await store.send(.root(.onTapAddPhotoFromQR)).finish()
        #expect(store.root.isAddPhotoMenuPresented == false)

        store.send(.root(.onTapAddPhoto))
        await store.send(.root(.onTapAddPhotoFromGallery)).finish()
        #expect(store.root.isAddPhotoMenuPresented == false)

        #expect(requests.value == ["qr", "gallery"])
    }

    @Test("앨범 목록에서 새로 만들어 홈 목록에 아직 없는 앨범에 올려도, 올린 뒤 그 앨범을 연다")
    func uploadToAlbumMissingFromHome_opensAlbum() async throws {
        let store = Store(initialState: ArchiveCoordinator.State()) {
            ArchiveCoordinator()
        } withDependencies: {
            $0.imageUploadClient.upload = { _, _ in [100] }
            $0.archiveClient.registerPhotos = { _, _, _ in }
            $0.analyticsClient.logEvent = { _ in }
            // 올리고 나면 홈의 앨범과 사진을 다시 불러오므로, 조회는 실패로 바로 끝냅니다.
            $0.archiveClient.getFavoriteAlbumInfo = { throw ArchiveFailure() }
            $0.archiveClient.getAlbumList = { throw ArchiveFailure() }
            $0.archiveClient.refreshPhotos = { _, _, _ in throw ArchiveFailure() }
        }
        let image = ImageUploadEntity(data: Data([0x01]), format: .jpeg)
        let newAlbum = AlbumItem(id: 9, title: "새 앨범", count: 0, coverImageURL: nil, isFavorite: false)

        store.send(.root(.processUploadImages(entities: [image], appGroupID: nil)))
        store.send(.root(.selectUploadAlbum(.presented(.tapSelectAlbumAndUpload))))
        store.send(.root(.selectUploadAlbum(.presented(.albumSelection(.fetchAlbumsResponse(.success([newAlbum])))))))
        store.send(.root(.selectUploadAlbum(.presented(.albumSelection(.tapAlbum(9))))))
        store.send(.root(.selectUploadAlbum(.presented(.albumSelection(.tapConfirm)))))
        // 열린 앨범 화면은 닫힐 때까지 끝나지 않는 효과를 남기므로, 효과가 끝나기를 기다리지 않고 화면이 열릴 때까지만 기다립니다.
        let deadline = Date().addingTimeInterval(10)
        while store.path.isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }

        let openedAlbum = try #require(store.path.last?.albumDetail?.album)
        #expect(openedAlbum.id == 9)
        #expect(openedAlbum.count == 1)
    }

    @Test("사진을 받는 중에 다시 불러오면, 앞 요청의 답은 버리고 새로 받은 목록을 보여 준다")
    func fetchPhotos_whileFetching_replacesEarlierRequest() async {
        let requestCount = LockIsolated(0)
        let (firstResponse, sendFirstResponse) = AsyncStream<Void>.makeStream()
        let store = makeStore {
            $0.archiveClient.refreshPhotos = { _, _, _ in
                guard requestCount.withValue({ $0 += 1; return $0 }) == 1 else { return Self.snapshot(ids: [2, 1]) }
                for await _ in firstResponse { break }
                return Self.snapshot(ids: [1])
            }
        }

        let first = store.send(.fetchPhotos)
        await waitUntil("사진을 요청하지 않았습니다.") { requestCount.value == 1 }
        await store.send(.fetchPhotos).finish()
        #expect(store.photos.map(\.id) == [2, 1])

        sendFirstResponse.finish()
        await first.finish()

        #expect(store.photos.map(\.id) == [2, 1])
        #expect(store.isFetchingPhotos == false)
    }

    @Test("앞 요청의 실패가 이미 와 있을 때 다시 불러와도, 새 목록을 다 받을 때까지 로딩을 끄지 않는다")
    func fetchPhotos_whenEarlierFailureIsQueued_keepsLoading() async {
        let requestCount = LockIsolated(0)
        let (firstFailure, sendFirstFailure) = AsyncStream<Void>.makeStream()
        let (secondResponse, sendSecondResponse) = AsyncStream<Void>.makeStream()
        let store = makeStore {
            $0.archiveClient.refreshPhotos = { _, _, _ in
                if requestCount.withValue({ $0 += 1; return $0 }) == 1 {
                    for await _ in firstFailure { break }
                    throw CancellationError()
                }
                for await _ in secondResponse { break }
                return Self.snapshot(ids: [2, 1])
            }
        }

        // 사진을 저장하면 받던 요청이 취소되고, 그 실패가 전해지기 전에 목록을 다시 불러옵니다.
        // 메인 스레드를 잠깐 붙잡아, 실패가 와 있지만 아직 처리하지 못한 때를 만듭니다.
        let first = store.send(.fetchPhotos)
        await waitUntil("사진을 요청하지 않았습니다.") { requestCount.value == 1 }
        sendFirstFailure.finish()
        usleep(100_000)
        let second = store.send(.fetchPhotos)
        await first.finish()
        #expect(store.isFetchingPhotos)

        sendSecondResponse.finish()
        await second.finish()

        #expect(store.photos.map(\.id) == [2, 1])
        #expect(store.isFetchingPhotos == false)
    }

    @Test("사진을 받는 중에 홈이 가려졌다가 다시 보이면, 목록을 새로 받아 로딩을 끝낸다")
    func onAppear_afterBeingCoveredWhileFetching_reloadsPhotos() async {
        let requestCount = LockIsolated(0)
        let store = makeStore {
            $0.archiveClient.refreshPhotos = { _, _, _ in
                if requestCount.withValue({ $0 += 1; return $0 }) == 1 { try await Task.never() }
                return Self.snapshot(ids: [1])
            }
        }

        // 홈은 `.task`에서 이 액션이 끝나기를 기다립니다. 다른 탭으로 가거나 앨범이 홈을 덮으면 SwiftUI가 그 `.task`를 취소합니다.
        let firstVisit = store.send(.onAppear)
        await waitUntil("사진을 요청하지 않았습니다.") { requestCount.value == 1 }
        firstVisit.cancel()
        await firstVisit.finish()

        await store.send(.onAppear).finish()

        #expect(store.photos.map(\.id) == [1])
        #expect(store.isFetchingPhotos == false)
    }

    @Test("다음 사진을 이어 받는 중에 하트를 누르거나 홈이 다시 보여도, 이어 받은 사진까지 보여 준다")
    func fetchPhotos_whileLoadingMore_keepsNextPhotos() async {
        let isLoadingMore = LockIsolated(false)
        let (nextPhotos, sendNextPhotos) = AsyncStream<Void>.makeStream()
        let store = makeStore(photos: Self.snapshot(ids: [1]).photos) {
            $0.archiveClient.refreshPhotos = { _, _, _ in Self.snapshot(ids: [1], hasNext: true) }
            $0.archiveClient.fetchNextPhotos = { _, _, _ in
                isLoadingMore.setValue(true)
                for await _ in nextPhotos { break }
                return Self.snapshot(ids: [1, 2])
            }
        }

        let loadMore = store.send(.loadMorePhotos)
        await waitUntil("다음 사진을 요청하지 않았습니다.") { isLoadingMore.value }
        await store.send(.toggleFavoriteResponse(photoID: 1, result: .success(()))).finish()
        await store.send(.onAppear).finish()
        sendNextPhotos.finish()
        await loadMore.finish()

        #expect(store.photos.map(\.id) == [1, 2])
        #expect(store.isFetchingPhotos == false)
    }
}


// MARK: - Helpers

private extension ArchiveFeatureTests {
    /// 홈에 `photos`를 띄워 둔 스토어입니다. 앨범 조회는 실패로 바로 끝내고, 사진 조회는 `dependencies`에서 정합니다.
    func makeStore(
        photos: [PhotoEntity] = [],
        dependencies: @escaping (inout DependencyValues) -> Void
    ) -> StoreOf<ArchiveFeature> {
        var state = ArchiveFeature.State()
        state.photos = IdentifiedArray(uniqueElements: photos)
        return Store(initialState: state) {
            ArchiveFeature()
        } withDependencies: {
            $0.analyticsClient.logEvent = { _ in }
            $0.archiveClient.getFavoriteAlbumInfo = { throw ArchiveFailure() }
            $0.archiveClient.getAlbumList = { throw ArchiveFailure() }
            dependencies(&$0)
        }
    }

    /// `condition`이 참이 될 때까지 효과가 돌 틈을 주며 기다립니다. 10초가 넘으면 `failureMessage`로 실패를 남깁니다.
    func waitUntil(
        _ failureMessage: Comment,
        sourceLocation: SourceLocation = #_sourceLocation,
        _ condition: () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(10)
        while condition() == false {
            guard Date() < deadline else {
                Issue.record(failureMessage, sourceLocation: sourceLocation)
                return
            }
            await Task.yield()
        }
    }

    nonisolated static func snapshot(ids: [Int], hasNext: Bool = false) -> ArchivePhotoSnapshot {
        ArchivePhotoSnapshot(
            photos: ids.map { PhotoEntity(id: $0, imageURL: nil, createdAt: Date(timeIntervalSince1970: 0)) },
            totalCount: ids.count,
            hasNext: hasNext
        )
    }
}

private struct ArchiveFailure: Error {}
