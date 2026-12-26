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
}

private struct ArchiveFailure: Error {}
