//
//  ArchivePhotoDetailFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 10/29/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

@MainActor
struct ArchivePhotoDetailFeatureTests {
    @Test("메모를 바꾸지 않고 편집을 마치면 저장을 요청하지 않고 메모 작성도 남기지 않는다")
    func doneMemoEditing_withSameMemo_doesNotSaveOrLog() async {
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let savedMemos = LockIsolated<[String]>([])
        let store = makeStore(memo: "첫 메모", events: events, savedMemos: savedMemos)
        store.send(.startMemoEditing)

        await store.send(.doneMemoEditing).finish()

        #expect(savedMemos.value.isEmpty)
        #expect(events.value.isEmpty)
        #expect(store.isMemoEditing == false)
    }

    @Test("메모를 바꿔 편집을 마치면 저장을 요청하고, 저장에 성공하면 메모 작성을 남긴다")
    func doneMemoEditing_withChangedMemo_savesAndLogs() async {
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let savedMemos = LockIsolated<[String]>([])
        let savedDates = LockIsolated<[Date]>([])
        let store = makeStore(
            memo: "첫 메모",
            events: events,
            savedMemos: savedMemos,
            savedDates: savedDates
        )
        store.send(.startMemoEditing)
        store.send(.binding(.set(\.editingMemoText, "바꾼 메모")))

        await store.send(.doneMemoEditing).finish()

        #expect(savedMemos.value == ["바꾼 메모"])
        #expect(savedDates.value == [Date(timeIntervalSince1970: 0)])
        #expect(events.value == [.photoMemoCreate])
        #expect(store.currentItem?.memo == "바꾼 메모")
    }

    @Test("메모 저장에 실패하면 저장 전 메모로 되돌려, 같은 메모로 다시 편집을 마치면 저장을 다시 요청한다")
    func doneMemoEditing_whenSaveFails_restoresMemoAndRetriesSameMemo() async {
        let events = LockIsolated<[ArchiveAnalyticsEvent]>([])
        let savedMemos = LockIsolated<[String]>([])
        let store = makeStore(memo: "첫 메모", events: events, savedMemos: savedMemos, failingSaveCount: 1)
        store.send(.startMemoEditing)
        store.send(.binding(.set(\.editingMemoText, "바꾼 메모")))
        await store.send(.doneMemoEditing).finish()
        #expect(store.currentItem?.memo == "첫 메모")
        #expect(events.value.isEmpty)

        store.send(.startMemoEditing)
        store.send(.binding(.set(\.editingMemoText, "바꾼 메모")))
        await store.send(.doneMemoEditing).finish()

        #expect(savedMemos.value == ["바꾼 메모", "바꾼 메모"])
        #expect(events.value == [.photoMemoCreate])
        #expect(store.currentItem?.memo == "바꾼 메모")
    }

    @Test("공유 버튼을 누르면 공유할 곳을 고르는 시트를 띄운다")
    func onTapShare_presentsShareSheet() {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy)

        store.send(.onTapShare)

