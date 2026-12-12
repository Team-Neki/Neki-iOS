//
//  FetchCollaborationFilterDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 콜라보 목록에서 고를 수 있는 필터 칩 조회
///
/// 목록 조회와 같은 조건을 보내지만 페이지는 받지 않아 요청 타입을 따로 둡니다.
enum FetchCollaborationFilterDTO {
    struct Request: Encodable {
        /// 조회 조건입니다. 조건이 없어도 `{}`로 담아야 합니다.
        let filterGroup: CollaborationFilterGroupDTO
    }
}
