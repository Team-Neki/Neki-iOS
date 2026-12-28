//
//  CollaborationEmptyView.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI

/// 보여 줄 콜라보가 없을 때 그림과 함께 띄우는 안내입니다.
struct CollaborationEmptyView: View {
    let description: String

    var body: some View {
        VStack(spacing: 16) {
            Image(.imgEmpty)

            Text(description)
                .nekiFontFillingLineHeight(.body14Medium)
                .foregroundStyle(.gray200)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    CollaborationEmptyView(description: "콜라보 소식이 없어요.")
}