        #expect(store.isShareSheetPresented)
    }

    @Test("공유 시트가 떠 있지 않을 때 들어온 선택은 공유하지 않는다")
    func onTapShareTarget_withoutSheet_doesNotShare() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy)

        await store.send(.onTapShareTarget(.instagramStory)).finish()

        #expect(store.isLoading == false)
        #expect(spy.fetchedURLs.value.isEmpty)
        #expect(spy.sharedImages.value.isEmpty)
    }

    @Test("스토리를 고르면 시트를 닫고 원본 사진을 인스타그램 스토리로 넘긴다")
    func onTapShareTarget_instagramStory_sharesOriginalImage() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy)
        store.send(.onTapShare)

        let task = store.send(.onTapShareTarget(.instagramStory))
        #expect(store.isShareSheetPresented == false)
        #expect(store.isLoading)
        await task.finish()

        #expect(store.isLoading == false)
        #expect(spy.fetchedURLs.value == [ShareSpy.photoURL])
        #expect(spy.sharedImages.value == [ShareSpy.imageData])
        #expect(spy.openedURLs.value.isEmpty)
        #expect(spy.toasts.value.isEmpty)
    }

    @Test("인스타그램이 없으면 원본을 받지 않고 안내 없이 인스타그램 App Store 페이지를 연다")
    func onTapShareTarget_instagramStory_withoutInstagram_opensAppStore() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, isInstagramInstalled: false)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.instagramStory)).finish()

        #expect(spy.openedURLs.value == [URL(string: "https://apps.apple.com/kr/app/id389801252")!])
        #expect(spy.fetchedURLs.value.isEmpty)
        #expect(spy.sharedImages.value.isEmpty)
        #expect(spy.toasts.value.isEmpty)
        #expect(store.isLoading == false)
    }

    @Test("원본 사진을 받지 못하면 인스타그램으로 넘기지 않고 공유 실패 토스트를 띄운다")
    func onTapShareTarget_instagramStory_whenFetchFails_showsFailureToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, failsFetch: true)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.instagramStory)).finish()

        #expect(spy.sharedImages.value.isEmpty)
        #expect(spy.toasts.value.map(\.message) == ["공유하지 못했어요. 다시 시도해 주세요"])
        #expect(spy.toasts.value.map(\.style) == [.error])
        #expect(store.isLoading == false)
    }

    @Test("인스타그램을 열지 못하면 공유 실패 토스트를 띄운다")
    func onTapShareTarget_instagramStory_whenOpenFails_showsFailureToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, failsShare: true)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.instagramStory)).finish()

        #expect(spy.toasts.value.map(\.message) == ["공유하지 못했어요. 다시 시도해 주세요"])
        #expect(spy.toasts.value.map(\.style) == [.error])
        #expect(store.isLoading == false)
    }

    @Test("인스타그램이 없는데 App Store도 열지 못하면 공유 실패 토스트를 띄운다")
    func onTapShareTarget_instagramStory_whenAppStoreFails_showsFailureToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, isInstagramInstalled: false, opensURL: false)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.instagramStory)).finish()

        #expect(spy.openedURLs.value.count == 1)
        #expect(spy.toasts.value.map(\.message) == ["공유하지 못했어요. 다시 시도해 주세요"])
        #expect(spy.toasts.value.map(\.style) == [.error])
    }

    @Test("사진 주소가 없으면 공유 실패 토스트를 띄운다")
    func onTapShareTarget_instagramStory_withoutImageURL_showsFailureToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, imageURL: nil)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.instagramStory)).finish()

        #expect(spy.fetchedURLs.value.isEmpty)
        #expect(spy.toasts.value.map(\.message) == ["공유하지 못했어요. 다시 시도해 주세요"])
        #expect(store.isLoading == false)
    }

    @Test("카카오톡을 고르면 시트를 닫고 사진의 공유 링크를 발급받아 카카오톡으로 보낸다")
    func onTapShareTarget_kakaoTalk_sharesIssuedLink() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy)
        store.send(.onTapShare)

        let task = store.send(.onTapShareTarget(.kakaoTalk))
        #expect(store.isShareSheetPresented == false)
        #expect(store.isLoading)
        await task.finish()

        #expect(store.isLoading == false)
        #expect(spy.issuedStorageKeys.value == [ShareSpy.storageKey])
        #expect(spy.kakaoTalkMessages.value == [.init(link: ShareSpy.shareLink, imageWidth: 1080, imageHeight: 1440)])
        #expect(spy.fetchedURLs.value.isEmpty)
        #expect(spy.toasts.value.isEmpty)
    }

    @Test("카카오톡이 없으면 공유 링크를 발급받지 않고 설치 안내 토스트를 띄운다")
    func onTapShareTarget_kakaoTalk_withoutKakaoTalk_showsInstallToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, isKakaoTalkInstalled: false)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.kakaoTalk)).finish()

        #expect(spy.issuedStorageKeys.value.isEmpty)
        #expect(spy.kakaoTalkMessages.value.isEmpty)
        #expect(spy.toasts.value.map(\.message) == ["카카오톡을 설치한 뒤 다시 시도해 주세요"])
        #expect(spy.toasts.value.map(\.style) == [.error])
        #expect(store.isLoading == false)
    }

    @Test("공유 링크를 발급받지 못하면 카카오톡을 열지 않고 공유 실패 토스트를 띄운다")
    func onTapShareTarget_kakaoTalk_whenIssueFails_showsFailureToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, issueError: ShareFailure())
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.kakaoTalk)).finish()

        #expect(spy.kakaoTalkMessages.value.isEmpty)
        #expect(spy.toasts.value.map(\.message) == ["공유하지 못했어요. 다시 시도해 주세요"])
        #expect(spy.toasts.value.map(\.style) == [.error])
        #expect(store.isLoading == false)
    }

    @Test("로그인이 만료돼 공유 링크를 발급받지 못하면 전역 로그인 안내에 맡기고 토스트를 띄우지 않는다")
    func onTapShareTarget_kakaoTalk_whenAuthenticationRequired_doesNotShowToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, issueError: ArchiveRequestError.authenticationRequired)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.kakaoTalk)).finish()

        #expect(spy.toasts.value.isEmpty)
        #expect(store.isLoading == false)
    }

    @Test("카카오톡을 열지 못하면 공유 실패 토스트를 띄운다")
    func onTapShareTarget_kakaoTalk_whenShareFails_showsFailureToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, failsShare: true)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.kakaoTalk)).finish()

        #expect(spy.toasts.value.map(\.message) == ["공유하지 못했어요. 다시 시도해 주세요"])
        #expect(spy.toasts.value.map(\.style) == [.error])
        #expect(store.isLoading == false)
    }

    @Test("서버가 저장 위치를 내려주지 않은 사진은 공유 링크를 발급받지 않고 공유 실패 토스트를 띄운다")
    func onTapShareTarget_kakaoTalk_withoutStorageKey_showsFailureToast() async {
        let spy = ShareSpy()
        let store = makeShareStore(spy: spy, storageKey: nil)
        store.send(.onTapShare)

        await store.send(.onTapShareTarget(.kakaoTalk)).finish()

        #expect(spy.issuedStorageKeys.value.isEmpty)
        #expect(spy.toasts.value.map(\.message) == ["공유하지 못했어요. 다시 시도해 주세요"])
        #expect(store.isLoading == false)
    }
}


