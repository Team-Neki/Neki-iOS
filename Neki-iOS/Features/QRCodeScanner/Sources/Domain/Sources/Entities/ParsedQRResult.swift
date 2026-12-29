//
//  ParsedQRResult.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/6/26.
//

import Foundation

public struct ParsedQRResult: Equatable, Sendable {
    public let brand: QRCodeBrand
    public let originalImage: Data
    /// 이미지를 실제로 내려받은 주소입니다. 리다이렉트되었다면 마지막 주소입니다.
    public let imageURL: URL?
    
    public init(brand: QRCodeBrand, originalImage: Data, imageURL: URL? = nil) {
        self.brand = brand
        self.originalImage = originalImage
        self.imageURL = imageURL
    }
}
