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
    private let facebookAppID: String

    init(
        now: @escaping @Sendable () -> Date = Date.init,
        facebookAppID: String = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String ?? ""
    ) {
        self.now = now
        self.facebookAppID = facebookAppID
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

    /// 인스타그램 스토리를 여는 주소입니다.
    ///
    /// 인스타그램은 2023년 1월부터 `source_application`에 Facebook 앱 ID를 요구하고, 없으면 스토리로 공유할 수 없다는 오류를 띄웁니다.
    private var instagramStoryURL: URL? {
        URL(string: "instagram-stories://share?source_application=\(facebookAppID)")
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
