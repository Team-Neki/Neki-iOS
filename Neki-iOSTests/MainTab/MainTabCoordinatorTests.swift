//
//  MainTabCoordinatorTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 10/15/26.
//

import AVFoundation
import ComposableArchitecture
import Foundation
import Testing
import UIKit
import UserNotifications
@testable import Neki_iOS

@MainActor
struct MainTabCoordinatorTests {
    @Test("지도 탭으로 바뀌면 지도에 알려 반영 중이던 검색을 끝낸다")
    func tabChanged_toMap_resetsMap() {
        let store = makeStore()

        store.send(.tabChanged(.map))

        #expect(store.map.root.appliedSearchQuery == nil)
    }

    @Test("다른 탭으로 바뀌면 지도 상태를 건드리지 않는다")
    func tabChanged_toOtherTab_keepsMap() {
        let store = makeStore()

        store.send(.tabChanged(.archive))

        #expect(store.map.root.appliedSearchQuery?.rawValue == "강남")
    }

    @Test("탭이 바뀌어도 메인 탭은 화면 진입 이벤트를 보내지 않는다. 각 탭의 첫 화면이 보일 때 그 화면이 보낸다")
    func tabChanged_doesNotLogScreenView() async {
        let events = LockIsolated<[String]>([])
        let store = makeStore(events: events)

        await store.send(.tabChanged(.pose)).finish()
        await store.send(.tabChanged(.map)).finish()
        await store.send(.tabChanged(.archive)).finish()

        #expect(events.value.isEmpty)
    }

    @Test(
        "QR·알림 목록이 닫혀 탭 첫 화면이 그대로 보이면 그 화면이 화면 진입 이벤트를 남긴다",
        arguments: zip([NekiTab.archive, .pose, .map], ["archiving_view", "pose_view", "map_view"])
    )
    func fullScreenCoverDismissed_logsVisibleFirstScreen(tab: NekiTab, eventName: String) async {
        let covers: [MainTabCoordinator.Destination.State] = [
            .qrScan(QRCodeScanFeature.State(user: .dummy)),
            .notificationList(PushNotificationListFeature.State()),
        ]
        for cover in covers {
            let events = LockIsolated<[String]>([])
            let store = makeStore(events: events) {
                $0.selectedTab = tab
                $0.destination = cover
            }

            await store.send(.destination(.dismiss)).finish()

            #expect(events.value == [eventName])
        }
    }

    @Test("알림 목록이 닫히면서 다른 탭으로 옮기면 메인 탭은 알리지 않는다. 새로 그려지는 첫 화면의 onAppear가 남긴다")
    func fullScreenCoverDismissed_withTabChange_doesNotNotifyFirstScreen() async {
        let events = LockIsolated<[String]>([])
        let store = makeStore(events: events) {
            $0.selectedTab = .pose
            $0.destination = .notificationList(PushNotificationListFeature.State())
        }

        await store.send(.route(.archive)).finish()

        #expect(store.selectedTab == .archive)
        #expect(store.destination == nil)
        #expect(events.value.isEmpty)
    }

    @Test("하위 화면 위에서 열린 알림 목록이 닫히며 첫 화면으로 돌아가면 메인 탭은 알리지 않는다. 다시 그려지는 첫 화면의 onAppear가 남긴다")
    func fullScreenCoverDismissed_withPopToFirstScreen_doesNotNotifyFirstScreen() async {
        let events = LockIsolated<[String]>([])
        let store = makeStore(events: events) {
            $0.selectedTab = .pose
            $0.pose.path.append(.randomPose(RandomPoseCarouselFeature.State(peopleCount: .solo)))
            $0.destination = .notificationList(PushNotificationListFeature.State())
        }

        await store.send(.route(.pose)).finish()

        #expect(store.pose.path.isEmpty)
        #expect(events.value.isEmpty)
    }

    @Test("하위 화면이 보이는 채로 알림 목록이 닫히면 첫 화면의 진입 이벤트를 남기지 않는다")
    func fullScreenCoverDismissed_overSubScreen_doesNotLogFirstScreen() async {
        let events = LockIsolated<[String]>([])
        let store = makeStore(events: events) {
            $0.selectedTab = .pose
            $0.pose.path.append(.randomPose(RandomPoseCarouselFeature.State(peopleCount: .solo)))
            $0.destination = .notificationList(PushNotificationListFeature.State())
        }

        await store.send(.destination(.dismiss)).finish()

        #expect(store.pose.path.count == 1)
        #expect(events.value.isEmpty)
    }

