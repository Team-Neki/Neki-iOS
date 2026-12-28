//
//  CollaborationCoordinator.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation
import ComposableArchitecture

@Reducer
struct CollaborationCoordinator {

    @ObservableState
    struct State {
        var root = CollaborationHomeFeature.State()
    }

    enum Action {
        case root(CollaborationHomeFeature.Action)
        case delegate(Delegate)

        // 상위 코디네이터(MainTab)로 보낼 신호
        enum Delegate {
            case requestNotificationList
        }
    }

    var body: some ReducerOf<Self> {
        Scope(state: \.root, action: \.root) {
            CollaborationHomeFeature()
        }

        Reduce { (state: inout State, action: Action) -> Effect<Action> in
            switch action {
            case .root(.delegate(.requestNotificationList)):
                return .send(.delegate(.requestNotificationList))

            default:
                return .none
            }
        }
    }
}
