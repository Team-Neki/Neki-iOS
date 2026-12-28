//
//  ArchiveView.swift
//  Neki-iOS
//
//  Created by OneTen on 1/7/26.
//

import SwiftUI
import ComposableArchitecture
import Kingfisher

struct ArchiveView: View {
    
    @State var addAlbumSheetPresented: Bool = false
    /// 목록이 맨 위에 있어 사진 추가 버튼을 "사진 추가" 글자까지 펼쳐 보일지입니다.
    @State private var isAddPhotoButtonExpanded: Bool = true
    @State private var maximumDisplayHeight: CGFloat = .infinity
    
    @Bindable var store: StoreOf<ArchiveFeature>
    
    
    var body: some View {
        @Binding(store.$showTooltip) var showTooltip

        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                header(isTooltipPresented: $showTooltip)
                    .zIndex(9)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        albumSection
                            .padding(.bottom, 28)
                        
                        recentPhotoSection
                    }
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .preference(
                                    key: ScrollOffsetKey.self,
                                    value: geo.frame(in: .named("ARCHIVE_SCROLL")).minY
                                )
                        }
                    )
                }
                .scrollIndicators(.never)
                .coordinateSpace(name: "ARCHIVE_SCROLL")
                .onPreferenceChange(ScrollOffsetKey.self) { value in
                    let shouldExpand = value >= -20
                    guard isAddPhotoButtonExpanded != shouldExpand else { return }
                    withAnimation(ArchiveAddPhotoButton.animation) { isAddPhotoButtonExpanded = shouldExpand }
                }
            }
            
            // 툴팁이 보여져 있을 경우 화면 어디든 누르면 사라지게
            if showTooltip {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        showTooltip = false
                    }
            }
            
            // 툴팁이 떠 있어도 사진 추가 버튼은 한 번에 눌리도록, 툴팁을 닫는 층보다 위에 둡니다.
            addPhotoLayer
            
        }
        .nekiLoading(
            isPresented: isBlockingLoading,
            message: blockingLoadingMessage
        )
        .fullScreenCover(item: $store.scope(state: \.$selectUploadAlbum, action: \.selectUploadAlbum)) { store in
            SelectUploadAlbumView(store: store)
                .presentationBackground(.clear)
        }
        .transaction { transaction in
            transaction.disablesAnimations = true
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
            guard height > .zero, maximumDisplayHeight != height else { return }
            maximumDisplayHeight = height
        }
        .sheet(isPresented: $addAlbumSheetPresented) {
            ArchiveAlbumInputSheet(
                style: .add,
                text: $store.newAlbumTitle,
                errorMessage: store.albumTitleErrorMessage,
                isConfirmEnabled: store.isConfirmButtonEnabled,
                onCancel: {
                    store.send(.onTapCancelAddAlbum)
                    withAnimation {
                        addAlbumSheetPresented = false
                    }
                },
                onConfirm: {
                    store.send(.onTapConfirmAddAlbum)
                    withAnimation {
                        addAlbumSheetPresented = false
                    }
                }
            )
            .presentationDetents([.height(266)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(20)
            // 이 창이 떠 있을 때 메인 탭이 안내를 띄우면 이 창까지 눌리지 않게 됩니다. 입력하던 앨범을 마저 만들 수 있게 계속 눌리게 둡니다.
            .environment(\.isEnabled, true)
        }
        .task {
            await store.send(.onAppear).finish()
        }
    }

    private var isBlockingLoading: Bool {
        store.isLoading || store.isInitialFetchingPhotos
    }

    private var blockingLoadingMessage: String {
        store.isLoading ? "사진을 업로드하고 있어요." : "사진을 불러오고 있어요."
    }
}


// MARK: - Subviews

