//
//  DefaultReceivedPhotoRepository.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import Dependencies
import Foundation

struct DefaultReceivedPhotoRepository: ReceivedPhotoRepository {
    @Dependency(\.networkProvider) private var networkProvider

    func fetchPhoto(token: String) async throws -> ReceivedPhoto {
        let (data, response) = try await networkProvider.request(endpoint: ReceivedPhotoEndpoint(token: token))
        switch response.statusCode {
        case 200:
            let expiresAt = response.value(forHTTPHeaderField: "X-Share-Expires-At")
                .flatMap { try? ServerDateCodec().decode($0) }
            return ReceivedPhoto(imageData: data, expiresAt: expiresAt)

        case 404, 410:
            throw ReceivedPhotoError.linkUnavailable

        default:
            throw NetworkError.responseError
        }
    }
}

private enum ReceivedPhotoRepositoryKey: DependencyKey {
    static let liveValue: any ReceivedPhotoRepository = DefaultReceivedPhotoRepository()
}

extension DependencyValues {
    var receivedPhotoRepository: any ReceivedPhotoRepository {
        get { self[ReceivedPhotoRepositoryKey.self] }
        set { self[ReceivedPhotoRepositoryKey.self] = newValue }
    }
}