    @Test(
        "QR로 사진을 받으면 QR 화면이 다 닫힌 뒤 보관함 탭에서 앨범을 고를지 묻는다. 팝업을 닫으면 사진을 올리지도 등록하지도 않는다",
        arguments: zip([NekiTab.archive, .pose], [["archiving_view"], []])
    )
    func qrScanImageReceived_asksForAlbumOnArchiveBeforeUploading(startTab: NekiTab, expectedEvents: [String]) async {
        let events = LockIsolated<[String]>([])
        let uploadCount = LockIsolated(0)
        let registerCount = LockIsolated(0)
        let image = ImageUploadEntity(data: Data([0x01]), format: .jpeg)
        let store = makeStore(events: events) {
            $0.selectedTab = startTab
            $0.destination = .qrScan(QRCodeScanFeature.State(user: Self.user))
        } dependencies: {
            $0.qrScannerClient.parse = { _, _ in ParsedQRResult(brand: .life4cut, originalImage: Data([0xFF, 0xD8, 0xFF, 0xD9])) }
            $0.qrScannerClient.processImage = { _ in image }
            $0.imageUploadClient.upload = { _, _ in
                uploadCount.withValue { $0 += 1 }
                return [1]
            }
            $0.archiveClient.registerPhotos = { _, _, _ in registerCount.withValue { $0 += 1 } }
        }

        let scan = store.send(.destination(.presented(.qrScan(.codeScanned("https://life4cut.example/qr")))))
        await waitUntil("QR 화면이 닫히지 않았습니다.") { store.destination == nil }

        // QR 화면이 내려가는 동안에는 팝업을 띄우지 않습니다.
        #expect(store.selectedTab == .archive)
        #expect(store.archive.root.selectUploadAlbum == nil)

        let coverDismissed = store.send(.qrScanCoverDismissed)
        await waitUntil("앨범 묻기 팝업이 뜨지 않았습니다.") { store.archive.root.selectUploadAlbum != nil }

        if case let .images(images, uploadMethod) = store.archive.root.selectUploadAlbum?.source {
            #expect(images.map(\.id) == [image.id])
            #expect(uploadMethod == .qr)
        } else {
            Issue.record("QR로 받은 사진이 앨범 묻기 팝업에 넘어가지 않았습니다.")
        }
        #expect(store.archive.root.selectUploadAlbum?.viewMode == .prompt)

        // 팝업은 닫힐 때까지 끝나지 않는 표시 효과를 남기므로, 바깥을 눌러 닫은 뒤 효과가 모두 끝나기를 기다립니다.
        let close = store.send(.archive(.root(.selectUploadAlbum(.presented(.tapDimmedBackground)))))
        await close.finish()
        await coverDismissed.finish()
        await scan.finish()

        // 넘긴 사진은 비우므로, 다음에 QR 화면을 닫기 버튼으로 닫을 때는 팝업을 다시 띄우지 않습니다.
        await store.send(.qrScanCoverDismissed).finish()

        #expect(store.archive.root.selectUploadAlbum == nil)
        #expect(uploadCount.value == 0)
        #expect(registerCount.value == 0)
        // 같은 탭이면 QR이 닫힐 때 보관함 첫 화면이 화면 진입을 남깁니다. 탭이 바뀌면 새로 그려지는 첫 화면의 onAppear가 남기므로 메인 탭은 알리지 않습니다.
        // 팝업을 닫을 때는 다시 남기지 않습니다.
        #expect(events.value == expectedEvents)
    }

    @Test("보관함의 사진 추가 메뉴에서 갤러리를 고르면 메뉴를 닫고 사진 고르는 창을 띄운다")
    func addPhotoFromGallery_presentsPhotoPicker() async {
        let store = makeStore { $0.archive.root.isAddPhotoMenuPresented = true }

        await store.send(.archive(.root(.onTapAddPhotoFromGallery))).finish()

        #expect(store.archive.root.isAddPhotoMenuPresented == false)
        #expect(store.isPhotoPickerPresented)
        #expect(store.destination == nil)
    }

