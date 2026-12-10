//
//  MainTabCoordinator.swift
//  Neki-iOS
//
//  Created by OneTen on 1/15/26.
//

import SwiftUI
import ComposableArchitecture
import AVFoundation
import UserNotifications
// import Pose
// import Archive

@Reducer
struct MainTabCoordinator {
    private enum CancelID: Hashable {
        case receivedPhotoRequest
    }
    
    @ObservableState
    struct State {
        @Shared(.appStorage(AppStorageKey.userSessionStatus)) var userSessionStatus: UserSessionStatus = .signedOut
        var selectedTab: NekiTab = .archive
        
        // 하위 코디네이터들의 State를 보유
        var pose = PoseCoordinator.State()
        var archive = ArchiveCoordinator.State()
        var map = MapCoordinator.State()
        var myPage = MyPageCoordinator.State()
        
        var imagePicker = ImagePickerFeature.State(mediaType: .photoBooth, autoUpload: false)
        
        var isPhotoPickerPresented: Bool = false
        var pendingPresentation: PendingPresentation?
        /// QR로 받은 사진입니다. QR 화면이 다 닫힌 뒤 보관함의 앨범 묻기 팝업에 넘깁니다.
        var pendingQRImage: ImageUploadEntity?
        
        @Presents var destination: Destination.State?
        
        var isTabbarHidden: Bool = false
        var toast: NekiToastItem? = nil
        var isPermissionAlertPresented: Bool = false
        var isPushNotificationPermissionAlertPresented: Bool = false
        /// 만료됐거나 삭제된 공유 링크로 들어와 안내해야 하는지입니다.
        var needsReceivedPhotoUnavailableAlert: Bool = false
        /// 지금 불러오는 공유받은 사진의 토큰입니다.
        var loadingReceivedPhotoToken: String?
        var notificationGuide: NotificationGuideFeature.State

        init(notificationGuideEntry: NotificationGuideEntry = .regular) {
            self.notificationGuide = NotificationGuideFeature.State(entry: notificationGuideEntry)
        }
        
        var user: User {
            get {
                guard case let .signedIn(user) = userSessionStatus else { return .dummy }
                return user
            }
            
            set {
                $userSessionStatus.withLock { $0 = .signedIn(newValue) }
            }
        }
        
        /// 만료됐거나 삭제된 공유 링크라는 안내를 지금 띄울지입니다.
        ///
        /// 사진을 고르거나 앨범을 묻는 창은 이 안내 위에 뜨는데, 안내가 떠 있으면 그 창까지 눌리지 않아 어느 쪽도 닫을 수 없습니다. 그래서 그 창이 닫힌 뒤에 띄웁니다.
        var isReceivedPhotoUnavailableAlertPresented: Bool {
            get {
                needsReceivedPhotoUnavailableAlert
                && !isPhotoPickerPresented
                && !imagePicker.isLoading
                && archive.root.selectUploadAlbum == nil
            }
            set { needsReceivedPhotoUnavailableAlert = newValue }
        }
        
        /// 불러오는 중이거나 보고 있는 공유받은 사진의 토큰입니다.
        var receivedPhotoToken: String? {
            guard case let .receivedPhoto(receivedPhoto) = destination else { return loadingReceivedPhotoToken }
            return receivedPhoto.token
        }
        
        /// 지금 탭의 첫 화면이 맨 위에 있는지, QR·알림 목록처럼 탭 전체를 덮는 화면이 떠 있는지입니다.
        var firstScreenCoverage: FirstScreenCoverage {
            let isOnTop = switch selectedTab {
            case .archive: archive.path.isEmpty
            case .pose: pose.path.isEmpty
            case .add: false
            case .map: map.path.isEmpty
            case .myPage: myPage.path.isEmpty
            }
            let isCovered = switch destination {
            case .qrScan, .notificationList, .receivedPhoto: true
            case .uploadSelection, .none: false
            }
            return FirstScreenCoverage(tab: selectedTab, isOnTop: isOnTop, isCovered: isCovered)
        }
        
