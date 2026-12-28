//
//  CollaborationListFilter.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

/// 콜라보 목록과 필터 칩을 서버에서 거르는 조건입니다.
///
/// 조건끼리는 모두 맞아야 하고, 한 조건 안의 값끼리는 하나만 맞으면 됩니다.
/// 아무 조건도 없으면 종료된 콜라보까지 전부 나옵니다.
struct CollaborationListFilter: Hashable, Sendable {
    /// 고른 브랜드입니다. 비어 있으면 모든 브랜드입니다.
    var brandIDs: Set<PhotoBoothBrand.ID> = []
    /// 고른 진행 상태입니다. 비어 있으면 모든 상태입니다.
    var statuses: Set<CollaborationStatus> = []
    /// 목록에서 뺄 콜라보입니다. 상세 화면 아래 목록에서 지금 보는 콜라보를 뺄 때 씁니다.
    var excludedCollaborationIDs: Set<Collaboration.ID> = []
}