    @Test("보관함의 사진 추가 메뉴에서 QR 인식을 고르면 메뉴를 닫고 QR 화면을 띄운다")
    func addPhotoFromQR_presentsQRScanner() async {
        let store = makeStore {
            $0.archive.root.isAddPhotoMenuPresented = true
        } dependencies: {
            $0.qrScannerClient.checkAuthorizationStatus = { .authorized }
        }

        let tap = store.send(.archive(.root(.onTapAddPhotoFromQR)))
        await waitUntil("QR 화면이 뜨지 않았습니다.") { store.destination?.qrScan != nil }

        #expect(store.archive.root.isAddPhotoMenuPresented == false)
        #expect(store.isPhotoPickerPresented == false)
        // 띄운 화면은 닫힐 때까지 끝나지 않는 표시 효과를 남기므로, 닫은 뒤 효과가 모두 끝나기를 기다립니다.
        await store.send(.destination(.dismiss)).finish()
        await tap.finish()
    }

    @Test("보관함에서 사진 추가 메뉴가 떠 있는 동안에만 탭바까지 어둡게 덮는다")
    func addPhotoMenu_coversTabBarOnlyWhilePresented() {
        let store = makeStore()
        #expect(store.isAddPhotoMenuCoveringTabBar == false)

        store.send(.archive(.root(.onTapAddPhoto)))
        #expect(store.isAddPhotoMenuCoveringTabBar)

        store.send(.archive(.root(.dismissAddPhotoMenu)))
        #expect(store.isAddPhotoMenuCoveringTabBar == false)
    }

    @Test("사진 추가 메뉴를 띄운 채 링크나 알림으로 다른 화면에 옮겨 가면 메뉴를 닫는다")
    func route_dismissesAddPhotoMenu() async {
        let store = makeStore { $0.archive.root.isAddPhotoMenuPresented = true }

        await store.send(.route(.map)).finish()

        #expect(store.selectedTab == .map)
        #expect(store.archive.root.isAddPhotoMenuPresented == false)
    }

    @Test("QR 화면에서 갤러리에서 추가를 누르면 QR 화면을 닫고 사진 고르는 창을 띄운다")
    func qrScanAddFromGallery_presentsPhotoPicker() async {
        let store = makeStore { $0.destination = .qrScan(QRCodeScanFeature.State(user: Self.user)) }

        await store.send(.destination(.presented(.qrScan(.addPhotoFromGalleryButtonTapped)))).finish()

        #expect(store.destination == nil)
        #expect(store.isPhotoPickerPresented)
    }

    @Test("콜라보 탭에서 알림 종을 누르면 알림이 켜져 있을 때 알림 목록을 띄운다")
    func collaborationNotificationButton_presentsNotificationList() async {
        let store = makeStore {
            $0.selectedTab = .collaboration
        } dependencies: {
            $0.pushNotificationClient.checkAuthorizationStatus = { .authorized }
            $0.pushNotificationClient.synchronizeDeviceToken = { .authorized }
        }

        let tap = store.send(.collaboration(.root(.notificationButtonTapped)))
        await waitUntil("알림 목록이 뜨지 않았습니다.") { store.destination?.notificationList != nil }

        #expect(store.isTabbarHidden == false)
        // 띄운 화면은 닫힐 때까지 끝나지 않는 표시 효과를 남기므로, 닫은 뒤 효과가 모두 끝나기를 기다립니다.
        await store.send(.destination(.dismiss)).finish()
        await tap.finish()
    }

    @Test("첫 화면이 다른 화면에 가려진 채 메인 탭이 나타나면 알림 안내를 판단하지 않는다")
    func onAppear_firstScreenCovered_skipsNotificationGuide() async {
        let checks = LockIsolated(0)
        let store = makeStore {
            $0.$userSessionStatus.withLock { $0 = .signedIn(Self.user) }
            $0.destination = .qrScan(QRCodeScanFeature.State(user: Self.user))
        } dependencies: {
            $0.pushNotificationClient.checkAuthorizationStatus = {
                checks.withValue { $0 += 1 }
                return .notDetermined
            }
        }

        let onAppear = store.send(.onAppear)
        // 띄워 둔 화면은 닫힐 때까지 끝나지 않는 표시 효과를 남기므로, 닫은 뒤 효과가 모두 끝나기를 기다립니다.
        await store.send(.destination(.dismiss)).finish()
        await onAppear.finish()

        #expect(checks.value == 0)
        #expect(store.notificationGuide.hasStarted)
    }

