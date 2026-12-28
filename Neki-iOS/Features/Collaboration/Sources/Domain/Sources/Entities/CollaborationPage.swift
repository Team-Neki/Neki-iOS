//
//  CollaborationPage.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

/// 콜라보 목록 한 페이지입니다.
struct CollaborationPage: Equatable, Sendable {
    /// 서버가 정한 순서 그대로의 콜라보입니다.
    let collaborations: [Collaboration]
    let hasNext: Bool
}

/// 콜라보 목록의 페이지 규격입니다.
enum CollaborationPaging {
    /// 첫 페이지 번호입니다.
    static let firstPage: Int = 0
    /// 한 번에 받을 콜라보 수입니다. 서버가 받는 범위는 1~100입니다.
    static let size: Int = 20
}
