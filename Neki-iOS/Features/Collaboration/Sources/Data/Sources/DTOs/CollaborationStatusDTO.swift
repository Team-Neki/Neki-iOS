//
//  CollaborationStatusDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

/// 서버가 쓰는 진행 상태 값입니다. 요청의 상태 조건과 응답의 상태가 함께 씁니다.
enum CollaborationStatusDTO: String {
    case ongoing = "ONGOING"
    case upcoming = "UPCOMING"
    case ended = "END"

    init(_ status: CollaborationStatus) {
        switch status {
        case .ongoing: self = .ongoing
        case .upcoming: self = .upcoming
        case .ended: self = .ended
        }
    }

    func toEntity() -> CollaborationStatus {
        switch self {
        case .ongoing: return .ongoing
        case .upcoming: return .upcoming
        case .ended: return .ended
        }
    }
}
