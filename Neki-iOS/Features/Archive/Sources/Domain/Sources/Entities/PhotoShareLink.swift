//
//  PhotoShareLink.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import Foundation

/// 사진 한 장을 다른 사람에게 보여 주는 공유 링크입니다.
struct PhotoShareLink: Equatable, Sendable {
    /// 받은 사람이 여는 웹페이지 주소입니다.
    let url: URL
    /// 메시지에 썸네일로 보여 줄 사진 주소입니다. 로그인하지 않아도 열립니다.
    let thumbnailURL: URL
}
