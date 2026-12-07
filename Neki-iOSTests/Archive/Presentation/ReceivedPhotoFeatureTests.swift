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
    @Test("저장을 누르면 받은 원본 그대로 갤러리에 저장하고 알린다")
    func saveButtonTapped_savesOriginalData() async throws {
        let savedData = LockIsolated<[Data]>([])
        let store = try makeStore(savedData: savedData)

        let task = store.send(.saveButtonTapped)
        // 저장하는 동안 한 번 더 눌러도 한 번만 저장합니다.
        store.send(.saveButtonTapped)
        await task.finish()

        #expect(savedData.value == [Self.imageData])
        #expect(store.toast?.message == "사진을 저장했어요.")
        #expect(store.toast?.style == .success)
    }

    @Test("저장하지 못하면 알리고, 다시 눌러 저장할 수 있다")
    func saveButtonTapped_whenSaveFails_canRetry() async throws {
        let savedData = LockIsolated<[Data]>([])
        let store = try makeStore(savedData: savedData, failingSaveCount: 1)

        await store.send(.saveButtonTapped).finish()
        #expect(store.toast?.message == "저장하지 못했어요. 다시 시도해주세요.")
        #expect(store.toast?.style == .error)

        await store.send(.saveButtonTapped).finish()
        #expect(savedData.value == [Self.imageData])
        #expect(store.toast?.style == .success)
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

    /// 갤러리에 저장한 사진을 `savedData`에 모읍니다. 처음 `failingSaveCount`번은 저장에 실패합니다.
    func makeStore(
        savedData: LockIsolated<[Data]>,
        failingSaveCount: Int = 0
    ) throws -> StoreOf<ReceivedPhotoFeature> {
        let remainingFailures = LockIsolated(failingSaveCount)
        let state = try makeState()
        return Store(initialState: state) {
            ReceivedPhotoFeature()
        } withDependencies: {
            $0.imageDownloadClient.saveImage = { data in
                let shouldFail = remainingFailures.withValue { count -> Bool in
                    guard count > 0 else { return false }
                    count -= 1
                    return true
                }
                if shouldFail { throw SaveFailure() }
                savedData.withValue { $0.append(data) }
            }
        }
    }
}

private struct SaveFailure: Error {}
