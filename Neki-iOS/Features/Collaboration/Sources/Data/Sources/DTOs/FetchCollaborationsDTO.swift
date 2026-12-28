//
//  FetchCollaborationsDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 조건에 맞는 콜라보 목록 조회
enum FetchCollaborationsDTO {
    struct Request: Encodable {
        /// 조회 조건입니다. 조건이 없어도 `{}`로 담아야 합니다.
        let filterGroup: CollaborationFilterGroupDTO
        /// 0부터 시작하는 페이지 번호입니다.
        let page: Int
        /// 한 페이지의 콜라보 수입니다. 서버가 받는 범위는 1~100입니다.
        let size: Int
    }

    struct Response: Decodable {
        /// 맞는 콜라보가 없으면 빈 배열입니다.
        let collaborations: [CollaborationDTO]
        let hasNext: Bool
    }
}

/// 콜라보 탭 위쪽 배너에 넣을 콜라보 조회
enum FetchCollaborationBannersDTO {
    struct Response: Decodable {
        /// 진행 중인 콜라보가 없으면 빈 배열입니다.
        let collaborations: [CollaborationDTO]
    }
}