private extension ArchiveView {
    func header(isTooltipPresented: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 0) {
            Image(.iconLogo)
            
            Spacer()
            
            HStack(alignment: .center, spacing: 12) {
                Button {
                    store.send(.onTapQRScan)
                } label: {
                    Image(.iconQrCode)
                }
                .nekiTooltip(
                    isPresented: isTooltipPresented,
                    "QR스캔으로 빠르게 네컷을 추가해보세요!",
                    position: .bottom,
                    style: .dark,
                    showDismiss: false
                )
                
                Button {
                    store.send(.notificationButtonTapped)
                } label: {
                    Image(.iconBellFill)
                }
            }
        }
        .frame(height: 54)
        .padding(.horizontal, 20)
    }
    
    /// 사진 추가 버튼과, 버튼을 눌렀을 때 뜨는 메뉴·어두운 배경입니다.
    var addPhotoLayer: some View {
        ZStack(alignment: .bottomTrailing) {
            if store.isAddPhotoMenuPresented {
                ArchiveAddPhotoDim {
                    store.send(.dismissAddPhotoMenu, animation: ArchiveAddPhotoButton.animation)
                }
            }
            
            ArchiveAddPhotoButton(
                isExpanded: isAddPhotoButtonExpanded,
                isMenuPresented: store.isAddPhotoMenuPresented,
                onTap: { store.send(.onTapAddPhoto, animation: ArchiveAddPhotoButton.animation) },
                onTapQRScan: { store.send(.onTapAddPhotoFromQR, animation: ArchiveAddPhotoButton.animation) },
                onTapGallery: { store.send(.onTapAddPhotoFromGallery, animation: ArchiveAddPhotoButton.animation) }
            )
            // 시안에서 글자를 펼친 버튼은 오른쪽 18pt, 원은 20pt 떨어져 있습니다.
            .padding(.trailing, isAddPhotoButtonExpanded && !store.isAddPhotoMenuPresented ? 18 : 20)
            // 화면 아래 52pt는 탭바가 덮으므로, 탭바 위로 16pt 띄웁니다.
            .padding(.bottom, 68)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }
    
    var albumSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Text("앨범")
                    .nekiFont(.title20Bold)
                    .foregroundStyle(.gray900)
                
                Spacer()
                
                Button {
                    store.send(.onTapAllAlbums)
                } label: {
                    HStack(alignment: .center, spacing: 0) {
                        Text("전체 앨범")
                            .nekiFont(.body14Regular)
                            .foregroundStyle(.gray500)
                        
                        Image(.iconChevronRight)
                    }
                }
            }
            .padding(.bottom, 12)
            .padding(.horizontal, 20)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(store.previewAlbums, id: \.id) { album in
                        Button {
                            store.send(.albumTapped(album))
                        } label: {
                            AlbumCard(album: album)
                        }
                    }
                    
                    Button {
                        withAnimation {
                            addAlbumSheetPresented = true
                        }
                    } label: {
                        VStack(alignment: .center, spacing: 8) {
                            Image(.iconPlusRed)
                            
                            Text("새 앨범 추가")
                                .nekiFont(.body14Medium)
                        }
                        .frame(width: 124, height: 166)
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary400)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .background(content: {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(.primary400 , style: StrokeStyle(lineWidth: 2, lineCap: .round,
                                                                           dash: [5, 5], dashPhase: 0))
                    })
                    
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    var recentPhotoSection: some View {
        let lastPhotoID = store.photos.last?.id

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("최근 사진")
                    .nekiFont(.title20Bold)
                    .foregroundStyle(.gray900)
                
                Spacer()
                
                Button {
                    store.send(.onTapAllPhotos)
                } label: {
                    HStack(alignment: .center, spacing: 0) {
                        Text("모든 사진")
                            .nekiFont(.body14Regular)
                            .foregroundStyle(.gray500)
                        
                        Image(.iconChevronRight)
                    }
                }
            }
            .padding(.bottom, 12)
            
            if store.photos.isEmpty {
                ArchiveEmptyView(description: "아직 등록된 사진이 없어요\n찍은 네컷을 네키에 저장해보세요!")
                    .padding(.top, 70)
            } else {
                MasonryGridView(
                    items: Array(store.photos),
                    estimatedHeight: \.masonryEstimatedHeight
                ) { item in
                    ArchiveImageCard(item: item, onTapFavorite: { store.send(.onTapFavorite(item: item)) })
                        .onTapGesture {
                            store.send(.imageTapped(item))
                        }
                        .onAppear {
                            guard item.id == lastPhotoID else { return }
                            store.send(.loadMorePhotos)
                        }
                }
                .padding(.bottom, 76)
                .nekiImageMaximumDisplayHeight(maximumDisplayHeight)
            }
            
            if store.isFetchingPhotos && !store.photos.isEmpty {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .padding(.vertical, 20)
            }
        }
        .padding(.horizontal, 20)
    }
}

private extension ArchiveView {
    struct ScrollOffsetKey: PreferenceKey {
        static var defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value += nextValue()
        }
    }
}

#Preview {
    ArchiveCoordinatorView(store: .init(initialState: ArchiveCoordinator.State(), reducer: { ArchiveCoordinator() }))
}
