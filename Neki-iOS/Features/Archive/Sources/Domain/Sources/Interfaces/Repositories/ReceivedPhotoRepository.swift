//
//  ReceivedPhotoRepository.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

protocol ReceivedPhotoRepository: Sendable {
    /// 공유 링크의 토큰으로 사진을 받습니다. 더 볼 수 없는 링크면 `ReceivedPhotoError.linkUnavailable`을 던집니다.
    func fetchPhoto(token: String) async throws -> ReceivedPhoto
}
