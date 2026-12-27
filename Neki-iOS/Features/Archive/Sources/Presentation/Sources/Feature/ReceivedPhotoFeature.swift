//
//  ReceivedPhotoFeature.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import ComposableArchitecture
import UIKit

/// 공유 링크로 받은 사진을 보여 주고, 사진을 업로드할 때처럼 앨범을 고르게 한 뒤 보관함에 저장합니다.
@Reducer
struct ReceivedPhotoFeature {
    @ObservableState
    struct State {
        let token: String
        let image: UIImage
        let expiresAt: Date?
        /// 앨범 없이 저장을 마쳤는지입니다. 다시 저장하면 서버가 새로 고른 앨범에 담지 않고도 성공으로 답하므로, 한 번 저장하면 더 저장하지 못하게 합니다.
        var isSaved: Bool = false
        /// 앨범 없이 저장할지, 앨범을 골라 저장할지 묻는 팝업입니다.
        @Presents var selectUploadAlbum: SelectUploadAlbumFeature.State?
        var toast: NekiToastItem?

        /// "26.10.23"처럼 사진을 볼 수 있는 마지막 날짜입니다. 만료 시각을 모르면 없습니다.
        var expirationDateText: String? { expiresAt?.kstDay.shortYearMonthDayText }

        /// 사진 데이터를 이미지로 읽지 못하면 만들지 않습니다.
        init?(token: String, photo: ReceivedPhoto) {
            guard let image = UIImage(data: photo.imageData) else { return nil }
            self.token = token
            self.image = image
            expiresAt = photo.expiresAt
        }
    }

    enum Action: BindableAction {
        case binding(BindingAction<State>)

        // View Actions
        case backButtonTapped
        case saveButtonTapped

        // Child Actions
        case selectUploadAlbum(PresentationAction<SelectUploadAlbumFeature.Action>)

        case delegate(Delegate)
        enum Delegate {
            /// 보관함에 저장했습니다. 고른 앨범에 저장했으면 그 앨범을 함께 넘깁니다.
            case didSavePhoto(album: AlbumItem?)
            /// 사진을 보는 사이 링크가 만료됐거나 사진이 삭제돼 저장할 수 없습니다.
            case linkUnavailable
        }
    }

    @Dependency(\.dismiss) private var dismiss

    var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .backButtonTapped:
                return .run { _ in await dismiss() }

            case .saveButtonTapped:
                state.selectUploadAlbum = SelectUploadAlbumFeature.State(source: .receivedPhoto(token: state.token))
                return .none

            case let .selectUploadAlbum(.presented(.delegate(.uploadDidSuccess(album)))):
                // 앨범에 저장했으면 메인 탭이 그 앨범을 열면서 팝업과 이 화면을 한꺼번에 닫습니다.
                if let album { return .send(.delegate(.didSavePhoto(album: album))) }
                state.selectUploadAlbum = nil
                state.isSaved = true
                state.toast = NekiToastItem("사진을 저장했어요.", style: .success)
                return .send(.delegate(.didSavePhoto(album: nil)))

            case .selectUploadAlbum(.presented(.delegate(.uploadDidFail(ReceivedPhotoError.linkUnavailable)))):
                state.selectUploadAlbum = nil
                return .send(.delegate(.linkUnavailable))

            case let .selectUploadAlbum(.presented(.delegate(.uploadDidFail(error)))):
                state.selectUploadAlbum = nil
                guard ArchiveErrorFeedback.shouldPresent(for: error) else { return .none }
                state.toast = NekiToastItem("저장하지 못했어요. 다시 시도해주세요.", style: .error)
                return .none

            case .binding, .selectUploadAlbum, .delegate:
                return .none
            }
        }
        .ifLet(\.$selectUploadAlbum, action: \.selectUploadAlbum) {
            SelectUploadAlbumFeature()
        }
    }
}
