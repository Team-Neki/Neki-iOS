//
//  CollaborationHomeView.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI
import ComposableArchitecture

struct CollaborationHomeView: View {
    let store: StoreOf<CollaborationHomeFeature>

    var body: some View {
        Color.white
            .nekiToolbar(
                left: { NekiToolBar.textLeft("콜라보") },
                right: { NekiToolBar.items {
                    Button {
                        store.send(.notificationButtonTapped)
                    } label: {
                        Image(.iconBellFill)
                    }
                } }
            )
    }
}

#Preview {
    NavigationStack {
        CollaborationHomeView(store: .init(initialState: CollaborationHomeFeature.State(), reducer: { CollaborationHomeFeature() }))
    }
}
