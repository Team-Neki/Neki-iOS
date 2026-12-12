//
//  CollaborationDetail.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 콜라보 상세입니다.
struct CollaborationDetail: Equatable, Sendable {
    /// 목록에서도 쓰는 기본 정보입니다. 대표 이미지는 `imageURLs`의 첫 장과 같습니다.
    let collaboration: Collaboration
    /// 넘겨 볼 이미지 전부입니다. 서버는 1장 이상을 내려줍니다.
    let imageURLs: [URL]
    /// 본문입니다. 없을 수 있습니다.
    let description: String?
    /// 브랜드가 올린 원문 링크입니다. 없을 수 있습니다.
    let sourceURL: URL?
    /// 원문이 올라온 곳입니다. 서버가 알려 주지 않으면 없습니다.
    let sourceType: CollaborationSourceType?
}

/// 콜라보 원문이 올라온 곳입니다.
enum CollaborationSourceType: Equatable, Sendable {
    case web
    case instagram
}

enum CollaborationError: Error, Equatable, Sendable {
    /// 없거나 더는 볼 수 없는 콜라보입니다.
    case notFound
}
