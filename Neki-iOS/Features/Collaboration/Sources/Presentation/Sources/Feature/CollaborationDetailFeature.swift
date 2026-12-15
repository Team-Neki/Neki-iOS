//
//  CollaborationDetailFeature.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import ComposableArchitecture

/// 콜라보 상세 화면입니다. 아직 자리만 잡아 둔 빈 화면입니다.
@Reducer
struct CollaborationDetailFeature {
    @ObservableState
    struct State: Equatable {}

    enum Action {}

    var body: some ReducerOf<Self> {
        EmptyReducer()
    }
}
