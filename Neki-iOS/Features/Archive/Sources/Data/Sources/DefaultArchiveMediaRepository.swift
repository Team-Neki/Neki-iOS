//
//  DefaultArchiveMediaRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 7/3/26.
//

import Foundation
import Dependencies
import Kingfisher
import UIKit

struct DefaultArchiveMediaRepository: ArchiveMediaRepository {
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date = Date.init) {
        self.now = now
    }

    func fetchOriginalImageData(from url: URL) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            KingfisherManager.shared.retrieveImage(
                with: url,
                options: [.cacheOriginalImage]
            ) { result in
                switch result {
                case let .success(value):
                    guard let data = value.data() else {
                        continuation.resume(throwing: ArchiveMediaError.originalImageDataUnavailable)
                        return
                    }
                    continuation.resume(returning: data)
                case let .failure(error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    @MainActor
    func canShareInstagramStory() -> Bool {
        guard let urlScheme = instagramStoryURL else { return false }
        return UIApplication.shared.canOpenURL(urlScheme)
    }

    @MainActor
    func shareInstagramStory(imageData: Data) async throws {
        guard let urlScheme = instagramStoryURL,
              UIApplication.shared.canOpenURL(urlScheme)
        else { throw ArchiveMediaError.instagramStoryUnavailable }

        let pasteboardItems: [[String: Any]] = [
            ["com.instagram.sharedSticker.backgroundImage": imageData]
        ]
        UIPasteboard.general.setItems(
            pasteboardItems,
            options: [.expirationDate: now().addingTimeInterval(60 * 5)]
        )
        guard await UIApplication.shared.open(urlScheme) else {
            throw ArchiveMediaError.instagramStoryUnavailable
        }
    }

    private var instagramStoryURL: URL? {
        URL(string: "instagram-stories://share?source_application=Neki")
    }
}

private enum ArchiveMediaError: Error {
    case originalImageDataUnavailable
    /// 인스타그램이 없거나 열지 못해 스토리로 넘기지 못했습니다.
    case instagramStoryUnavailable
}

private enum ArchiveMediaRepositoryKey: DependencyKey {
    static let liveValue: ArchiveMediaRepository = DefaultArchiveMediaRepository()
}

extension DependencyValues {
    var archiveMediaRepository: ArchiveMediaRepository {
        get { self[ArchiveMediaRepositoryKey.self] }
        set { self[ArchiveMediaRepositoryKey.self] = newValue }
    }
}
