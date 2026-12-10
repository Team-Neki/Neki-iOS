//
//  MainTabCoordinatorView.swift
//  Neki-iOS
//
//  Created by OneTen on 1/15/26.
//

import SwiftUI
import ComposableArchitecture
import PhotosUI
// import Pose
// import Archive

struct MainTabCoordinatorView: View {
    @Bindable var store: StoreOf<MainTabCoordinator>
    @State private var sheetHeight: CGFloat = 1
    
    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch store.selectedTab {
                case .archive:
                    ArchiveCoordinatorView(store: store.scope(state: \.archive, action: \.archive))
                
                case .pose:
                    PoseCoordinatorView(store: store.scope(state: \.pose, action: \.pose))
                    
                case .add:
                    EmptyView()
                    
                case .map:
                    MapCoordinatorView(store: store.scope(state: \.map, action: \.map))

                case .myPage:
                    MyPageCoordinatorView(store: store.scope(state: \.myPage, action: \.myPage))
                }
            }
            
            if !store.isTabbarHidden {
                NekiTabBar(selectedTab: $store.selectedTab) { store.send(.onTapAddButton) }
                    .overlay {
                        // 보관함 화면은 탭바 아래까지만 덮을 수 있어, 탭바 위는 여기서 같은 배경으로 덮습니다.
                        if store.isAddPhotoMenuCoveringTabBar {
                            ArchiveAddPhotoDim {
                                store.send(.archive(.root(.dismissAddPhotoMenu)), animation: ArchiveAddPhotoButton.animation)
                            }
                        }
                    }
            }
            
        }
        .nekiLoading(
            isPresented: store.imagePicker.isLoading || store.loadingReceivedPhotoToken != nil,
            message: "사진을 불러오고 있어요."
        )
        .onAppear {
            store.send(.onAppear)
        }
        .onChange(of: store.selectedTab) { _, newTab in
            store.send(.tabChanged(newTab))
        }
        .modifier(NotificationGuideModalModifier(store: store.scope(state: \.notificationGuide, action: \.notificationGuide)))
        .nekiAlert(
            isPresented: $store.isPermissionAlertPresented,
            style: .cancelable,
            title: "카메라 권한",
            subtitle: "QR 인식을 위해 카메라 접근이 필요해요",
            confirmText: "허용",
            cancelText: "취소",
            onConfirm: { store.send(.openAppSettings) },
            onCancel: { store.send(.dismissPermissionAlert) }
        )
        .nekiAlert(
            isPresented: $store.isPushNotificationPermissionAlertPresented,
            style: .cancelable,
            title: "알림이 꺼져있어요.",
            subtitle: "네키 알림을 받으려면\n기기 설정에서 알림 권한을 허용해주세요.",
            confirmText: "설정으로 이동",
            cancelText: "나중에",
            onConfirm: { store.send(.openAppSettings) },
            onCancel: { store.send(.dismissPushNotificationPermissionAlert) }
        )
        .nekiAlert(
            isPresented: $store.isReceivedPhotoUnavailableAlertPresented,
            title: "열 수 없는 링크예요",
            subtitle: "만료됐거나 삭제된 링크예요",
            onConfirm: { store.isReceivedPhotoUnavailableAlertPresented = false }
        )
        // 알림 모달의 어두운 배경 위에도 보이도록 모달들 뒤에 둡니다.
        .nekiToast(item: $store.toast)
        .sheet(isPresented: Binding($store.scope(state: \.$destination, action: \.destination).uploadSelection)) {
            store.send(.uploadSelectionSheetDismissed)
        } content: {
            UploadSelectionSheet(store: store)
        }
        .fullScreenCover(item: $store.scope(state: \.$destination, action: \.destination).qrScan) {
            store.send(.qrScanCoverDismissed)
        } content: { qrStore in
            QRCodeScannerView(store: qrStore)
        }
        .fullScreenCover(item: $store.scope(state: \.$destination, action: \.destination).notificationList) { notificationStore in
            PushNotificationListCoordinatorView(store: notificationStore)
        }
        .fullScreenCover(item: $store.scope(state: \.$destination, action: \.destination).receivedPhoto) { receivedPhotoStore in
            NavigationStack {
                ReceivedPhotoView(store: receivedPhotoStore)
            }
            // 업데이트 안내가 뜨면 앱 전체가 눌리지 않게 되고, 그 안내는 이 화면에 가려 닫을 수 없습니다. 이 화면은 계속 눌리게 둡니다.
            .environment(\.isEnabled, true)
        }
        .photosPicker(
            isPresented: $store.isPhotoPickerPresented.sending(\.setPhotosPickerPresented),
            selection: $store.imagePicker.pickerItems.sending(\.imagePicker.pickerItemsChanged),
            maxSelectionCount: store.imagePicker.remainingCount,
            matching: .images
        )
    }
}


// MARK: - Subviews

extension MainTabCoordinatorView {
    struct UploadSelectionSheet: View {
        @Bindable var store: StoreOf<MainTabCoordinator>
        @State private var sheetHeight: CGFloat = 1
        
        var body: some View {
            VStack(spacing: 4) {
                Capsule()
                    .frame(width: 45, height: 4)
                    .padding(.horizontal, 165)
                    .padding(.vertical, 10)
                    .foregroundStyle(.gray100)
                
                VStack(alignment: .leading, spacing: 24) {
                    Text("네컷사진 추가")
                        .nekiFont(.title20SemiBold)
                        .foregroundStyle(.gray900)
                    
                    HStack(spacing: 36) {
                        Button {
                            store.send(.onTapQRScan)
                        } label: {
                            VStack(spacing:  8) {
                                Image(.iconAddQr)
                                Text("QR로 추가")
                            }
                        }
                        
                        Button {
                            store.send(.onTapGallery)
                        } label: {
                            VStack(spacing:  8) {
                                Image(.iconAddGallery)
                                Text("갤러리에서 추가")
                            }
                        }
                    }
                    .nekiFont(.body14Medium)
                    .foregroundStyle(.gray700)
                    .frame(maxWidth: .infinity)
                }
                .padding()
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .safeAreaPadding(.bottom)
            .presentationBackground(.white)
            .presentationCornerRadius(20)
            .presentationDragIndicator(.hidden)
            .autoSizingDetent($sheetHeight)
        }
    }
}
