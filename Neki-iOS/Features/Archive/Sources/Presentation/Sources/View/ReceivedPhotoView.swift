//
//  ReceivedPhotoView.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import ComposableArchitecture
import SwiftUI

struct ReceivedPhotoView: View {
    private enum Constants {
        /// 사진은 이 크기 안에 원본 비율대로 맞춥니다.
        static let maxPhotoSize = CGSize(width: 260, height: 390)
        static let backPhotoAngle: Angle = .degrees(-6.01)
        static let backPhotoDimming: Double = 0.12
        static let photoTextSpacing: CGFloat = 20
        /// 사진과 글자를 가운데보다 조금 위에 둡니다.
        static let contentBottomInset: CGFloat = 14
        static let saveIconSize: CGFloat = 24
        /// 공용 토스트가 바닥에서 떨어진 거리입니다.
        static let toastBottomPadding: CGFloat = 26
    }

    @Bindable var store: StoreOf<ReceivedPhotoFeature>

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: Constants.photoTextSpacing) {
                photoCard
                expirationText
            }
            .padding(.bottom, Constants.contentBottomInset)
            .frame(maxHeight: .infinity)

            saveButton
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background(.white)
        .fullScreenCover(item: $store.scope(state: \.$selectUploadAlbum, action: \.selectUploadAlbum)) { store in
            SelectUploadAlbumView(store: store)
                .presentationBackground(.clear)
        }
        // 사진을 업로드할 때처럼 팝업이 아래에서 올라오지 않고 제자리에 바로 뜨게 합니다.
        .transaction(value: store.selectUploadAlbum == nil) { $0.disablesAnimations = true }
        // 토스트가 저장 버튼을 반만 덮지 않고 버튼 자리에 겹치도록, 바닥에서 떨어진 만큼 내립니다.
        .padding(.bottom, Constants.toastBottomPadding)
        .nekiToast(item: $store.toast)
        .padding(.bottom, -Constants.toastBottomPadding)
        .nekiToolbar {
            NekiToolBar.back { store.send(.backButtonTapped) }
        } center: {
            NekiToolBar.textCenter("공유받은 사진")
        }
    }
}


// MARK: - Subviews

private extension ReceivedPhotoView {
    /// 같은 사진을 어둡게 기울여 뒤에 한 장 더 깝니다.
    var photoCard: some View {
        photo
            .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
            .background {
                photo
                    .overlay(.black.opacity(Constants.backPhotoDimming))
                    .rotationEffect(Constants.backPhotoAngle)
            }
            .frame(maxWidth: photoSize.width, maxHeight: photoSize.height)
    }

    var photo: some View {
        Image(uiImage: store.image)
            .resizable()
            .scaledToFit()
    }

    var photoSize: CGSize {
        let imageSize = store.image.size
        let scale = min(
            Constants.maxPhotoSize.width / imageSize.width,
            Constants.maxPhotoSize.height / imageSize.height
        )
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    @ViewBuilder
    var expirationText: some View {
        if let date = store.expirationDateText {
            HStack(spacing: 0) {
                Text(date).nekiFont(.body14Medium)
                Text("까지 볼 수 있어요.").nekiFont(.body14Regular)
            }
            .foregroundStyle(.gray500)
        }
    }

    var saveButton: some View {
        Button {
            store.send(.saveButtonTapped)
        } label: {
            HStack(spacing: 4) {
                Image(.iconDownloadFill)
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: Constants.saveIconSize, height: Constants.saveIconSize)
                Text(store.isSaved ? "저장 완료" : "사진 저장하기")
            }
            .foregroundStyle(store.isSaved ? .gray300 : .gray900)
        }
        .buttonStyle(.nekiCTA(.secondary))
        .disabled(store.isSaved)
        // 넓은 화면에서는 버튼이 토스트보다 넓어, 토스트가 떠 있는 동안 양끝이 비치지 않게 가립니다.
        .opacity(store.toast == nil ? 1 : 0)
    }
}
