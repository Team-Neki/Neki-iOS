//
//  CollaborationRepository.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

protocol CollaborationRepository: Sendable {
    /// 조건에 맞는 콜라보를 서버가 정한 순서로 한 페이지 받습니다. 맞는 콜라보가 없으면 빈 목록입니다.
    func fetchCollaborations(filter: CollaborationListFilter, page: Int, size: Int) async throws -> CollaborationPage
    /// 조건에 맞는 목록에서 고를 수 있는 브랜드·진행 상태 칩을 받습니다.
    func fetchFilterOptions(filter: CollaborationListFilter) async throws -> CollaborationFilterOptions
    /// 콜라보 탭 위쪽 배너에 넣을 진행 중 콜라보를 순서대로 받습니다. 진행 중인 콜라보가 없으면 빈 목록입니다.
    func fetchBanners() async throws -> [Collaboration]
    /// 콜라보 상세를 받습니다. 없거나 더는 볼 수 없는 콜라보면 `CollaborationError.notFound`를 던집니다.
    func fetchDetail(id: Collaboration.ID) async throws -> CollaborationDetail
}
