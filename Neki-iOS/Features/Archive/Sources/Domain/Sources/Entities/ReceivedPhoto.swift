//
//  ReceivedPhoto.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import Foundation

/// 공유 링크로 받은 사진입니다.
struct ReceivedPhoto: Equatable, Sendable {
    /// 공유한 사람이 올린 원본 그대로의 사진 데이터입니다.
    let imageData: Data
    /// 공유 링크가 만료되는 시각입니다. 서버가 알려 주지 않으면 없습니다.
    let expiresAt: Date?
}

enum ReceivedPhotoError: Error, Equatable, Sendable {
    /// 링크가 만료됐거나, 사진이 삭제됐거나, 공유한 사람이 탈퇴했습니다.
    case linkUnavailable
}
