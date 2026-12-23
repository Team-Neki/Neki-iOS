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
    private let pasteboard: UIPasteboard
    private let canOpenURL: @MainActor @Sendable (URL) -> Bool
    private let openURL: @MainActor @Sendable (URL) async -> Bool

    init(
        now: @escaping @Sendable () -> Date = Date.init,
        facebookAppID: String = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String ?? "",
        pasteboard: UIPasteboard = .general,
        canOpenURL: @escaping @MainActor @Sendable (URL) -> Bool = { UIApplication.shared.canOpenURL($0) },
        openURL: @escaping @MainActor @Sendable (URL) async -> Bool = { await UIApplication.shared.open($0) }
    ) {
        self.now = now
        self.facebookAppID = facebookAppID
        self.pasteboard = pasteboard
        self.canOpenURL = canOpenURL
        self.openURL = openURL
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
        return canOpenURL(urlScheme)
    }

    @MainActor
    func shareInstagramStory(imageData: Data) async throws {
        // 원본을 받는 동안 사진 상세를 나갔으면 인스타그램을 열지 않습니다.
        try Task.checkCancellation()
        guard let urlScheme = instagramStoryURL,
              canOpenURL(urlScheme)
        else { throw ArchiveMediaError.instagramStoryUnavailable }

        let pasteboardItems: [[String: Any]] = [
            ["com.instagram.sharedSticker.backgroundImage": imageData]
        ]
        pasteboard.setItems(
            pasteboardItems,
            options: [.expirationDate: now().addingTimeInterval(60 * 5)]
        )
        let photoChangeCount = pasteboard.changeCount
        guard await openURL(urlScheme) else {
            // 넘기지 못한 사진은 클립보드에서 치웁니다. 그사이 다른 것이 복사됐으면 그대로 둡니다.
            if pasteboard.changeCount == photoChangeCount { pasteboard.items = [] }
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
