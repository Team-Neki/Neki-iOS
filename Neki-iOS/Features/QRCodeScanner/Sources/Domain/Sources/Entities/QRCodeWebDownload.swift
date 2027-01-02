//
//  QRCodeWebDownload.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/2/27.
//

import Foundation

/// 웹뷰에서 사용자가 저장하려고 해 내려받은 데이터입니다. 아직 이미지인지 확인하지 않았습니다.
struct QRCodeWebDownload: Equatable, Sendable {
    let data: Data
    /// 데이터를 실제로 받은 주소입니다. `data:` 주소라면 그 주소가 있던 페이지입니다.
    let sourceURL: URL
    let mimeType: String?
    let textEncodingName: String?

    var isHTML: Bool {
        guard let mimeType = mimeType?.lowercased() else { return false }
        return mimeType == "text/html" || mimeType == "application/xhtml+xml"
    }
}
