//
//  ArchivePhotoDetailFeature.swift
//  Neki-iOS
//
//  Created by OneTen on 1/14/26.
//

import SwiftUI
import ComposableArchitecture

@Reducer
struct ArchivePhotoDetailFeature {
    enum Constants {
        /// 인스타그램이 설치되어 있지 않을 때 보내는 인스타그램 App Store 페이지입니다.
        static let instagramAppStoreURL = URL(string: "https://apps.apple.com/kr/app/id389801252")
        /// 공유에 실패했을 때 띄우는 문구입니다. 인스타그램·카카오톡 공유가 함께 씁니다.
        static let shareFailureMessage = "공유하지 못했어요. 다시 시도해 주세요"
        /// 카카오톡이 설치되어 있지 않을 때 띄우는 문구입니다.
        static let kakaoTalkNotInstalledMessage = "카카오톡을 설치한 뒤 다시 시도해 주세요"
    }
    
    @ObservableState
    struct State {
        @Presents var imageTransform: ImageTransformFeature.State?
        @Presents var albumSelection: AlbumSelectionFeature.State?
        
        var photos: IdentifiedArrayOf<PhotoEntity>
        var currentItemID: Int
        let folderId: Int?
        
        var currentItem: PhotoEntity? { photos[id: currentItemID] }
        var formattedDate: String {
            return currentItem?.createdAt.toDotFormatString() ?? ""
        }
        
        var isLoading: Bool = false
        var isMemoVisible: Bool = false
        var isMemoExpanded: Bool = false
        var isMemoEditing: Bool = false
        var editingMemoText: String = ""
        
        var showDropDownMenu: Bool = false
        /// 공유할 곳을 고르는 시트를 띄웠는지입니다.
        var isShareSheetPresented: Bool = false
    }
    
    enum Action: BindableAction {
        case binding(BindingAction<State>)
        
        case onAppear
        
        case toggleMemoVisibility
        case toggleMemoExpanded(Bool)
        case startMemoEditing
        case cancelMemoEditing
        case doneMemoEditing
        case clearAllMemoEditing
        /// 메모 저장 결과입니다. 저장에 실패하면 되돌릴 수 있게 저장 전 메모를 함께 받습니다.
        case memoUpdateResponse(photoID: Int, previousMemo: String, Result<Void, Error>)
        
        case onTapTransform
        case imageFetchResponse(Result<UIImage, Error>)
        case imageTransform(PresentationAction<ImageTransformFeature.Action>)
        
        case onTapAddToAlbum
        case albumSelection(PresentationAction<AlbumSelectionFeature.Action>)
        
        case onTapBackButton
        case onTapDownload
        case downloadImageResponse(successCount: Int)
        case onTapFavorite
        case toggleFavoriteResponse(photoID: Int, result: Result<Void, Error>)
        case onTapDelete
        case deletePhotoResponse(Result<Void, Error>)
        
        case toggleDropDownMenu
        case closeDropDownMenu
        
        case onTapShare
        /// 공유 시트에서 공유할 곳을 골랐습니다.
        case onTapShareTarget(PhotoShareTarget)
        case shareResponse(PhotoShareTarget, Result<PhotoShareResult, Error>)
        
        case delegate(Delegate)
        enum Delegate {
            case showToast(NekiToastItem)
        }
    }
    
