//
//  CollaborationImage.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI
import Kingfisher
import os

/// 콜라보 대표 이미지입니다. 주어진 틀을 가득 채우고, 넘치는 부분은 가운데를 남기고 잘라 냅니다.
///
/// 이미지가 없거나 받는 동안에는 옅은 회색 바탕만 보입니다.
struct CollaborationImage: View {
    @Environment(\.displayScale) private var displayScale
    @State private var displaySize = CGSize(width: 162, height: 216)

    let url: URL?

    /// 틀을 채우려면 이미지의 짧은 쪽이 틀보다 커야 해서, 비율이 다른 이미지도 흐려지지 않게 긴 쪽 기준보다 넉넉히 줄입니다.
    private var imageProcessor: DownsamplingImageProcessor {
        let side = max(displaySize.width, displaySize.height) * displayScale * Constants.downsamplingMargin
        return DownsamplingImageProcessor(size: CGSize(width: side, height: side))
    }

    var body: some View {
        Color.gray50
            .overlay {
                KFImage(url)
                    .setProcessor(imageProcessor)
                    .cacheOriginalImage()
                    .resizable()
                    .fade(duration: 0.25)
                    .retry(maxCount: 3, interval: .seconds(5))
                    .onFailure { error in
                        Logger.presentation.error("콜라보 이미지 로드 실패: \(error)")
                    }
                    .cancelOnDisappear(true)
                    .scaledToFill()
            }
            .clipped()
            .onGeometryChange(for: CGSize.self, of: \.size) { size in
                guard size.width > .zero, size.height > .zero else { return }
                guard abs(displaySize.width - size.width) > 1 || abs(displaySize.height - size.height) > 1 else { return }
                displaySize = size
            }
    }
}

private extension CollaborationImage {
    enum Constants {
        static let downsamplingMargin: CGFloat = 4.0 / 3.0
    }
}
