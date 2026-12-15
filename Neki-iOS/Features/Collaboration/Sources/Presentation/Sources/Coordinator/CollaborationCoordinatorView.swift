//
//  CollaborationCoordinatorView.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI
import ComposableArchitecture

struct CollaborationCoordinatorView: View {
    @Bindable var store: StoreOf<CollaborationCoordinator>

    var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            CollaborationHomeView(store: store.scope(state: \.root, action: \.root))
                .navigationBarBackButtonHidden(true)
        } destination: { store in
            switch store.case {
            // MARK: - 전체보기

            case .list(let store):
                CollaborationListView(store: store)
                    .navigationBarBackButtonHidden(true)

            // MARK: - 상세

            case .detail(let store):
                CollaborationDetailView(store: store)
                    .navigationBarBackButtonHidden(true)
            }
        }
    }
}