    /// 고른 앱으로 사진을 넘긴 결과입니다.
    enum PhotoShareResult {
        /// 앱을 열어 사진을 넘겼습니다. 올리거나 보냈는지, 취소했는지는 알 수 없습니다.
        case opened
        /// 앱이 설치되어 있지 않아 넘기지 못했습니다.
        case appNotInstalled
    }
    
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.archiveClient) var archiveClient
    @Dependency(\.imageDownloadClient) var imageDownloadClient
    @Dependency(\.analyticsClient) var analyticsClient
    @Dependency(\.archiveMediaClient) var archiveMediaClient
    @Dependency(\.openURL) var openURL
    
    var body: some ReducerOf<Self> {
        BindingReducer()
        
        Reduce { state, action in
            switch action {
                
            case .onAppear:
                return .run { _ in await analyticsClient.logEvent(ArchiveAnalyticsEvent.photoDetailView) }
                
            case .onTapBackButton:
                return .run { _ in await dismiss() }
                
            case .toggleDropDownMenu:
                state.showDropDownMenu.toggle()
                return .none
                
            case .closeDropDownMenu:
                state.showDropDownMenu = false
                return .none
                
            case .toggleMemoVisibility:
                state.isMemoVisible.toggle()
                if !state.isMemoVisible { state.isMemoExpanded = false }
                return .none
                
            case let .toggleMemoExpanded(isExpanded):
                state.isMemoExpanded = isExpanded
                return .none
                
            case .startMemoEditing:
                state.isMemoEditing = true
                state.isMemoVisible = true
                state.isMemoExpanded = true
                state.editingMemoText = state.currentItem?.memo ?? ""
                return .none
                
            case .cancelMemoEditing:
                state.isMemoEditing = false
                state.isMemoExpanded = false
                return .none
                
            case .doneMemoEditing:
                let limitedText = String(state.editingMemoText.prefix(100))
                state.isMemoEditing = false
                state.isMemoExpanded = false
                guard let currentItem = state.currentItem else { return .none }
                let photoID = currentItem.id
                let createdAt = currentItem.createdAt
                // 메모가 바뀌지 않았으면 저장을 요청하지 않아, 메모 작성 이벤트도 남지 않습니다.
                let previousMemo = currentItem.memo ?? ""
                guard limitedText != previousMemo else { return .none }
                state.photos[id: photoID]?.memo = limitedText
                
                return .run { send in
                    await send(.memoUpdateResponse(photoID: photoID, previousMemo: previousMemo, Result {
                        try await archiveClient.updatePhotoMemo(
                            photoID: photoID,
                            createdAt: createdAt,
                            memo: limitedText
                        )
                    }))
                }

            case .memoUpdateResponse(_, _, .success):
                return .run { _ in await analyticsClient.logEvent(ArchiveAnalyticsEvent.photoMemoCreate) }

            case let .memoUpdateResponse(photoID, previousMemo, .failure):
                // 저장에 실패하면 화면의 메모를 저장 전 값으로 되돌려, 같은 메모로 다시 편집을 마쳐도 바뀐 것으로 보고 다시 저장합니다.
                state.photos[id: photoID]?.memo = previousMemo
                return .none
                
            case .clearAllMemoEditing:
                state.editingMemoText = ""
                return .none
                
            case .onTapTransform:
                state.showDropDownMenu = false
                guard let url = state.currentItem?.imageURL else { return .none }
                return .run { send in
                    do {
                        let imageData = try await archiveMediaClient.fetchOriginalImageData(url: url)
                        guard let image = UIImage(data: imageData) else { throw ArchivePhotoDetailError.imageDecodingFailed }
                        await send(.imageFetchResponse(.success(image)))
                    } catch {
                        await send(.imageFetchResponse(.failure(error)))
                    }
                }
                
            case let .imageFetchResponse(.success(image)):
                state.imageTransform = ImageTransformFeature.State(inputImage: image)
                return .none
                
            case .imageFetchResponse(.failure):
                return .send(.delegate(.showToast(NekiToastItem("이미지를 불러오지 못했어요", style: .error))))
                
            case .onTapAddToAlbum:
                state.showDropDownMenu = false
                state.albumSelection = AlbumSelectionFeature.State(photoIDs: [state.currentItemID], selectionPurpose: .duplicate, currentAlbumId: state.folderId)
                return .none
                
            // 🌟 에러 수정 및 단일 상세 앨범 추가 GA4 로깅 적용 부분
            case let .albumSelection(.presented(.delegate(delegateAction))):
                switch delegateAction {
                case let .didCompleteTask(message, albumCount, _): // 💡 누락되었던 albumCount 파라미터 추가!
                    state.albumSelection = nil
                    
                    return .merge(
                        .run { _ in
                            // 🌟 요구사항: 단일 정리 행동 분석 (album_add_from_detail)
                            await analyticsClient.logEvent(ArchiveAnalyticsEvent.albumAddFromDetail(albumCount: albumCount))
                        },
                        .send(.delegate(.showToast(NekiToastItem(message, style: .success))))
                    )
                    
                case .didTapCancel:
                    state.albumSelection = nil
                    return .none
                    
                case let .showToast(toastItem):
                    return .send(.delegate(.showToast(toastItem)))
                    
                case .didSelectForUpload:
                    return .none
                }
                
            case .onTapFavorite:
                guard let item = state.currentItem else { return .none }
                let newStatus = !item.isFavorite
                state.photos[id: item.id]?.isFavorite = newStatus
                return .run { [id = item.id, isFavorite = newStatus] send in
                    try? await archiveClient.toggleFavorite(photoID: id, request: isFavorite)
                }
                
            case .toggleFavoriteResponse:
                return .none
                
            case .onTapDownload:
                guard let url = state.currentItem?.imageURL else { return .none }
                state.isLoading = true
                return .run { [url = url] send in
                    let count = try await imageDownloadClient.downloadImages(urls: [url])
                    await send(.downloadImageResponse(successCount: count))
                }
                
            case let .downloadImageResponse(count):
                state.isLoading = false
                if count > 0 { return .send(.delegate(.showToast(NekiToastItem("사진을 갤러리에 다운로드했어요", style: .success)))) }
                else { return .send(.delegate(.showToast(NekiToastItem("사진 저장에 실패했어요", style: .error)))) }
                
            case .onTapDelete:
                guard let id = state.currentItem?.id else { return .none }
                return .run { send in
                    await send(.deletePhotoResponse(Result { try await archiveClient.deletePhotoList(photoIds: [id]) }))
                }
                
            case .deletePhotoResponse(.success):
                guard let deletedID = state.currentItem?.id else { return .none }
                
                let deletedIndex = state.photos.index(id: deletedID)
                state.photos.remove(id: deletedID)
                
                if state.photos.isEmpty {
                    return .run { send in
                        await send(.delegate(.showToast(NekiToastItem("사진을 삭제했어요", style: .success))))
                        await dismiss()
                    }
                }
                
                if let index = deletedIndex, index < state.photos.count {
                    state.currentItemID = state.photos[index].id
                } else if let last = state.photos.last {
                    state.currentItemID = last.id
                }
                return .send(.delegate(.showToast(NekiToastItem("사진을 삭제했어요", style: .success))))
                
            case let .deletePhotoResponse(.failure(error)):
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem("사진을 삭제하지 못했어요", style: .error))))
                
            case .onTapShare:
                state.isShareSheetPresented = true
                return .none
                
            case let .onTapShareTarget(target):
                // 시트가 닫히는 동안 한 번 더 눌려도 한 번만 공유합니다.
                guard state.isShareSheetPresented else { return .none }
                state.isShareSheetPresented = false
                
                switch target {
                case .instagramStory:
                    guard let url = state.currentItem?.imageURL else {
                        return .send(.delegate(.showToast(NekiToastItem(Constants.shareFailureMessage, style: .error))))
                    }
                    state.isLoading = true
                    
                    return .run { send in
                        // 원본을 받기 전에 확인해, 인스타그램이 없으면 기다리지 않고 바로 App Store로 보냅니다.
                        guard await archiveMediaClient.canShareInstagramStory() else {
                            await send(.shareResponse(.instagramStory, .success(.appNotInstalled)))
                            return
                        }
                        await send(.shareResponse(.instagramStory, Result {
                            let imageData = try await archiveMediaClient.fetchOriginalImageData(url: url)
                            try await archiveMediaClient.shareInstagramStory(imageData: imageData)
                            return .opened
                        }))
                    }
                    
                case .kakaoTalk:
                    guard let photo = state.currentItem, let storageKey = photo.storageKey else {
                        return .send(.delegate(.showToast(NekiToastItem(Constants.shareFailureMessage, style: .error))))
                    }
                    state.isLoading = true
                    
                    return .run { send in
                        // 링크를 발급받기 전에 확인해, 카카오톡이 없으면 보내지 못할 링크를 만들지 않습니다.
                        guard await archiveMediaClient.canShareKakaoTalk() else {
                            await send(.shareResponse(.kakaoTalk, .success(.appNotInstalled)))
                            return
                        }
                        await send(.shareResponse(.kakaoTalk, Result {
                            let link = try await archiveClient.issueShareLink(storageKey: storageKey)
                            try await archiveMediaClient.shareKakaoTalk(
                                link: link,
                                imageWidth: photo.width,
                                imageHeight: photo.height
                            )
                            return .opened
                        }))
                    }
                }
                
            case .shareResponse(_, .success(.opened)):
                state.isLoading = false
                return .none
                
            case .shareResponse(.kakaoTalk, .success(.appNotInstalled)):
                state.isLoading = false
                return .send(.delegate(.showToast(NekiToastItem(Constants.kakaoTalkNotInstalledMessage, style: .error))))
                
            case .shareResponse(.instagramStory, .success(.appNotInstalled)):
                state.isLoading = false
                guard let appStoreURL = Constants.instagramAppStoreURL else {
                    return .send(.delegate(.showToast(NekiToastItem(Constants.shareFailureMessage, style: .error))))
                }
                return .run { send in
                    guard await openURL(appStoreURL) else {
                        await send(.delegate(.showToast(NekiToastItem(Constants.shareFailureMessage, style: .error))))
                        return
                    }
                }
                
            case let .shareResponse(_, .failure(error)):
                state.isLoading = false
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                return .send(.delegate(.showToast(NekiToastItem(Constants.shareFailureMessage, style: .error))))
                
            default:
                return .none
            }
        }
        .ifLet(\.$imageTransform, action: \.imageTransform) { ImageTransformFeature() }
        .ifLet(\.$albumSelection, action: \.albumSelection) { AlbumSelectionFeature() }
    }
}

private enum ArchivePhotoDetailError: Error {
    case imageDecodingFailed
}