        /// 보관함 첫 화면의 사진 추가 메뉴가 떠 있어 탭바까지 어둡게 덮어야 하는지입니다.
        var isAddPhotoMenuCoveringTabBar: Bool {
            selectedTab == .archive && archive.root.isAddPhotoMenuPresented
        }
    }
    
    enum Action: BindableAction {
        // Binding Actions
        case binding(BindingAction<State>)
        
        // Child Actions
        case pose(PoseCoordinator.Action)
        case archive(ArchiveCoordinator.Action)
        case map(MapCoordinator.Action)
        case myPage(MyPageCoordinator.Action)
        case imagePicker(ImagePickerFeature.Action)
        case destination(PresentationAction<Destination.Action>)
        case notificationGuide(NotificationGuideFeature.Action)
        
        // View Actions
        case onTapAddButton
        case onTapQRScan
        case onTapGallery
        case uploadSelectionSheetDismissed
        case qrScanCoverDismissed
        
        // Internal Actions
        case qrScannerPresented
        case setPhotosPickerPresented(Bool)
        case presentPermissionAlert
        case dismissPermissionAlert
        case requestNotificationList
        case pushNotificationListAuthorizationResponse(Result<UNAuthorizationStatus, Error>)
        case dismissPushNotificationPermissionAlert
        case openAppSettings
        case receivedPhotoResponse(token: String, Result<ReceivedPhoto, Error>)
        case route(AppRouteRequest)
        
        case onAppear
        case tabChanged(NekiTab)
        case sceneDidBecomeActive
        
        case delegate(Delegate)
        enum Delegate {
            case signedOut
            case withdraw
        }
    }
    
    @Dependency(\.qrScannerClient) private var qrScannerClient
    @Dependency(\.openURL) private var openURL
    @Dependency(\.pushNotificationClient) private var pushNotificationClient
    @Dependency(\.receivedPhotoClient) private var receivedPhotoClient
    