    @Test("메인 탭이 나타나면 알림 안내가 알림 권한을 확인해 상태에 맞는 모달을 띄운다")
    func onAppear_presentsNotificationGuideModal() async {
        // 앱 저장소는 테스트 함수마다 하나라서, 다시 돌 때(반복 실행, 일부 테스트만 골라 동시 실행) 이전 실행이 남긴 안내 기록을 비우고 시작합니다.
        @Shared(.appStorage(NotificationGuideRecord.storageKey(userID: Self.user.id))) var guideRecord = NotificationGuideRecord()
        $guideRecord.withLock { $0 = NotificationGuideRecord() }
        let store = makeStore {
            $0.$userSessionStatus.withLock { $0 = .signedIn(Self.user) }
        } dependencies: {
            $0.pushNotificationClient.checkAuthorizationStatus = { .notDetermined }
            $0.appVersionClient.currentVersion = { AppVersion(value: "1.4.1") }
            $0.date.now = Date(timeIntervalSince1970: 1_794_272_400)
        }

        await store.send(.onAppear).finish()

        #expect(store.notificationGuide.modal == .consentAndEnable)
    }

    @Test("공유로 사진을 가져오면 알림 안내에 알려 업데이트 후 첫 진입 모달을 띄우지 않는다")
    func routeShareExtension_suppressesNotificationGuide() async {
        let checks = LockIsolated(0)
        let store = makeStore {
            $0.$userSessionStatus.withLock { $0 = .signedIn(Self.user) }
        } dependencies: {
            $0.pushNotificationClient.checkAuthorizationStatus = {
                checks.withValue { $0 += 1 }
                return .notDetermined
            }
            // 앨범 선택 화면을 띄우면 닫힐 때까지 끝나지 않는 표시 효과가 남으므로, 가져올 사진이 없는 것으로 둡니다.
            $0.sharedImageClient.fetchSharedImages = { _ in [] }
        }

        await store.send(.route(.shareExtension(appGroupID: "group.test"))).finish()
        await store.send(.onAppear).finish()

        #expect(store.notificationGuide.isSuppressedByShare)
        #expect(store.notificationGuide.modal == nil)
        #expect(checks.value == 0)
    }

    @Test("지도에서 지점 상세를 열면 알림 안내가 알림 권한을 확인해 상태에 맞는 모달을 띄운다")
    func mapPhotoBoothDetailOpened_presentsNotificationGuideModal() async {
        // 앱 저장소는 테스트 함수마다 하나라서, 다시 돌 때 이전 실행이 남긴 안내 기록을 비우고 시작합니다.
        @Shared(.appStorage(NotificationGuideRecord.storageKey(userID: Self.user.id))) var guideRecord = NotificationGuideRecord()
        $guideRecord.withLock { $0 = NotificationGuideRecord() }
        let store = makeStore {
            $0.$userSessionStatus.withLock { $0 = .signedIn(Self.user) }
        } dependencies: {
            $0.pushNotificationClient.checkAuthorizationStatus = { .notDetermined }
            $0.date.now = Date(timeIntervalSince1970: 1_794_272_400)
        }

        await store.send(.map(.root(.didTapBooth(Self.photoBooth)))).finish()

        #expect(store.map.root.selectedBooth == Self.photoBooth)
        #expect(store.notificationGuide.modal == .consentAndEnable)
    }

    @Test("알림 안내가 보낸 토스트를 메인 탭 토스트로 띄운다")
    func notificationGuideToast_showsMainTabToast() async {
        let store = makeStore()
        let toast = NekiToastItem("11.10 이벤트·혜택 알림에 동의했어요.", style: .success)

        await store.send(.notificationGuide(.delegate(.showToast(toast)))).finish()

        #expect(store.toast == toast)
    }

    @Test("앱이 다시 활성화되면 알림 안내에 전해 설정에서 돌아온 것을 마무리한다")
    func sceneDidBecomeActive_forwardsToNotificationGuide() async {
        let store = makeStore { $0.notificationGuide.isAwaitingSettingsReturn = true }

        await store.send(.sceneDidBecomeActive).finish()

        #expect(store.notificationGuide.isAwaitingSettingsReturn == false)
    }
}

extension MainTabCoordinatorTests {
    @Test("공유 링크로 들어오면 앱 홈으로 돌아가 사진을 불러온 뒤 띄우고, 알림 안내 모달과 앞 링크의 안내는 닫는다")
    func route_receivedPhoto_presentsPhotoOverHome() async {
        let store = makeStore {
            $0.selectedTab = .pose
            $0.archive.path.append(.allPhotos(.init()))
            $0.notificationGuide.modal = .enableNotifications
            $0.isReceivedPhotoUnavailableAlertPresented = true
        } dependencies: {
            $0.receivedPhotoClient.fetchPhoto = { _ in Self.receivedPhoto }
        }

        store.send(.route(.receivedPhoto(token: "token-1")))
        #expect(store.selectedTab == .archive)
        #expect(store.archive.path.isEmpty)
        #expect(store.loadingReceivedPhotoToken == "token-1")
        await waitUntil("공유받은 사진이 뜨지 않았습니다.") { store.destination != nil }

        #expect(store.receivedPhotoToken == "token-1")
        #expect(store.loadingReceivedPhotoToken == nil)
        #expect(store.notificationGuide.modal == nil)
        #expect(store.isReceivedPhotoUnavailableAlertPresented == false)
    }

