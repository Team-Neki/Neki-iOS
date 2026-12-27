//
//  ShareLinkDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import Foundation

public enum ShareLinkDTO {
    public struct Request: Encodable {
        let storageKey: String
    }
    
    public struct Response: Decodable {
        let token: String
        let url: URL
        
        /// 썸네일은 공유 웹페이지가 미리보기 사진으로 쓰는 주소입니다.
        ///
        /// 공유 링크에서 경로만 바꿔, 개발 서버 링크에 붙는 `env` 쿼리를 그대로 둡니다. 이 쿼리가 빠지면 운영 서버에서 사진을 찾습니다.
        func toEntity() -> PhotoShareLink? {
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.path = "/share/\(token)"
            guard let thumbnailURL = components?.url else { return nil }
            return PhotoShareLink(url: url, thumbnailURL: thumbnailURL)
        }
    }
}
