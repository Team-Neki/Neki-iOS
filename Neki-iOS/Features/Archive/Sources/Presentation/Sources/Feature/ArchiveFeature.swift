//
//  ArchiveFeature.swift
//  Neki-iOS
//
//  Created by OneTen on 1/7/26.
//

import SwiftUI
import ComposableArchitecture
import os

@Reducer
struct ArchiveFeature {
    private enum CancelID: Hashable {
        case photoListRequest
    }
    
    @ObservableState
    struct State {
        var photos: IdentifiedArrayOf<PhotoEntity> = []
        var albums: IdentifiedArrayOf<AlbumItem> = []
        
        var previewAlbums: IdentifiedArrayOf<AlbumItem> {
            return IdentifiedArray(uniqueElements: albums.prefix(5))
        }
        
        @Shared(.appStorage("showTooltip")) var showTooltip: Bool = true
        @Presents var selectUploadAlbum: SelectUploadAlbumFeature.State?
        
        var newAlbumTitle: String = ""
        var albumTitleErrorMessage: String? = nil
        
        var isConfirmButtonEnabled: Bool {
            return !newAlbumTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && albumTitleErrorMessage == nil
        }
        
        var imagePicker = ImagePickerFeature.State(maxCount: 10, mediaType: .photoBooth, autoUpload: false)
        var isLoading: Bool = false
        /// 사진 추가 버튼을 눌러 "QR 인식 / 갤러리에서 추가" 메뉴가 떠 있는지입니다. 떠 있는 동안 화면과 탭바를 어둡게 덮습니다.
        var isAddPhotoMenuPresented: Bool = false
        var isFetchingPhotos: Bool = false
        var hasNextPhotos: Bool = true
        
        var isInitialFetchingPhotos: Bool {
            return isFetchingPhotos && photos.isEmpty
        }
    }
    
    enum Action: BindableAction {
        case binding(BindingAction<State>)
        case clearData
        case onAppear
        /// QR·알림 목록처럼 이 화면을 덮은 전체 화면이 닫혀 다시 보일 때 받습니다. 이때는 onAppear가 다시 불리지 않아 메인 탭이 알립니다.
        case fullScreenCoverDismissed
        case onTapAllPhotos
        case onTapAllAlbums
        case openAppSettings
        case onTapFavorite(item: PhotoEntity)
        case toggleFavoriteResponse(photoID: Int, result: Result<Void, Error>)
        case onTapCancelAddAlbum
        case onTapConfirmAddAlbum
        case addFolderResponse(Result<Int, Error>)
        case onTapQRScan
        /// 사진 추가 버튼입니다. 누를 때마다 메뉴를 열고 닫습니다.
        case onTapAddPhoto
        case onTapAddPhotoFromQR
        case onTapAddPhotoFromGallery
        /// 메뉴 바깥의 어두운 배경을 눌렀을 때 메뉴를 닫습니다. 탭바 쪽 배경은 메인 탭이 보냅니다.
        case dismissAddPhotoMenu
        case notificationButtonTapped
        case fetchAlbums
        case fetchPhotos
        case albumsResponse(Result<[AlbumItem], Error>)
        case favoriteAlbumResponse(Result<AlbumItem, Error>)
        case photoListResponse(Result<ArchivePhotoSnapshot, Error>)
        
        case imagePicker(ImagePickerFeature.Action)
        case selectUploadAlbum(PresentationAction<SelectUploadAlbumFeature.Action>)
        
        case loadMorePhotos
        case imageTapped(PhotoEntity)
        case albumTapped(AlbumItem)
        case afterUploadNavigateToAlbumDetail(AlbumItem)
        
        /// QR로 받은 사진입니다. 갤러리처럼 앨범을 고를지 먼저 묻고, 고른 뒤에 올려 등록합니다.
        case addPhotoFromQRScanner(image: ImageUploadEntity)
        
        case processUploadImages(entities: [ImageUploadEntity], appGroupID: String?)
        case uploadSharedImagesResponse(Result<[ImageUploadEntity], Error>, appGroupID: String?)
        
        case addPhotoFromShareExtension(appGroupID: String)
        case cleanSharedImages(appGroupID: String)
        
        case delegate(DelegateAction)
        enum DelegateAction {
            case showToast(NekiToastItem)
            case requestQRScan
            case requestGallery
            case requestNotificationList
        }
    }
    
    @Dependency(\.archiveClient) var archiveClient
    @Dependency(\.imageUploadClient) var imageUploadClient
    @Dependency(\.sharedImageClient) var sharedImageClient
    @Dependency(\.analyticsClient) var analyticsClient
    