    @Test("더 볼 수 없는 공유 링크면 사진 화면 없이 앱 홈에서 안내한다")
    func route_receivedPhoto_whenLinkUnavailable_showsAlert() async {
        let store = makeStore(dependencies: {
            $0.receivedPhotoClient.fetchPhoto = { _ in throw ReceivedPhotoError.linkUnavailable }
        })

        await store.send(.route(.receivedPhoto(token: "token-1"))).finish()

        #expect(store.isReceivedPhotoUnavailableAlertPresented)
        #expect(store.destination == nil)
        #expect(store.loadingReceivedPhotoToken == nil)
        #expect(store.toast == nil)
    }

    @Test(
        "사진을 고르거나 앨범을 묻는 창이 열린 채 더 볼 수 없는 공유 링크로 들어오면, 그 창이 닫힌 뒤에 안내한다",
        arguments: WindowOverAlert.allCases
    )
    func route_receivedPhoto_whenLinkUnavailable_waitsForOpenWindow(window: WindowOverAlert) async {
        let store = makeStore(dependencies: {
            $0.receivedPhotoClient.fetchPhoto = { _ in throw ReceivedPhotoError.linkUnavailable }
        })

        store.send(window.openAction)
        store.send(.route(.receivedPhoto(token: "token-1")))
        await waitUntil("링크가 만료됐다는 답을 받지 못했습니다.") { store.needsReceivedPhotoUnavailableAlert }
        #expect(store.isReceivedPhotoUnavailableAlertPresented == false)

        store.send(window.closeAction)
        await waitUntil("창이 닫혔는데 안내가 뜨지 않았습니다.") { store.isReceivedPhotoUnavailableAlertPresented }

        // 확인을 누르면 다시 안내하지 않습니다.
        store.isReceivedPhotoUnavailableAlertPresented = false
        #expect(store.needsReceivedPhotoUnavailableAlert == false)
    }

    @Test("공유받은 사진을 불러오지 못하면 링크 안내 대신 다시 시도하라고 알린다")
    func route_receivedPhoto_whenFetchFails_showsToast() async {
        let store = makeStore(dependencies: {
            $0.receivedPhotoClient.fetchPhoto = { _ in throw NetworkError.networkFail }
        })

        await store.send(.route(.receivedPhoto(token: "token-1"))).finish()

        #expect(store.toast?.message == "사진을 불러오지 못했어요. 다시 시도해 주세요")
        #expect(store.toast?.style == .error)
        #expect(store.isReceivedPhotoUnavailableAlertPresented == false)
        #expect(store.loadingReceivedPhotoToken == nil)
    }

    @Test("사진을 불러오는 사이 다른 링크로 들어오면 앞 사진은 띄우지 않는다")
    func receivedPhotoResponse_forPreviousLink_isIgnored() {
        let store = makeStore { $0.loadingReceivedPhotoToken = "token-2" }

        store.send(.receivedPhotoResponse(token: "token-1", .success(Self.receivedPhoto)))

        #expect(store.destination == nil)
        #expect(store.loadingReceivedPhotoToken == "token-2")
    }

