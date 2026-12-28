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
        var path = StackState<Path.State>()
    }

    enum Action {
        case root(CollaborationHomeFeature.Action)
        case path(StackActionOf<Path>)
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

            // MARK: - 전체보기

            case .root(.delegate(.requestAllCollaborations)):
                // 전체보기 화면을 만들면 여기서 `path`에 쌓습니다. 홈에서 고른 브랜드가 함께 넘어옵니다.
                return .none

            // MARK: - 상세

            case .root(.delegate(.requestDetail)):
                // 상세 화면을 만들면 여기서 `path`에 쌓습니다. 누른 콜라보가 함께 넘어옵니다.
                return .none

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
    }
}

extension CollaborationCoordinator {
    /// 콜라보 탭 첫 화면 위로 쌓이는 화면입니다.
    @Reducer
    enum Path {
        /// 전체보기 화면입니다.
        case list(CollaborationListFeature)

        /// 상세 화면입니다.
        case detail(CollaborationDetailFeature)
    }
}
