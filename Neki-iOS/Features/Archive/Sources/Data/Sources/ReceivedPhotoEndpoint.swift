//
//  ReceivedPhotoEndpoint.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import Foundation
import UniformTypeIdentifiers

/// 공유 링크의 토큰으로 사진 원본을 받습니다. 로그인하지 않아도 받을 수 있습니다.
struct ReceivedPhotoEndpoint: Endpoint {
    let token: String

    var path: String { "media/shares/\(token)" }
    var method: HTTPMethodType { .get }
    var contentType: HTTPContentType { .json }
    var body: (any Encodable)? { nil }
    var authorizationType: AuthorizationType { .none }
    /// 주소의 토큰만 있으면 로그인 없이 사진을 볼 수 있어, 토큰을 로그에 남기지 않습니다.
    var networkLogPolicy: NetworkLogPolicy { .metadataOnlyHidingLastPath }
    /// 만료·삭제된 링크는 본문이 JSON입니다. 함께 받아야 상태 코드로 구분할 수 있습니다.
    var responseConstraint: HTTPResponseConstraint? {
        HTTPResponseConstraint(allowedContentTypes: [.jpeg, .png, .webP, .json])
    }
}

/// 공유 링크의 토큰으로 사진을 내 보관함에 저장합니다. 사진을 다시 올리지 않습니다.
struct SaveReceivedPhotoEndpoint: Endpoint {
    let request: SaveReceivedPhotoRequestDTO

    var path: String { "photos/shared" }
    var method: HTTPMethodType { .post }
    var contentType: HTTPContentType { .json }
    var body: (any Encodable)? { request }
    var authorizationType: AuthorizationType { .bearer }
    /// 본문의 토큰만 있으면 로그인 없이 사진을 볼 수 있어, 본문을 로그에 남기지 않습니다.
    var networkLogPolicy: NetworkLogPolicy { .metadataOnly }
}