    @Test(
        "같은 공유 링크를 연달아 열면, 앞 요청이 실패해도 알리지 않고 다시 연 링크의 사진을 띄운다",
        arguments: [false, true]
    )
    func route_receivedPhoto_reopeningSameLink_ignoresEarlierFailure(isFailureQueued: Bool) async {
        let requestCount = LockIsolated(0)
        let (firstFailure, sendFirstFailure) = AsyncStream<Void>.makeStream()
        let (secondPhoto, sendSecondPhoto) = AsyncStream<Void>.makeStream()
        let store = makeStore(dependencies: {
            $0.receivedPhotoClient.fetchPhoto = { _ in
                if requestCount.withValue({ $0 += 1; return $0 }) == 1 {
                    for await _ in firstFailure { break }
                    throw NetworkError.networkFail
                }
                for await _ in secondPhoto { break }
                return Self.receivedPhoto
            }
        })

        let first = store.send(.route(.receivedPhoto(token: "token-1")))
        await waitUntil("사진을 요청하지 않았습니다.") { requestCount.value == 1 }
        if isFailureQueued {
            // 메인 스레드를 잠깐 붙잡아, 실패가 와 있지만 아직 처리하지 못한 때를 만듭니다. 카카오톡에 다녀오느라 앱이 멈춰 있던 때와 같습니다.
            sendFirstFailure.finish()
            usleep(100_000)
        }
        store.send(.route(.receivedPhoto(token: "token-1")))
        sendFirstFailure.finish()
        await first.finish()
        sendSecondPhoto.finish()
        await waitUntil("다시 연 링크의 사진이 뜨지 않았습니다.") { store.destination != nil }

        #expect(store.receivedPhotoToken == "token-1")
        #expect(store.loadingReceivedPhotoToken == nil)
        #expect(store.toast == nil)
    }

    @Test("공유받은 사진을 앨범 없이 저장하면 사진 화면은 그대로 두고, 그 아래 보관함에 저장한 사진과 앨범을 불러온다")
    func receivedPhotoSaved_withoutAlbum_refreshesArchive() async throws {
        let store = try makeReceivedPhotoStore()

        store.send(.destination(.presented(.receivedPhoto(.saveButtonTapped))))
        store.send(.destination(.presented(.receivedPhoto(.selectUploadAlbum(.presented(.tapUploadWithoutAlbum))))))
        await waitUntil("저장한 사진을 보관함에 불러오지 않았습니다.") { store.archive.root.photos.isEmpty == false }
        await waitUntil("앨범을 다시 불러오지 않았습니다.") { store.archive.root.albums.isEmpty == false }

        #expect(store.archive.root.photos.map(\.id) == [1])
        #expect(store.archive.root.albums[id: 7]?.count == 1)
        #expect(store.receivedPhotoToken == "token-1")
        #expect(store.archive.path.isEmpty)
        #expect(store.toast == nil)
    }

    @Test("보관함 사진을 받는 중에 공유받은 사진을 앨범 없이 저장해도, 저장한 사진까지 보관함에 보인다")
    func receivedPhotoSaved_whileArchiveIsLoading_showsSavedPhoto() async throws {
        let network = SlowFirstPhotoListNetwork()
        let repository = withDependencies { $0.networkProvider = network } operation: { DefaultArchiveRepository() }
        let receivedPhoto = try #require(ReceivedPhotoFeature.State(token: "token-1", photo: Self.receivedPhoto))
        let store = makeStore {
            $0.destination = .receivedPhoto(receivedPhoto)
        } dependencies: {
            // 저장하면 받던 목록 요청이 취소되는 것까지 보려고, 실제 저장소를 씁니다.
            $0.archiveClient = withDependencies { $0.archiveRepository = repository } operation: { .liveValue }
        }

        store.send(.archive(.root(.onAppear)))
        await waitUntil("보관함 사진을 요청하지 않았습니다.") { network.photoListRequestCount.value == 1 }
        store.send(.destination(.presented(.receivedPhoto(.saveButtonTapped))))
        store.send(.destination(.presented(.receivedPhoto(.selectUploadAlbum(.presented(.tapUploadWithoutAlbum))))))
        await waitUntil("저장한 사진이 보관함에 보이지 않습니다.") { store.archive.root.photos.isEmpty == false }

        #expect(store.archive.root.photos.map(\.id) == [2, 1])
        #expect(store.archive.root.isFetchingPhotos == false)
    }

