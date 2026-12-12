//
//  CollaborationStatus.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

/// 콜라보의 진행 상태입니다. 서버가 오늘 날짜를 기준으로 정해 내려줍니다.
enum CollaborationStatus: Hashable, Sendable, CaseIterable {
    /// 진행 중입니다. 종료일을 모르는 콜라보도 한동안 여기에 들어갑니다.
    case ongoing
    /// 오픈 예정입니다. 시작일이 내일 이후입니다.
    case upcoming
    /// 종료됐습니다. 종료일이 지났습니다.
    case ended
}
