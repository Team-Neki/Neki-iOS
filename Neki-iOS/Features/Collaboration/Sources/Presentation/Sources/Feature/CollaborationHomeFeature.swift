//
//  CollaborationHomeFeature.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import ComposableArchitecture

/// 콜라보 탭의 첫 화면입니다.
@Reducer
struct CollaborationHomeFeature {
    @ObservableState
    struct State: Equatable {}

    enum Action {
        case notificationButtonTapped

        case delegate(Delegate)
        enum Delegate {
            case requestNotificationList
        }
    }

    var body: some ReducerOf<Self> {
        Reduce { (state: inout State, action: Action) -> Effect<Action> in
            switch action {
            case .notificationButtonTapped:
                return .send(.delegate(.requestNotificationList))

            case .delegate:
                return .none
            }
        }
    }
}
