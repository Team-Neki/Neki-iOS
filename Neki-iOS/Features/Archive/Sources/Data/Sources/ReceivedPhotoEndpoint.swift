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
    var networkLogPolicy: NetworkLogPolicy { .metadataOnly }
    /// 만료·삭제된 링크는 본문이 JSON입니다. 함께 받아야 상태 코드로 구분할 수 있습니다.
    var responseConstraint: HTTPResponseConstraint? {
        HTTPResponseConstraint(allowedContentTypes: [.jpeg, .png, .webP, .json])
    }
}