    var body: some ReducerOf<Self> {
        BindingReducer()
        
        Scope(state: \.imagePicker, action: \.imagePicker) { ImagePickerFeature() }
        
        Reduce { (state: inout State, action: Action) -> Effect<Action> in
            switch action {
                
            case .clearData:
                state.photos.removeAll()
                state.albums.removeAll()
                return .run { _ in try await archiveClient.clearCache() }
                
            case .onAppear:
                return .merge(
                    .run { _ in await analyticsClient.logEvent(ArchiveAnalyticsEvent.archivingView) },
                    .send(.fetchAlbums),
                    .send(.fetchPhotos)
                )
                
            case .fullScreenCoverDismissed:
                return .run { _ in await analyticsClient.logEvent(ArchiveAnalyticsEvent.archivingView) }
                
            case let .onTapFavorite(item):
                let newStatus = !item.isFavorite
                state.photos[id: item.id]?.isFavorite = newStatus
                return .run { [id = item.id, isFavorite = newStatus] send in
                    do {
                        try await archiveClient.toggleFavorite(photoID: id, request: isFavorite)
                        await send(.toggleFavoriteResponse(photoID: id, result: .success(())))
                    } catch {
                        await send(.toggleFavoriteResponse(photoID: id, result: .failure(error)))
                    }
                }
                
            case .toggleFavoriteResponse(_, .success):
                return .merge(.send(.fetchAlbums), .send(.fetchPhotos))
                
            case let .toggleFavoriteResponse(photoID, .failure(error)):
                state.photos[id: photoID]?.isFavorite.toggle()
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem("즐겨찾기 변경에 실패했어요", style: .error))))
                
            case .onTapCancelAddAlbum:
                state.newAlbumTitle = ""
                state.albumTitleErrorMessage = nil
                return .none
                
            case .onTapConfirmAddAlbum:
                guard state.isConfirmButtonEnabled else { return .none }
                let title = state.newAlbumTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                state.newAlbumTitle = ""
                state.albumTitleErrorMessage = nil
                return .run { send in
                    await send(.addFolderResponse(Result { try await archiveClient.addFolder(name: title) }))
                }
                
            case .addFolderResponse(.success):
                return .merge(
                    .run { _ in await analyticsClient.logEvent(ArchiveAnalyticsEvent.albumCreate) },
                    .run { send in
                        await send(.delegate(.showToast(NekiToastItem("새로운 앨범을 추가했어요", style: .success))))
                        await send(.fetchAlbums)
                    }
                )
                
