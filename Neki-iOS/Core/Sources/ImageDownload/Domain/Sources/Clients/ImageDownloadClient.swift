//
//  ImageDownloadClient.swift
//  Neki-iOS
//
//  Created by OneTen on 2/2/26.
//

import Foundation
import Dependencies
import DependenciesMacros

@DependencyClient
public struct ImageDownloadClient {
    public var downloadImages: (_ urls: [URL]) async throws -> Int
    /// 이미 받은 사진을 갤러리에 저장합니다. 갤러리 권한이 없거나 저장하지 못하면 오류를 던집니다.
    public var saveImage: (_ data: Data) async throws -> Void
}

extension ImageDownloadClient: DependencyKey {
    public static let liveValue: ImageDownloadClient = {
        @Dependency(\.imageDownloadRepository) var repository

        return Self(
            downloadImages: { urls in
                try await repository.downloadImages(urls: urls)
            },
            saveImage: { data in
                try await repository.saveImage(data: data)
            }
        )
    }()
}

public extension DependencyValues {
    var imageDownloadClient: ImageDownloadClient {
        get { self[ImageDownloadClient.self] }
        set { self[ImageDownloadClient.self] = newValue }
    }
}
