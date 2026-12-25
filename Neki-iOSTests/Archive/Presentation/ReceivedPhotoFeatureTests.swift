//
//  ReceivedPhotoFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/4/26.
//

import ComposableArchitecture
import Foundation
import Testing
import UIKit
@testable import Neki_iOS

@MainActor
struct ReceivedPhotoFeatureTests {
    @Test("저장하기를 누르면 사진을 업로드할 때처럼 앨범을 고를지 먼저 묻고, 바깥을 눌러 닫으면 저장하지 않는다")
    func saveButtonTapped_asksForAlbumFirst() async throws {
        let saves = LockIsolated<[Save]>([])
        let store = try makeStore(saves: saves)

        let prompt = store.send(.saveButtonTapped)
        #expect(store.selectUploadAlbum?.viewMode == .prompt)

        await store.send(.selectUploadAlbum(.presented(.tapDimmedBackground))).finish()
        await prompt.finish()

        #expect(store.selectUploadAlbum == nil)
        #expect(saves.value.isEmpty)
        #expect(store.toast == nil)
        #expect(store.isSaved == false)
    }

    @Test("앨범 없이 저장하면 팝업을 닫고 알리며, 다시 저장하지 못하게 한다")
    func save_withoutAlbum_staysAndSavesOnce() async throws {
        let saves = LockIsolated<[Save]>([])
        let savedAlbums = LockIsolated<[AlbumItem?]>([])
        let store = try makeStore(saves: saves, savedAlbums: savedAlbums)

        await save(in: nil, store: store)

        #expect(saves.value == [Save(token: "token-1", folderID: nil)])
        #expect(savedAlbums.value == [nil])
        #expect(store.selectUploadAlbum == nil)
        #expect(store.toast?.message == "사진을 저장했어요.")
        #expect(store.toast?.style == .success)
        #expect(store.isSaved)
    }

    @Test("앨범에 저장하면 그 앨범을 넘긴다. 메인 탭이 앨범을 열며 화면을 닫으므로, 여기서는 팝업을 닫거나 알리지 않는다")
    func save_inAlbum_passesAlbum() async throws {
        let saves = LockIsolated<[Save]>([])
        let savedAlbums = LockIsolated<[AlbumItem?]>([])
        let store = try makeStore(saves: saves, savedAlbums: savedAlbums)

        await save(in: 7, store: store)

        #expect(saves.value == [Save(token: "token-1", folderID: 7)])
        #expect(savedAlbums.value.map(\.?.id) == [7])
        #expect(store.selectUploadAlbum != nil)
        #expect(store.toast == nil)
    }

    @Test("저장하지 못하면 팝업을 닫고 알리며, 다시 저장할 수 있다")
    func save_whenSaveFails_canRetry() async throws {
        let saves = LockIsolated<[Save]>([])
        let store = try makeStore(saves: saves, failures: [NetworkError.networkFail])

        await save(in: 7, store: store)
        #expect(store.selectUploadAlbum == nil)
        #expect(store.toast?.message == "저장하지 못했어요. 다시 시도해주세요.")
        #expect(store.toast?.style == .error)
        #expect(store.isSaved == false)

        await save(in: nil, store: store)
        #expect(saves.value == [Save(token: "token-1", folderID: nil)])
        #expect(store.toast?.style == .success)
        #expect(store.isSaved)
    }

    @Test("로그인이 만료돼 저장하지 못하면, 로그인 화면으로 넘어가므로 저장 실패로 알리지 않는다")
    func save_whenLoginExpired_doesNotShowFailure() async throws {
        let store = try makeStore(failures: [ArchiveRequestError.authenticationRequired])

        await save(in: nil, store: store)

        #expect(store.selectUploadAlbum == nil)
        #expect(store.toast == nil)
        #expect(store.isSaved == false)
    }

    @Test("볼 수 있는 마지막 날짜는 한국 날짜로 보여 주고, 만료 시각을 모르면 보여 주지 않는다")
    func expirationDateText_usesKoreanDate() throws {
        let expiresAt = try ServerDateCodec().decode("2026-10-22T15:00:00Z")

        #expect(try makeState(expiresAt: expiresAt).expirationDateText == "26.10.23")
        #expect(try makeState(expiresAt: nil).expirationDateText == nil)
    }

    @Test("이미지로 읽을 수 없는 데이터면 화면 상태를 만들지 않는다")
    func state_withUnreadableData_isNil() {
        let photo = ReceivedPhoto(imageData: Data([0x00]), expiresAt: nil)

        #expect(ReceivedPhotoFeature.State(token: "token-1", photo: photo) == nil)
    }
}

private extension ReceivedPhotoFeatureTests {
    static let imageData = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 3)).pngData { _ in }

    func makeState(expiresAt: Date? = nil) throws -> ReceivedPhotoFeature.State {
        try #require(ReceivedPhotoFeature.State(
            token: "token-1",
            photo: ReceivedPhoto(imageData: Self.imageData, expiresAt: expiresAt)
        ))
    }

    /// 저장한 사진과 앨범을 `saves`에, 저장했다고 알리며 넘긴 앨범을 `savedAlbums`에 모읍니다.
    /// `failures`를 넘기면 그 수만큼은 차례로 그 오류로 실패합니다.
    func makeStore(
        saves: LockIsolated<[Save]> = .init([]),
        savedAlbums: LockIsolated<[AlbumItem?]> = .init([]),
        failures: [any Error] = []
    ) throws -> StoreOf<ReceivedPhotoFeature> {
        let remainingFailures = LockIsolated(failures)
        let state = try makeState()
        return Store(initialState: state) {
            ReceivedPhotoFeature()
            Reduce { _, action in
                if case let .delegate(.didSavePhoto(album)) = action { savedAlbums.withValue { $0.append(album) } }
                return .none
            }
        } withDependencies: {
            $0.archiveClient.saveReceivedPhoto = { token, folderID in
                if let failure = remainingFailures.withValue({ $0.isEmpty ? nil : $0.removeFirst() }) { throw failure }
                saves.withValue { $0.append(Save(token: token, folderID: folderID)) }
            }
        }
    }

    /// 저장하기를 누르고 `folderID` 앨범을 골라 저장합니다. 앨범을 넘기지 않으면 앨범 없이 저장합니다.
    func save(in folderID: Int?, store: StoreOf<ReceivedPhotoFeature>) async {
        store.send(.saveButtonTapped)
        guard let folderID else {
            await store.send(.selectUploadAlbum(.presented(.tapUploadWithoutAlbum))).finish()
            return
        }
        let album = AlbumItem(id: folderID, title: "여행", count: 0, coverImageURL: nil, isFavorite: false)
        store.send(.selectUploadAlbum(.presented(.tapSelectAlbumAndUpload)))
        store.send(.selectUploadAlbum(.presented(.albumSelection(.fetchAlbumsResponse(.success([album]))))))
        store.send(.selectUploadAlbum(.presented(.albumSelection(.tapAlbum(folderID)))))
        await store.send(.selectUploadAlbum(.presented(.albumSelection(.tapConfirm)))).finish()
    }
}

/// 저장한 사진 하나입니다.
private struct Save: Equatable {
    let token: String
    let folderID: Int?
}
