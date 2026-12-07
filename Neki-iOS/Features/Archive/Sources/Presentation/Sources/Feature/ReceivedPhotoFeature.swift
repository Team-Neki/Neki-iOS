//
//  ReceivedPhotoFeature.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import ComposableArchitecture
import UIKit

/// 공유 링크로 받은 사진을 보여 주고 갤러리에 저장합니다.
@Reducer
struct ReceivedPhotoFeature {
    @ObservableState
    struct State {
        let token: String
        let photo: ReceivedPhoto
        let image: UIImage
        var isSaving: Bool = false
        var toast: NekiToastItem?

        /// "26.10.23"처럼 사진을 볼 수 있는 마지막 날짜입니다. 만료 시각을 모르면 없습니다.
        var expirationDateText: String? { photo.expiresAt?.kstDay.shortYearMonthDayText }

        /// 사진 데이터를 이미지로 읽지 못하면 만들지 않습니다.
        init?(token: String, photo: ReceivedPhoto) {
            guard let image = UIImage(data: photo.imageData) else { return nil }
            self.token = token
            self.photo = photo
            self.image = image
        }
    }

    enum Action: BindableAction {
        case binding(BindingAction<State>)

        // View Actions
        case backButtonTapped
        case saveButtonTapped

        // Internal Actions
        case saveResponse(Result<Void, Error>)
    }

    @Dependency(\.dismiss) private var dismiss
    @Dependency(\.imageDownloadClient) private var imageDownloadClient

    var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .backButtonTapped:
                return .run { _ in await dismiss() }

            case .saveButtonTapped:
                guard state.isSaving == false else { return .none }
                state.isSaving = true
                return .run { [imageData = state.photo.imageData] send in
                    await send(.saveResponse(Result { try await imageDownloadClient.saveImage(data: imageData) }))
                }

            case .saveResponse(.success):
                state.isSaving = false
                state.toast = NekiToastItem("사진을 저장했어요.", style: .success)
                return .none

            case .saveResponse(.failure):
                state.isSaving = false
                state.toast = NekiToastItem("저장하지 못했어요. 다시 시도해주세요.", style: .error)
                return .none

            case .binding:
                return .none
            }
        }
    }
}
