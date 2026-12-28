//
//  DefaultCollaborationRepository.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Dependencies
import Foundation
import os

struct DefaultCollaborationRepository: CollaborationRepository {
    /// 없거나 더는 볼 수 없는 콜라보를 조회했을 때 서버가 400과 함께 보내는 결과 코드입니다.
    private static let notFoundResultCode: String = "D-04"

    @Dependency(\.networkProvider) private var networkProvider

    func fetchCollaborations(filter: CollaborationListFilter, page: Int, size: Int) async throws -> CollaborationPage {
        let request = FetchCollaborationsDTO.Request(filterGroup: CollaborationFilterGroupDTO(filter), page: page, size: size)
        let response: BaseResponseDTO<FetchCollaborationsDTO.Response> = try await networkProvider.request(
            endpoint: CollaborationEndpoint.fetchCollaborations(dto: request)
        )
        guard let data = response.data else { throw NetworkError.responseDecodingError }
        return CollaborationPage(collaborations: entities(from: data.collaborations), hasNext: data.hasNext)
    }

    func fetchFilterOptions(filter: CollaborationListFilter) async throws -> CollaborationFilterOptions {
        let request = FetchCollaborationFilterDTO.Request(filterGroup: CollaborationFilterGroupDTO(filter))
        let response: BaseResponseDTO<FetchCollaborationFilterDTO.Response> = try await networkProvider.request(
            endpoint: CollaborationEndpoint.fetchFilter(dto: request)
        )
        guard let data = response.data else { throw NetworkError.responseDecodingError }
        return data.toEntity()
    }

    func fetchBanners() async throws -> [Collaboration] {
        let response: BaseResponseDTO<FetchCollaborationBannersDTO.Response> = try await networkProvider.request(
            endpoint: CollaborationEndpoint.fetchBanners
        )
        guard let data = response.data else { throw NetworkError.responseDecodingError }
        return entities(from: data.collaborations)
    }

    func fetchDetail(id: Collaboration.ID) async throws -> CollaborationDetail {
        let response: BaseResponseDTO<CollaborationDetailDTO>
        do {
            response = try await networkProvider.request(endpoint: CollaborationEndpoint.fetchDetail(id: id))
        } catch let NetworkError.badRequestError(resultCode) where resultCode == Self.notFoundResultCode {
            throw CollaborationError.notFound
        } catch NetworkError.notFound {
            // 서버가 없는 콜라보를 404로 답하게 바뀌어도 같은 뜻으로 받습니다.
            throw CollaborationError.notFound
        }
        guard let detail = response.data?.toEntity() else { throw NetworkError.responseDecodingError }
        return detail
    }
}

private extension DefaultCollaborationRepository {
    /// 서버 순서를 지켜 바꿉니다. 모르는 진행 상태의 콜라보는 빼고 그 사실을 로그에 남깁니다.
    func entities(from dtos: [CollaborationDTO]) -> [Collaboration] {
        dtos.compactMap { dto in
            guard let collaboration = dto.toEntity() else {
                Logger.data.error("Skipped collaboration \(dto.id) with unknown status: \(dto.status, privacy: .public)")
                return nil
            }
            return collaboration
        }
    }
}

private enum CollaborationRepositoryKey: DependencyKey {
    static let liveValue: any CollaborationRepository = DefaultCollaborationRepository()
}

extension DependencyValues {
    var collaborationRepository: any CollaborationRepository {
        get { self[CollaborationRepositoryKey.self] }
        set { self[CollaborationRepositoryKey.self] = newValue }
    }
}