// MARK: - Helpers

private extension ArchivePhotoDetailFeatureTests {
    /// 메모가 적힌 사진 한 장을 보고 있는 사진 상세 스토어입니다.
    ///
    /// `ArchivePhotoDetailFeature.State`가 `Equatable`이 아니어서 `TestStore` 대신 `Store`로 액션을 보냅니다.
    /// 보낸 분석 이벤트는 `events`에, 저장을 요청한 메모는 `savedMemos`에 차례로 모읍니다.
    /// 처음 `failingSaveCount`번의 저장 요청은 실패합니다.
    func makeStore(
        memo: String,
        events: LockIsolated<[ArchiveAnalyticsEvent]>,
        savedMemos: LockIsolated<[String]>,
        savedDates: LockIsolated<[Date]>? = nil,
        failingSaveCount: Int = 0
    ) -> StoreOf<ArchivePhotoDetailFeature> {
        let remainingFailures = LockIsolated(failingSaveCount)
        return Store(initialState: ArchivePhotoDetailFeature.State(
            photos: [PhotoEntity(id: 1, imageURL: nil, createdAt: Date(timeIntervalSince1970: 0), memo: memo)],
            currentItemID: 1,
            folderId: nil
        )) {
            ArchivePhotoDetailFeature()
        } withDependencies: {
            $0.analyticsClient.logEvent = { event in
                guard let event = event as? ArchiveAnalyticsEvent else { return }
                events.withValue { $0.append(event) }
            }
            $0.archiveClient.updatePhotoMemo = { _, createdAt, memo in
                savedMemos.withValue { $0.append(memo) }
                savedDates?.withValue { $0.append(createdAt) }
                let shouldFail = remainingFailures.withValue { count -> Bool in
                    guard count > 0 else { return false }
                    count -= 1
                    return true
                }
                if shouldFail { throw MemoSaveFailure() }
            }
        }
    }

