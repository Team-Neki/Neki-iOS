//
//  CollaborationCoordinatorView.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI
import ComposableArchitecture

struct CollaborationCoordinatorView: View {
    let store: StoreOf<CollaborationCoordinator>

    var body: some View {
        NavigationStack {
            CollaborationHomeView(store: store.scope(state: \.root, action: \.root))
                .navigationBarBackButtonHidden(true)
        }
    }
}
