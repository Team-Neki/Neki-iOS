//
//  SelectUploadAlbumFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 11/28/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

@MainActor
struct SelectUploadAlbumFeatureTests {
    @Test("갤러리·공유에서 고른 사진은 직접 업로드로 등록하고 사진 업로드를 남긴다")
    func tapUploadWithoutAlbum_directMethod_registersAsDirectUpload() async {
        let registrations = LockIsolated<[Registration]>([])
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let store = makeStore(
            SelectUploadAlbumFeature.State(source: .images([Self.image(), Self.image()], uploadMethod: .direct)),
            registrations: registrations,
            events: events
        )

        await store.send(.tapUploadWithoutAlbum).finish()

        #expect(registrations.value == [Registration(folderID: nil, mediaIDs: [100, 101], methods: [.direct, .direct])])
        #expect(events.value == [.photoUpload(method: .direct, count: 2)])
    }

    @Test("QR로 가져온 사진은 앨범을 골라 올려도 QR 방식으로 등록하고 사진 업로드를 QR로 남긴다")
    func selectAlbumAndUpload_qrMethod_registersAsQR() async {
        let registrations = LockIsolated<[Registration]>([])
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let store = makeStore(
            SelectUploadAlbumFeature.State(source: .images([Self.image()], uploadMethod: .qr)),
            registrations: registrations,
            events: events
        )

        store.send(.tapSelectAlbumAndUpload)
        store.send(.albumSelection(.tapAlbum(7)))
        await store.send(.albumSelection(.tapConfirm)).finish()

        #expect(registrations.value == [Registration(folderID: 7, mediaIDs: [100], methods: [.qr])])
        #expect(events.value == [.photoUpload(method: .qr, count: 1)])
    }

    @Test("공유받은 사진은 올리거나 등록하지 않고 고른 앨범에 저장하며, 사진 업로드를 남기지 않는다")
    func selectAlbumAndUpload_receivedPhoto_savesWithoutUploading() async {
        let registrations = LockIsolated<[Registration]>([])
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let saves = LockIsolated<[ReceivedPhotoSave]>([])
        let store = makeStore(
            SelectUploadAlbumFeature.State(source: .receivedPhoto(token: "token-1")),
            registrations: registrations,
            events: events,
            saves: saves
        )

        store.send(.tapSelectAlbumAndUpload)
        #expect(store.albumSelection?.uploadCount == 1)
        store.send(.albumSelection(.tapAlbum(7)))
        await store.send(.albumSelection(.tapConfirm)).finish()

        #expect(saves.value == [ReceivedPhotoSave(token: "token-1", folderID: 7)])
        #expect(registrations.value.isEmpty)
        #expect(events.value.isEmpty)
    }

    @Test("앨범에 넣고 나면 그 앨범을 넘긴다. 앨범 화면이 비었다고 안내하지 않도록 장수에 방금 넣은 사진을 더한다")
    func selectAlbumAndUpload_passesAlbumWithAddedCount() async {
        let uploadedAlbums = LockIsolated<[AlbumItem?]>([])
        let store = makeStore(
            SelectUploadAlbumFeature.State(source: .images([Self.image(), Self.image()], uploadMethod: .direct)),
            uploadedAlbums: uploadedAlbums
        )

        store.send(.tapSelectAlbumAndUpload)
        store.send(.albumSelection(.fetchAlbumsResponse(.success([Self.album(id: 7, count: 3)]))))
        store.send(.albumSelection(.tapAlbum(7)))
        await store.send(.albumSelection(.tapConfirm)).finish()

        #expect(uploadedAlbums.value == [Self.album(id: 7, count: 5)])
    }