            case let .addFolderResponse(.failure(error)):
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem("앨범을 만들지 못했어요", style: .error))))
                
            case .onTapQRScan: return .send(.delegate(.requestQRScan))
                
            case .onTapAddPhoto:
                // 버튼이 툴팁을 닫는 층보다 위에 있어, 떠 있던 툴팁은 여기서 함께 닫습니다.
                state.$showTooltip.withLock { $0 = false }
                state.isAddPhotoMenuPresented.toggle()
                return .none
                
            case .onTapAddPhotoFromQR:
                state.isAddPhotoMenuPresented = false
                return .send(.delegate(.requestQRScan))
                
            case .onTapAddPhotoFromGallery:
                state.isAddPhotoMenuPresented = false
                return .send(.delegate(.requestGallery))
                
            case .dismissAddPhotoMenu:
                state.isAddPhotoMenuPresented = false
                return .none

            case .notificationButtonTapped:
                return .send(.delegate(.requestNotificationList))
                
            case .fetchAlbums:
                return .merge(
                    .run { send in
                        do {
                            let entity = try await archiveClient.getFavoriteAlbumInfo()
                            let favoriteAlbum = AlbumItem(id: -1, title: "즐겨찾기", count: entity.totalCount, coverImageURL: URL(string: entity.latestImageURL), isFavorite: true)
                            await send(.favoriteAlbumResponse(.success(favoriteAlbum)))
                        } catch {
                            await send(.favoriteAlbumResponse(.failure(error)))
                        }
                    },
                    .run { send in
                        await send(.albumsResponse(Result {
                            let entities = try await archiveClient.getAlbumList()
                            return entities.map { AlbumItem(id: $0.id, title: $0.name, count: $0.photoCount, coverImageURL: URL(string: $0.coverImageURLString), isFavorite: false) }
                        }))
                    }
                )
                
            case let .favoriteAlbumResponse(.success(album)):
                state.albums.removeAll(where: { $0.isFavorite })
                state.albums.insert(album, at: 0)
                return .none
                
            case let .favoriteAlbumResponse(.failure(error)):
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem("즐겨찾기 앨범을 불러오지 못했어요", style: .error))))
                
            case let .albumsResponse(.success(fetchedAlbums)):
                let favorite = state.albums.first(where: { $0.isFavorite })
                var newAlbums: [AlbumItem] = []
                if let fav = favorite { newAlbums.append(fav) }
                newAlbums.append(contentsOf: fetchedAlbums)
                state.albums = IdentifiedArray(uniqueElements: newAlbums)
                return .none
                
            case let .albumsResponse(.failure(error)):
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem("앨범을 불러오지 못했어요", style: .error))))
                
            case .fetchPhotos:
                // 받는 중이어도 앞 요청을 취소하고 새로 받습니다. 사진을 저장하거나 홈이 가려지면 앞 요청이 취소되므로, 건너뛰면 목록이 비거나 로딩이 끝나지 않습니다.
                state.isFetchingPhotos = true
                return .merge(
                    // `cancelInFlight`만으로는 이미 돌아온 앞 요청의 실패가 새 요청의 로딩을 끌 수 있어, 여기서 바로 취소합니다.
                    .cancel(id: CancelID.photoListRequest),
                    .run { send in
                        await send(.photoListResponse(Result {
                            try await archiveClient.refreshPhotos(.all, nil, nil)
                        }))
                    }
                    .cancellable(id: CancelID.photoListRequest, cancelInFlight: true)
                )
                
            case let .photoListResponse(.success(snapshot)):
                state.isFetchingPhotos = false
                state.hasNextPhotos = snapshot.hasNext
                state.photos = IdentifiedArray(uniqueElements: snapshot.photos)
                return .none
                
            case let .photoListResponse(.failure(error)):
                state.isFetchingPhotos = false
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem("사진을 불러오지 못했어요", style: .error))))
                
            case .loadMorePhotos:
                guard state.isFetchingPhotos == false, state.hasNextPhotos else { return .none }
                state.isFetchingPhotos = true
                return .run { send in
                    await send(.photoListResponse(Result {
                        try await archiveClient.fetchNextPhotos(.all, nil, nil)
                    }))
                }
                
            case let .imagePicker(.delegate(.imagesConverted(entities))):
                return .send(.processUploadImages(entities: entities, appGroupID: nil))
                
            case let .processUploadImages(entities, appGroupID):
                state.isLoading = false
                guard !entities.isEmpty else { return .none }
                state.selectUploadAlbum = SelectUploadAlbumFeature.State(source: .images(entities, uploadMethod: .direct), appGroupID: appGroupID)
                return .none
                
            case let .addPhotoFromShareExtension(appGroupID):
                state.isLoading = true
                return .run { send in
                    do {
                        let entities = try await sharedImageClient.fetchSharedImages(appGroupID: appGroupID)
                        guard !entities.isEmpty else {
                            await send(.delegate(.showToast(NekiToastItem("가져올 수 있는 이미지가 없어요.", style: .error))))
                            await send(.uploadSharedImagesResponse(.failure(UploadError.uploadFailed), appGroupID: appGroupID))
                            return
                        }
                        await send(.cleanSharedImages(appGroupID: appGroupID))
                        await send(.uploadSharedImagesResponse(.success(entities), appGroupID: appGroupID))
                    } catch {
                        await send(.cleanSharedImages(appGroupID: appGroupID))
                        await send(.uploadSharedImagesResponse(.failure(error), appGroupID: appGroupID))
                    }
                }
                
            case let .selectUploadAlbum(.presented(.delegate(.uploadDidSuccess(album)))):
                state.selectUploadAlbum = nil
                if let album {
                    return .run { send in
                        await send(.delegate(.showToast(NekiToastItem("이미지를 추가했어요", style: .success))))
                        await send(.fetchPhotos)
                        await send(.fetchAlbums)
                        try? await Task.sleep(for: .milliseconds(400))
                        await send(.afterUploadNavigateToAlbumDetail(album))
                    }
                }
                return .run { send in
                    await send(.delegate(.showToast(NekiToastItem("이미지를 추가했어요", style: .success))))
                    await send(.fetchPhotos)
                    await send(.fetchAlbums)
                }
                
            case let .selectUploadAlbum(.presented(.delegate(.uploadDidFail(error)))):
                state.selectUploadAlbum = nil
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem("업로드에 실패했어요", style: .error))))
                
            case let .addPhotoFromQRScanner(image):
                state.selectUploadAlbum = SelectUploadAlbumFeature.State(source: .images([image], uploadMethod: .qr))
                return .none
                
            case let .cleanSharedImages(appGroupID):
                return .run { send in
                    try? await sharedImageClient.clearSharedImages(appGroupID: appGroupID)
                }
                
            case let .uploadSharedImagesResponse(.success(entities), appGroupID):
                return .send(.processUploadImages(entities: entities, appGroupID: appGroupID))
                
            case .uploadSharedImagesResponse(.failure, _):
                state.isLoading = false
                return .send(.delegate(.showToast(NekiToastItem("업로드에 실패했어요", style: .error))))
                
            case .binding(\.newAlbumTitle):
                let inputTitle = state.newAlbumTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                state.albumTitleErrorMessage = state.albums.contains(where: { $0.title == inputTitle }) ? "이미 사용 중인 앨범명이에요." : nil
                return .none
                
            default:
                return .none
            }
        }
        .ifLet(\.$selectUploadAlbum, action: \.selectUploadAlbum) {
            SelectUploadAlbumFeature()
        }
    }
}