    var body: some ReducerOf<Self> {
        BindingReducer()
        
        Scope(state: \.archive, action: \.archive) { ArchiveCoordinator() }
        Scope(state: \.pose, action: \.pose) { PoseCoordinator() }
        Scope(state: \.map, action: \.map) { MapCoordinator() }
        Scope(state: \.myPage, action: \.myPage) { MyPageCoordinator() }
        Scope(state: \.imagePicker, action: \.imagePicker) { ImagePickerFeature() }
        Scope(state: \.notificationGuide, action: \.notificationGuide) { NotificationGuideFeature() }
        
        Reduce { (state: inout State, action: Action) -> Effect<Action> in
            switch action {
            case .binding: return .none
                
            case .onAppear:
                return .merge(
                    .send(.notificationGuide(.mainTabAppeared(isFirstScreenCovered: state.firstScreenCoverage.isCovered))),
                    .send(.tabChanged(state.selectedTab))
                )
                
            case let .tabChanged(tab):
                // 화면 진입 이벤트는 각 탭의 첫 화면이 보일 때 그 화면이 보내므로 여기서는 보내지 않습니다.
                // 지도 탭으로 돌아오면 첫 지도 화면으로 되돌리도록 지도에 알립니다. 초기화는 지도가 맡습니다.
                guard tab == .map else { return .none }
                return .send(.map(.root(.didEnterTab)))
                
            case .onTapAddButton:
                state.destination = .uploadSelection
                return .none
                
            case .onTapGallery:
                guard state.destination != nil else { return .none }
                state.pendingPresentation = .gallery
                state.destination = nil
                return .none
                
            case .uploadSelectionSheetDismissed:
                guard let pendingPresentation = state.pendingPresentation else { return .none }
                state.pendingPresentation = nil
                switch pendingPresentation {
                case .gallery: return .send(.setPhotosPickerPresented(true))
                }
                
            case let .setPhotosPickerPresented(isPresented):
                state.isPhotoPickerPresented = isPresented
                return .none
                
            case .onTapQRScan:
                state.destination = nil
                switch qrScannerClient.checkAuthorizationStatus() {
                case .authorized: return .send(.qrScannerPresented)
                case .notDetermined:
                    return .run { send in
                        let isAuthorized = await qrScannerClient.requestAccess()
                        guard isAuthorized else { return await send(.presentPermissionAlert) }
                        await send(.qrScannerPresented)
                    }
                    
                case .denied, .restricted:
                    return .send(.presentPermissionAlert)
                    
                @unknown default:
                    return .none
                }
                
            case .qrScannerPresented:
                state.destination = .qrScan(QRCodeScanFeature.State(user: state.user))
                return .none
                
            case .presentPermissionAlert:
                state.isPermissionAlertPresented = true
                return .none
                
            case .dismissPermissionAlert:
                state.isPermissionAlertPresented = false
                return .none

            case .requestNotificationList:
                return .run { send in
                    await send(.pushNotificationListAuthorizationResponse(Result {
                        let status = try await pushNotificationClient.checkAuthorizationStatus()
                        let resolvedStatus: UNAuthorizationStatus
                        if status == .notDetermined {
                            _ = try await pushNotificationClient.requestAuthorization()
                            resolvedStatus = try await pushNotificationClient.checkAuthorizationStatus()
                        } else {
                            resolvedStatus = status
                        }
                        if NotificationPermission(resolvedStatus) == .enabled {
                            _ = try? await pushNotificationClient.synchronizeDeviceToken()
                        }
                        return resolvedStatus
                    }))
                }

            case let .pushNotificationListAuthorizationResponse(.success(status)):
                guard NotificationPermission(status) == .enabled else {
                    state.isPushNotificationPermissionAlertPresented = true
                    return .none
                }
                state.destination = .notificationList(.init())
                return .none

            case .pushNotificationListAuthorizationResponse(.failure):
                state.isPushNotificationPermissionAlertPresented = true
                return .none

            case .dismissPushNotificationPermissionAlert:
                state.isPushNotificationPermissionAlertPresented = false
                return .none
                
            case .openAppSettings:
                state.isPermissionAlertPresented = false
                state.isPushNotificationPermissionAlertPresented = false
                return .run { _ in
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    await openURL(url)
                }

            case let .receivedPhotoResponse(token, result):
                // 불러오는 사이에 다른 링크로 들어왔으면 앞 사진은 열지 않습니다.
                guard state.loadingReceivedPhotoToken == token else { return .none }
                state.loadingReceivedPhotoToken = nil
                switch result.map({ ReceivedPhotoFeature.State(token: token, photo: $0) }) {
                case let .success(receivedPhoto?):
                    state.destination = .receivedPhoto(receivedPhoto)
                case .failure(ReceivedPhotoError.linkUnavailable):
                    state.isReceivedPhotoUnavailableAlertPresented = true
                case .success(nil), .failure:
                    state.toast = NekiToastItem("사진을 불러오지 못했어요. 다시 시도해 주세요", style: .error)
                }
                return .none

            case let .destination(.presented(.receivedPhoto(.delegate(.didSavePhoto(album))))):
                // 보관함으로 돌아가면 저장한 사진이 바로 보이도록, 보관함의 사진과 앨범을 미리 새로 불러옵니다.
                let refreshArchive = Effect<Action>.merge(
                    .send(.archive(.root(.fetchPhotos))),
                    .send(.archive(.root(.fetchAlbums)))
                )
                guard let album else { return refreshArchive }
                state.toast = NekiToastItem("사진을 앨범에 추가했어요.", style: .success)
                return .merge(
                    refreshArchive,
                    .run { @MainActor send in
                        // 고른 앨범을 사진 화면 아래에 움직임 없이 먼저 연 다음, 사진 화면을 닫습니다.
                        // 한꺼번에 바꾸면 화면이 내려가는 사이로 앨범이 옆에서 밀려 들어오고, 먼저 닫으면 보관함 첫 화면에 들어온 것으로 잘못 남습니다.
                        var withoutAnimation = Transaction()
                        withoutAnimation.disablesAnimations = true
                        send(.archive(.root(.afterUploadNavigateToAlbumDetail(album))), transaction: withoutAnimation)
                        send(.destination(.dismiss))
                    }
                )

            case .destination(.presented(.receivedPhoto(.delegate(.linkUnavailable)))):
                state.destination = nil
                state.isReceivedPhotoUnavailableAlertPresented = true
                return .none

            case let .route(request):
                return route(state: &state, to: request)
                
            case .archive(.delegate(.requestQRScan)), .pose(.delegate(.requestQRScan)):
                state.destination = nil
                return .send(.onTapQRScan)
                
            case .archive(.delegate(.requestGallery)):
                return .send(.setPhotosPickerPresented(true))

            case .archive(.delegate(.requestNotificationList)),
                 .pose(.delegate(.requestNotificationList)),
                 .myPage(.delegate(.requestNotificationList)):
                return .send(.requestNotificationList)
                
            case let .archive(.delegate(.showToast(item))):
                state.toast = item
                return .none
                
            case let .map(.delegate(.showToast(item))):
                state.toast = item
                return .none
                
            case .map(.delegate(.didOpenPhotoBoothDetail)):
                return .send(.notificationGuide(.photoBoothDetailEntered))
                
            case .myPage(.delegate(.didLogout)):
                return .run { send in
                    await send(.archive(.root(.clearData)))
                    await send(.delegate(.signedOut))
                }
                
            case .myPage(.delegate(.didWithdraw)):
                return .run { send in
                    await send(.archive(.root(.clearData)))
                    await send(.delegate(.withdraw))
                }

            case let .imagePicker(.delegate(.imagesConverted(entities))):
                state.isPhotoPickerPresented = false
                state.selectedTab = .archive
                guard !entities.isEmpty else { return .none }
                return .send(.archive(.root(.processUploadImages(entities: entities, appGroupID: nil))))
                
            case let .destination(.presented(.qrScan(.addPhotoFromQRScanner(image)))):
                // 같은 갱신에서 팝업까지 띄우면 QR 화면이 내려가지 않고 한 번에 사라집니다.
                // 사진은 맡아 두었다가 QR 화면이 다 닫히면 팝업에 넘깁니다. 보관함은 지금 첫 화면으로 돌려 내려가는 QR 화면 아래로 보이게 합니다.
                state.pendingQRImage = image
                state.destination = nil
                state.selectedTab = .archive
                state.archive.path.removeAll()
                return .none
                
            case .qrScanCoverDismissed:
                guard let image = state.pendingQRImage else { return .none }
                state.pendingQRImage = nil
                return .send(.archive(.root(.addPhotoFromQRScanner(image: image))))
                
            case .destination(.presented(.qrScan(.addPhotoFromGalleryButtonTapped))):
                state.destination = nil
                return .run { send in
                    await send(.onTapGallery)
                    await send(.setPhotosPickerPresented(true))
                }
                
            case .sceneDidBecomeActive:
                return .send(.notificationGuide(.sceneDidBecomeActive))
                
            case let .notificationGuide(.delegate(.showToast(item))):
                state.toast = item
                return .none
                
            default:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        .onChange(of: \.firstScreenCoverage) { oldValue, state in
            // QR·알림 목록이 닫혀도 아래 탭 첫 화면의 onAppear는 다시 불리지 않습니다.
            // 탭과 화면이 그대로인 채 닫혀 첫 화면이 다시 보이면, 그 화면에 알려 화면 진입을 남기게 합니다.
            // 닫히면서 탭이 바뀌거나 첫 화면으로 돌아가면 다시 그려지는 첫 화면의 onAppear가 남기므로 알리지 않습니다.
            let newValue = state.firstScreenCoverage
            guard oldValue.isCovered, newValue.isCovered == false,
                  oldValue.tab == newValue.tab, oldValue.isOnTop, newValue.isOnTop else { return .none }
            
            switch newValue.tab {
            case .archive: return .send(.archive(.root(.fullScreenCoverDismissed)))
            case .pose: return .send(.pose(.root(.fullScreenCoverDismissed)))
            case .map: return .send(.map(.root(.fullScreenCoverDismissed)))
            case .add, .myPage: return .none
            }
        }
        
        Reduce { (state: inout State, action: Action) -> Effect<Action> in
            switch state.selectedTab {
            case .archive: state.isTabbarHidden = !state.archive.path.isEmpty
            case .pose: state.isTabbarHidden = !state.pose.path.isEmpty
            case .add: return .none
            case .map: state.isTabbarHidden = state.map.hidesTabBar
            case .myPage: state.isTabbarHidden = !state.myPage.path.isEmpty
            }
            return .none
        }
    }
}

private extension MainTabCoordinator {
    func route(
        state: inout MainTabCoordinator.State,
        to request: AppRouteRequest
    ) -> Effect<MainTabCoordinator.Action> {
        state.destination = nil
        state.loadingReceivedPhotoToken = nil
        // 사진 추가 메뉴를 띄운 채 다른 화면으로 옮겨 가면 어두운 배경이 남으므로 메뉴를 닫습니다.
        state.archive.root.isAddPhotoMenuPresented = false

        switch request {
        case .archive:
            state.selectedTab = .archive
            state.archive.path.removeAll()
            return .none

        case .archivePhoto(_):
            state.selectedTab = .archive
            state.archive.path.removeAll()
            return .none

        case .pose:
            state.selectedTab = .pose
            state.pose.path.removeAll()
            return .none

        case .map, .mapBrand(_), .mapBooth(_):
            state.selectedTab = .map
            state.map.path.removeAll()
            return .none

        case .myPage:
            state.selectedTab = .myPage
            state.myPage.path.removeAll()
            return .none

        case .notificationList:
            state.destination = .notificationList(.init())
            return .none

        case let .shareExtension(appGroupID):
            state.selectedTab = .archive
            state.archive.path.removeAll()
            // 알림 안내 모달이 앨범 선택 화면을 막지 않도록 안내에 먼저 알립니다.
            return .concatenate(
                .send(.notificationGuide(.shareEntryStarted)),
                .send(.archive(.root(.addPhotoFromShareExtension(appGroupID: appGroupID))))
            )

        case let .receivedPhoto(token):
            // 사진을 닫거나 더 볼 수 없는 링크면 앱 홈이 보이도록 먼저 돌려놓습니다.
            state.selectedTab = .archive
            state.archive.path.removeAll()
            state.isReceivedPhotoUnavailableAlertPresented = false
            state.loadingReceivedPhotoToken = token
            return .concatenate(
                // 같은 링크를 다시 열면 토큰으로는 앞 요청과 구분되지 않으므로, 앞 요청을 취소해 그 결과를 받지 않습니다.
                .cancel(id: CancelID.receivedPhotoRequest),
                .send(.notificationGuide(.shareEntryStarted)),
                .run { send in
                    await send(.receivedPhotoResponse(token: token, Result {
                        try await receivedPhotoClient.fetchPhoto(token: token)
                    }))
                }
                .cancellable(id: CancelID.receivedPhotoRequest, cancelInFlight: true)
            )
        }
    }
}

extension MainTabCoordinator {
    @Reducer
    enum Destination {
        case uploadSelection
        case qrScan(QRCodeScanFeature)
        case notificationList(PushNotificationListFeature)
        case receivedPhoto(ReceivedPhotoFeature)
    }
    enum PendingPresentation {
        case gallery
    }
    /// 탭 첫 화면을 덮었던 화면이 닫혀 그 첫 화면이 다시 보이는지 판단하려고 액션 전후로 비교하는 값입니다.
    struct FirstScreenCoverage: Equatable {
        let tab: NekiTab
        let isOnTop: Bool
        let isCovered: Bool
    }
}
