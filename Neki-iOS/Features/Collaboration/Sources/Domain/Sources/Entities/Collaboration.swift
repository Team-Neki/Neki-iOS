//
//  Collaboration.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 포토부스 브랜드가 여는 콜라보 한 건입니다. 목록과 배너에서 씁니다.
struct Collaboration: Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    /// 대표 이미지입니다. 주소를 읽지 못하면 없습니다.
    let imageURL: URL?
    let brand: CollaborationBrand
    let status: CollaborationStatus
    /// 시작 일시입니다. 서버가 모르면 없고, 그때는 진행 중으로 봅니다.
    let startDate: Date?
    /// 종료 일시입니다. 서버가 모르면 없고, 화면에는 미정으로 적습니다.
    let endDate: Date?
    /// 새 콜라보 표시입니다. 앱에 처음 보인 날부터 3일 동안 켜집니다.
    let isNew: Bool
}

/// 콜라보를 여는 브랜드입니다.
struct CollaborationBrand: Identifiable, Equatable, Sendable {
    /// 지도의 브랜드와 같은 ID입니다.
    let id: PhotoBoothBrand.ID
    let name: String
    /// 브랜드 로고입니다. 로고가 없는 브랜드는 없습니다.
    let imageURL: URL?
}
