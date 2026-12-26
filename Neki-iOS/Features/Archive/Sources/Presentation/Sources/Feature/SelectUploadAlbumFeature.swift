//
//  SelectUploadAlbumFeature.swift
//  Neki-iOS
//

import ComposableArchitecture
import SwiftUI

@Reducer
struct SelectUploadAlbumFeature {
    
    enum ViewMode: Equatable {
        case prompt
        case albumList
    }
    
    /// 앨범을 고른 뒤 보관함에 넣을 사진입니다.
    enum Source {
        /// 서버에 올려 등록할 사진과 등록 방식입니다. 등록 방식은 사진 업로드 이벤트의 방식 값에도 씁니다.
        /// QR로 가져온 사진은 `.qr`, 갤러리·공유에서 고른 사진은 `.direct`입니다.
        case images([ImageUploadEntity], uploadMethod: PhotoUploadMethod)
        /// 공유 링크로 받은 사진입니다. 이미 서버에 있어 올리지 않고 링크의 토큰만 보냅니다.
        case receivedPhoto(token: String)
        
        var photoCount: Int {
            switch self {
            case let .images(images, _): images.count
            case .receivedPhoto: 1
            }
        }
    }
    
    @ObservableState
    struct State {
        let source: Source
        var viewMode: ViewMode
        var isLoading: Bool
        var appGroupID: String?
        
        var albumSelection: AlbumSelectionFeature.State?
        
        init(source: Source, appGroupID: String? = nil, viewMode: ViewMode = .prompt, isLoading: Bool = false) {
            self.source = source
            self.viewMode = viewMode
            self.isLoading = isLoading
            self.appGroupID = appGroupID
        }
        
        /// 방금 넣은 사진까지 장수에 더한 앨범입니다. 앨범을 고르지 않았으면 없습니다.
        ///
        /// 장수가 0인 채로 앨범 화면을 열면, 사진을 다 받기 전에 등록된 사진이 없다는 안내가 먼저 보입니다.
        func uploadedAlbum(id: Int?) -> AlbumItem? {
            guard let id, let album = albumSelection?.albums[id: id] else { return nil }
            return AlbumItem(
                id: album.id,
                title: album.title,
                count: album.count + source.photoCount,
                coverImageURL: album.coverImageURL,
                isFavorite: album.isFavorite
            )
        }
    }
    
    enum Action: BindableAction {
        case binding(BindingAction<State>)
        case tapUploadWithoutAlbum
        case tapSelectAlbumAndUpload
        case tapDimmedBackground
        
        case executeUpload(albumId: Int?)
        case uploadResponse(Result<Int?, Error>)
        
        case albumSelection(AlbumSelectionFeature.Action)
        
        case delegate(DelegateAction)
        enum DelegateAction {
            /// 고른 앨범에 넣었으면 그 앨범을 함께 넘깁니다. 앨범 없이 올렸으면 없습니다.
            case uploadDidSuccess(album: AlbumItem?)
            case uploadDidFail(Error)
        }
    }
    
    @Dependency(\.archiveClient) var archiveClient
    @Dependency(\.imageUploadClient) var imageUploadClient
    @Dependency(\.sharedImageClient) var sharedImageClient
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.analyticsClient) var analyticsClient
    
    var body: some ReducerOf<Self> {
        BindingReducer()
        
        Reduce { state, action in
            switch action {
            case .tapDimmedBackground: return .run { [appGroupID = state.appGroupID] _ in
                if let appGroupID {
                    try? await sharedImageClient.clearSharedImages(appGroupID)
                }
                await self.dismiss()
            }
                
            case .tapUploadWithoutAlbum:
                state.isLoading = true
                return .send(.executeUpload(albumId: nil))
                
            case .tapSelectAlbumAndUpload:
                state.viewMode = .albumList
                state.albumSelection = AlbumSelectionFeature.State(
                    photoIDs: [],
                    uploadCount: state.source.photoCount,
                    selectionPurpose: .upload,
                    currentAlbumId: nil
                )
                return .none
                
            case let .albumSelection(.delegate(.didSelectForUpload(albumId))):
                state.isLoading = true
                return .send(.executeUpload(albumId: albumId))
                
            case .albumSelection(.delegate(.didTapCancel)):
                state.viewMode = .prompt
                state.albumSelection = nil
                return .none
                
            case let .executeUpload(albumId):
                return .run { [source = state.source] send in
                    await send(.uploadResponse(
                        Result {
                            switch source {
                            case let .images(images, uploadMethod):
                                let mediaIds = try await imageUploadClient.upload(images, .photoBooth)
                                let uploads = mediaIds.map { (mediaID: $0, memo: String?.none, uploadMethod: uploadMethod) }
                                try await archiveClient.registerPhotos(folderId: albumId, uploads: uploads, favorite: false)
                                
                            case let .receivedPhoto(token):
                                try await archiveClient.saveReceivedPhoto(token: token, folderId: albumId)
                            }
                            return albumId
                        }
                    ))
                }
                
            case let .uploadResponse(.success(albumId)):
                state.isLoading = false
                let album = state.uploadedAlbum(id: albumId)
                // 사진 업로드 이벤트의 방식 값에 공유받은 사진이 없어, 직접 올린 사진만 남깁니다.
                guard case let .images(images, uploadMethod) = state.source else {
                    return .send(.delegate(.uploadDidSuccess(album: album)))
                }
                return .merge(
                    .run { _ in await analyticsClient.logEvent(ArchiveAnalyticsEvent.photoUpload(method: uploadMethod, count: images.count)) },
                    .send(.delegate(.uploadDidSuccess(album: album)))
                )
                
            case let .uploadResponse(.failure(error)):
                state.isLoading = false
                return .send(.delegate(.uploadDidFail(error)))
                
            case .binding, .albumSelection:
                return .none
                
            default: return .none
            }
        }
        .ifLet(\.albumSelection, action: \.albumSelection) {
            AlbumSelectionFeature()
        }
    }
}
