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
    @Test("등록 방식을 받지 않으면 지금처럼 직접 업로드로 등록하고 사진 업로드를 남긴다")
    func tapUploadWithoutAlbum_defaultMethod_registersAsDirectUpload() async {
        let registrations = LockIsolated<[Registration]>([])
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let store = makeStore(
            SelectUploadAlbumFeature.State(pendingUploadImages: [Self.image(), Self.image()]),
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
            SelectUploadAlbumFeature.State(pendingUploadImages: [Self.image()], uploadMethod: .qr),
            registrations: registrations,
            events: events
        )

        store.send(.tapSelectAlbumAndUpload)
        store.send(.albumSelection(.tapAlbum(7)))
        await store.send(.albumSelection(.tapConfirm)).finish()

        #expect(registrations.value == [Registration(folderID: 7, mediaIDs: [100], methods: [.qr])])
        #expect(events.value == [.photoUpload(method: .qr, count: 1)])
    }
}


// MARK: - Helpers

private extension SelectUploadAlbumFeatureTests {
    /// 사진 등록 요청은 `registrations`에, 보낸 분석 이벤트는 `events`에 차례로 모읍니다.
    ///
    /// `SelectUploadAlbumFeature.State`가 `Equatable`이 아니어서 `TestStore` 대신 `Store`로 액션을 보냅니다.
    /// 사진을 올리면 100부터 차례로 사진 번호를 돌려줍니다.
    func makeStore(
        _ initialState: SelectUploadAlbumFeature.State,
        registrations: LockIsolated<[Registration]>,
        events: LockIsolated<[ArchiveAnalyticsEvent]>
    ) -> StoreOf<SelectUploadAlbumFeature> {
        Store(initialState: initialState) {
            SelectUploadAlbumFeature()
        } withDependencies: {
            $0.imageUploadClient.upload = { images, _ in images.indices.map { 100 + $0 } }
            $0.archiveClient.registerPhotos = { folderID, uploads, _ in
                registrations.withValue {
                    $0.append(Registration(folderID: folderID, mediaIDs: uploads.map(\.mediaID), methods: uploads.map(\.uploadMethod)))
                }
            }
            $0.analyticsClient.logEvent = { event in
                guard let event = event as? ArchiveAnalyticsEvent else { return }
                events.withValue { $0.append(event) }
            }
        }
    }

    static func image() -> ImageUploadEntity {
        ImageUploadEntity(data: Data([0xFF, 0xD8, 0xFF, 0xD9]), format: .jpeg)
    }
}

/// 사진 등록 요청 하나입니다.
private struct Registration: Equatable {
    let folderID: Int?
    let mediaIDs: [Int]
    let methods: [PhotoUploadMethod]
}