    @Test("앨범 목록에서 새로 만든 앨범에 넣어도 그 앨범을 넘긴다")
    func selectAlbumAndUpload_withNewAlbum_passesNewAlbum() async {
        let uploadedAlbums = LockIsolated<[AlbumItem?]>([])
        let store = makeStore(
            SelectUploadAlbumFeature.State(source: .receivedPhoto(token: "token-1")),
            uploadedAlbums: uploadedAlbums
        )

        store.send(.tapSelectAlbumAndUpload)
        store.send(.albumSelection(.fetchAlbumsResponse(.success([]))))
        // 앨범을 만들면 목록을 다시 불러와 새 앨범이 나타납니다.
        await store.send(.albumSelection(.addFolderResponse(.success(9)))).finish()
        store.send(.albumSelection(.tapAlbum(9)))
        await store.send(.albumSelection(.tapConfirm)).finish()

        #expect(uploadedAlbums.value == [Self.album(id: 9, count: 1)])
    }
}


// MARK: - Helpers

private extension SelectUploadAlbumFeatureTests {
    /// 사진 등록 요청은 `registrations`에, 공유받은 사진 저장 요청은 `saves`에, 보낸 분석 이벤트는 `events`에,
    /// 사진을 넣었다고 알리며 넘긴 앨범은 `uploadedAlbums`에 차례로 모읍니다.
    ///
    /// `SelectUploadAlbumFeature.State`가 `Equatable`이 아니어서 `TestStore` 대신 `Store`로 액션을 보냅니다.
    /// 사진을 올리면 100부터 차례로 사진 번호를 돌려주고, 앨범 목록을 불러오면 빈 앨범 9번을 돌려줍니다.
    func makeStore(
        _ initialState: SelectUploadAlbumFeature.State,
        registrations: LockIsolated<[Registration]> = .init([]),
        events: LockIsolated<[ArchiveAnalyticsEvent]> = .init([]),
        saves: LockIsolated<[ReceivedPhotoSave]> = .init([]),
        uploadedAlbums: LockIsolated<[AlbumItem?]> = .init([])
    ) -> StoreOf<SelectUploadAlbumFeature> {
        Store(initialState: initialState) {
            SelectUploadAlbumFeature()
            Reduce { _, action in
                if case let .delegate(.uploadDidSuccess(album)) = action { uploadedAlbums.withValue { $0.append(album) } }
                return .none
            }
        } withDependencies: {
            $0.imageUploadClient.upload = { images, _ in images.indices.map { 100 + $0 } }
            $0.archiveClient.registerPhotos = { folderID, uploads, _ in
                registrations.withValue {
                    $0.append(Registration(folderID: folderID, mediaIDs: uploads.map(\.mediaID), methods: uploads.map(\.uploadMethod)))
                }
            }
            $0.archiveClient.saveReceivedPhoto = { token, folderID in
                saves.withValue { $0.append(ReceivedPhotoSave(token: token, folderID: folderID)) }
            }
            $0.archiveClient.getAlbumList = {
                [AlbumEntity(id: 9, name: Self.album(id: 9, count: 0).title, photoCount: 0, coverImageURLString: "")]
            }
            $0.archiveClient.getFavoriteAlbumInfo = { throw CancellationError() }
            $0.analyticsClient.logEvent = { event in
                guard let event = event as? ArchiveAnalyticsEvent else { return }
                events.withValue { $0.append(event) }
            }
        }
    }

    static func image() -> ImageUploadEntity {
        ImageUploadEntity(data: Data([0xFF, 0xD8, 0xFF, 0xD9]), format: .jpeg)
    }

    static func album(id: Int, count: Int) -> AlbumItem {
        AlbumItem(id: id, title: "여행", count: count, coverImageURL: nil, isFavorite: false)
    }
}

/// 사진 등록 요청 하나입니다.
private struct Registration: Equatable {
    let folderID: Int?
    let mediaIDs: [Int]
    let methods: [PhotoUploadMethod]
}

/// 공유받은 사진 저장 요청 하나입니다.
private struct ReceivedPhotoSave: Equatable {
    let token: String
    let folderID: Int?
}
