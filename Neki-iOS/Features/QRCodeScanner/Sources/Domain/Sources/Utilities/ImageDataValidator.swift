//
//  ImageDataValidator.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/2/27.
//

import Foundation
import ImageIO

/// 내려받은 데이터가 실제로 열 수 있는 이미지인지 확인합니다.
enum ImageDataValidator {
    /// 이미지를 디코딩하므로 메인 액터에서 불러도 메인 스레드 밖에서 실행합니다.
    @concurrent
    static func isImage(_ data: Data) async -> Bool {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
              CGImageSourceGetStatus(imageSource) == .statusComplete,
              CGImageSourceGetCount(imageSource) > .zero,
              CGImageSourceGetType(imageSource) != nil
        else { return false }

        let decodingOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(imageSource, .zero, decodingOptions as CFDictionary) != nil
    }
}