    @Test("공유받은 사진을 앨범에 저장하면 사진 화면을 닫고 그 앨범을 연다. 보관함 첫 화면에 들어온 것으로 남기지 않는다")
    func receivedPhotoSaved_inAlbum_opensAlbum() async throws {
        let events = LockIsolated<[String]>([])
        let store = try makeReceivedPhotoStore(events: events)

        store.send(.destination(.presented(.receivedPhoto(.saveButtonTapped))))
        store.send(.destination(.presented(.receivedPhoto(.selectUploadAlbum(.presented(.tapSelectAlbumAndUpload))))))
        store.send(.destination(.presented(.receivedPhoto(.selectUploadAlbum(.presented(.albumSelection(.onAppear)))))))
        await waitUntil("앨범 목록을 불러오지 않았습니다.") { store.albumsToSelect?[id: 7] != nil }
        store.send(.destination(.presented(.receivedPhoto(.selectUploadAlbum(.presented(.albumSelection(.tapAlbum(7))))))))
        store.send(.destination(.presented(.receivedPhoto(.selectUploadAlbum(.presented(.albumSelection(.tapConfirm)))))))
        await waitUntil("고른 앨범이 열리지 않았습니다.") { store.archive.path.isEmpty == false }

        let openedAlbum = try #require(store.archive.path.last?.albumDetail?.album)
        #expect(openedAlbum.id == 7)
        #expect(openedAlbum.count == 1)
        #expect(store.destination == nil)
        #expect(store.toast?.message == "사진을 앨범에 추가했어요.")
        #expect(store.toast?.style == .success)
        #expect(store.isTabbarHidden)

        await waitUntil("저장한 사진을 보관함에 불러오지 않았습니다.") { store.archive.root.photos.isEmpty == false }
        await waitUntil("앨범을 다시 불러오지 않았습니다.") { store.archive.root.albums.isEmpty == false }
        #expect(events.value.isEmpty)
    }

    @Test("공유받은 사진을 저장하는 사이 링크가 만료되면 사진 화면을 닫고 앱 홈에서 안내한다")
    func receivedPhotoSave_whenLinkUnavailable_showsAlertOnHome() async throws {
        let receivedPhoto = try #require(ReceivedPhotoFeature.State(token: "token-1", photo: Self.receivedPhoto))
        let store = makeStore {
            $0.destination = .receivedPhoto(receivedPhoto)
        } dependencies: {
            $0.archiveClient.saveReceivedPhoto = { _, _ in throw ReceivedPhotoError.linkUnavailable }
        }

        store.send(.destination(.presented(.receivedPhoto(.saveButtonTapped))))
        store.send(.destination(.presented(.receivedPhoto(.selectUploadAlbum(.presented(.tapUploadWithoutAlbum))))))
        await waitUntil("링크 만료 안내가 뜨지 않았습니다.") { store.isReceivedPhotoUnavailableAlertPresented }

        #expect(store.destination == nil)
    }
}

extension MainTabCoordinatorTests {
    /// 링크 만료 안내 위에 떠서, 안내보다 먼저 닫아야 하는 창입니다.
    enum WindowOverAlert: CaseIterable, CustomTestStringConvertible {
        case photoPicker
        case photoLoading
        case uploadAlbumPopup

        var openAction: MainTabCoordinator.Action {
            switch self {
            case .photoPicker: .setPhotosPickerPresented(true)
            case .photoLoading: .imagePicker(.binding(.set(\.isLoading, true)))
            case .uploadAlbumPopup: .archive(.root(.processUploadImages(
                entities: [ImageUploadEntity(data: Data([0x01]), format: .jpeg)],
                appGroupID: nil
            )))
            }
        }

        var closeAction: MainTabCoordinator.Action {
            switch self {
            case .photoPicker: .setPhotosPickerPresented(false)
            case .photoLoading: .imagePicker(.imageConverted([]))
            case .uploadAlbumPopup: .archive(.root(.selectUploadAlbum(.presented(.tapDimmedBackground))))
            }
        }

        var testDescription: String {
            switch self {
            case .photoPicker: "사진 고르는 창"
            case .photoLoading: "고른 사진을 불러오는 중"
            case .uploadAlbumPopup: "앨범을 묻는 팝업"
            }
        }
    }
}


// MARK: - Helpers

private extension MainTabCoordinatorTests {
    /// 지도에 `강남` 검색 결과를 반영해 둔 메인 탭 스토어입니다. 보낸 분석 이벤트의 이름은 `events`에 차례로 모읍니다.
    ///
    /// `MainTabCoordinator.State`가 `Equatable`이 아니어서 `TestStore` 대신 `Store`로 액션을 보냅니다.
    func makeStore(
        events: LockIsolated<[String]> = .init([]),
        update: (inout MainTabCoordinator.State) -> Void = { _ in },
        dependencies: @escaping (inout DependencyValues) -> Void = { _ in }
    ) -> StoreOf<MainTabCoordinator> {
        var state = MainTabCoordinator.State()
        state.map.root.appliedSearchQuery = PhotoBoothSearchQuery(rawValue: "강남")
        update(&state)

        return Store(initialState: state) {
            MainTabCoordinator()
        } withDependencies: {
            $0.analyticsClient.logEvent = { event in
                events.withValue { $0.append(event.name.value) }
            }
            dependencies(&$0)
        }
    }