    /// 공유할 사진 한 장을 보고 있는 사진 상세 스토어입니다.
    ///
    /// 앱 설치 확인, 원본 사진 받기, 공유 링크 발급, 앱으로 넘기기, 주소 열기는 실제 앱을 열거나 서버에 요청하지 않도록 대역으로 바꾸고 부른 기록을 `spy`에 모읍니다.
    /// 기능이 위임으로 올린 토스트도 기능 뒤에 붙인 리듀서가 `spy`에 모읍니다.
    func makeShareStore(
        spy: ShareSpy,
        imageURL: URL? = ShareSpy.photoURL,
        storageKey: String? = ShareSpy.storageKey,
        isInstagramInstalled: Bool = true,
        isKakaoTalkInstalled: Bool = true,
        issueError: (any Error)? = nil,
        failsFetch: Bool = false,
        failsShare: Bool = false,
        opensURL: Bool = true
    ) -> StoreOf<ArchivePhotoDetailFeature> {
        Store(initialState: ArchivePhotoDetailFeature.State(
            photos: [PhotoEntity(
                id: 1,
                imageURL: imageURL,
                createdAt: Date(timeIntervalSince1970: 0),
                width: 1080,
                height: 1440,
                storageKey: storageKey
            )],
            currentItemID: 1,
            folderId: nil
        )) {
            ArchivePhotoDetailFeature()
            Reduce { _, action in
                if case let .delegate(.showToast(item)) = action {
                    spy.toasts.withValue { $0.append(item) }
                }
                return .none
            }
        } withDependencies: {
            $0.archiveMediaClient.canShareInstagramStory = { isInstagramInstalled }
            $0.archiveMediaClient.fetchOriginalImageData = { url in
                spy.fetchedURLs.withValue { $0.append(url) }
                if failsFetch { throw ShareFailure() }
                return ShareSpy.imageData
            }
            $0.archiveMediaClient.shareInstagramStory = { imageData in
                spy.sharedImages.withValue { $0.append(imageData) }
                if failsShare { throw ShareFailure() }
            }
            $0.archiveClient.issueShareLink = { storageKey in
                spy.issuedStorageKeys.withValue { $0.append(storageKey) }
                if let issueError { throw issueError }
                return ShareSpy.shareLink
            }
            $0.archiveMediaClient.canShareKakaoTalk = { isKakaoTalkInstalled }
            $0.archiveMediaClient.shareKakaoTalk = { link, imageWidth, imageHeight in
                let message = ShareSpy.KakaoTalkMessage(link: link, imageWidth: imageWidth, imageHeight: imageHeight)
                spy.kakaoTalkMessages.withValue { $0.append(message) }
                if failsShare { throw ShareFailure() }
            }
            $0.openURL = OpenURLEffect { url in
                spy.openedURLs.withValue { $0.append(url) }
                return opensURL
            }
        }
    }
}

private struct MemoSaveFailure: Error {}

private struct ShareFailure: Error {}

/// 공유 흐름에서 부른 대역과 띄운 토스트를 차례로 모읍니다.
private struct ShareSpy {
    struct KakaoTalkMessage: Equatable {
        let link: PhotoShareLink
        let imageWidth: Int?
        let imageHeight: Int?
    }

    static let photoURL = URL(string: "https://example.com/photo.jpg")!
    static let imageData = Data([0x01, 0x02, 0x03])
    static let storageKey = "photo-booth/1.jpg"
    static let shareLink = PhotoShareLink(
        url: URL(string: "https://example.com/s/token")!,
        thumbnailURL: URL(string: "https://example.com/share/token")!
    )

    let fetchedURLs = LockIsolated<[URL]>([])
    let sharedImages = LockIsolated<[Data]>([])
    let issuedStorageKeys = LockIsolated<[String]>([])
    let kakaoTalkMessages = LockIsolated<[KakaoTalkMessage]>([])
    let openedURLs = LockIsolated<[URL]>([])
    let toasts = LockIsolated<[NekiToastItem]>([])
}