    /// 공유받은 사진을 보고 있는 메인 탭 스토어입니다. 저장하고 나면 보관함에 사진 한 장이 생기고 7번 앨범의 장수가 한 장 늘어납니다.
    func makeReceivedPhotoStore(events: LockIsolated<[String]> = .init([])) throws -> StoreOf<MainTabCoordinator> {
        let isSaved = LockIsolated(false)
        let receivedPhoto = try #require(ReceivedPhotoFeature.State(token: "token-1", photo: Self.receivedPhoto))
        return makeStore(events: events) {
            $0.destination = .receivedPhoto(receivedPhoto)
        } dependencies: {
            $0.archiveClient.saveReceivedPhoto = { _, _ in isSaved.setValue(true) }
            $0.archiveClient.refreshPhotos = { _, _, _ in
                let photo = PhotoEntity(id: 1, imageURL: nil, createdAt: Date(timeIntervalSince1970: 0))
                return ArchivePhotoSnapshot(photos: isSaved.value ? [photo] : [], totalCount: 1, hasNext: false)
            }
            $0.archiveClient.getAlbumList = {
                [AlbumEntity(id: 7, name: "여행", photoCount: isSaved.value ? 1 : 0, coverImageURLString: "")]
            }
            // 앨범을 불러올 때 즐겨찾기 앨범도 함께 부릅니다. 여기서는 보지 않으므로 실패로 바로 끝냅니다.
            $0.archiveClient.getFavoriteAlbumInfo = { throw CancellationError() }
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

    /// 지도에서 고르는 테스트 지점입니다.
    static var photoBooth: PhotoBooth {
        PhotoBooth(
            id: "1",
            brand: PhotoBoothBrand(id: 2, name: "인생네컷", englishName: "LIFE4CUT", imageURL: nil),
            name: "강남1호점",
            coordinate: .init(latitude: 37.5021077, longitude: 127.0271830),
            address: "서울 강남구 강남대로102길 16"
        )
    }

    /// 이미지로 읽을 수 있는 공유받은 사진입니다.
    nonisolated static let receivedPhoto = ReceivedPhoto(
        imageData: UIGraphicsImageRenderer(size: CGSize(width: 2, height: 3)).pngData { _ in },
        expiresAt: nil
    )

    /// 필수 약관에 모두 동의한 테스트 사용자입니다.
    static let user = User(
        id: 900_002,
        nickname: "테스트",
        email: nil,
        profileImageURL: nil,
        providerType: .test,
        allRequiredTermsAgreed: true
    )
}

private extension MainTabCoordinator.State {
    /// 공유받은 사진을 저장할 앨범 목록입니다. 목록이 떠 있지 않으면 없습니다.
    var albumsToSelect: IdentifiedArrayOf<AlbumItem>? {
        guard case let .receivedPhoto(receivedPhoto) = destination else { return nil }
        return receivedPhoto.selectUploadAlbum?.albumSelection?.albums
    }
}

/// 첫 사진 목록 요청에는 취소될 때까지 답하지 않고, 그다음부터는 저장한 사진까지 든 목록을 주는 서버입니다.
private final class SlowFirstPhotoListNetwork: NetworkProvider {
    let photoListRequestCount = LockIsolated(0)

    func requestVoid(endpoint: Endpoint) async throws {}

    func request(endpoint: Endpoint) async throws -> BaseResponseDTO<EmptyData> { try decode(data: "{}") }

    func request<T: Decodable>(endpoint: Endpoint) async throws -> BaseResponseDTO<T> {
        // 앨범 목록은 여기서 보지 않으므로 바로 끝냅니다.
        guard endpoint.path == "photos" else { throw CancellationError() }
        if photoListRequestCount.withValue({ $0 += 1; return $0 }) == 1 { try await Task.never() }
        let items = [2, 1].map {
            #"{"photoId": \#($0), "imageUrl": "https://example.com/\#($0).jpg", "favorite": false, "contentType": "image/jpeg", "createdAt": "2026-12-26T10:00:00"}"#
        }
        return try decode(data: #"{"items": [\#(items.joined(separator: ","))], "hasNext": false, "totalCount": 2}"#)
    }

    private func decode<T: Decodable>(data: String) throws -> BaseResponseDTO<T> {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = ServerDateCodec.dateDecodingStrategy
        return try decoder.decode(
            BaseResponseDTO<T>.self,
            from: Data(#"{"resultCode": "D-0", "message": "OK", "data": \#(data)}"#.utf8)
        )
    }
}
