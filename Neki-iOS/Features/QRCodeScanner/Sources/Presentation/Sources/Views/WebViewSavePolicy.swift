//
//  WebViewSavePolicy.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/2/27.
//

import Foundation

/// 웹뷰의 이동과 응답이 사진을 저장하려는 시도인지 판단합니다.
enum WebViewSavePolicy {
    enum Target {
        case mainFrame
        case subframe
        case newWindow
    }

    /// 앱이 직접 데이터를 꺼내거나 내려받는 주소입니다.
    enum Source: Equatable {
        case blob
        case dataURL
        case image
    }

    enum NavigationDecision: Equatable {
        case allow
        case cancel
        /// 새 창을 띄우지 않으므로 같은 웹뷰에서 엽니다.
        case openInCurrentWebView
        case save(Source)
        /// 응답을 받아 봐야 형식을 알 수 있어 웹뷰의 내려받기에 맡깁니다.
        case download
    }

    enum ResponseDecision: Equatable {
        case allow
        case cancel
        case download
    }

    private static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "webp"]
    private static let videoExtensions: Set<String> = ["mp4", "mov", "avi", "m4v"]

    /// - Parameter isDownload: 링크에 `download` 속성이 있으면 `true`입니다.
    static func decision(for url: URL, target: Target, isDownload: Bool) -> NavigationDecision {
        switch url.scheme?.lowercased() {
        case "blob":
            return .save(.blob)
        case "data":
            guard target != .subframe || isDownload else { return .allow }
            return isVideo(mimeType: DataURLContent.mimeType(of: url.absoluteString)) ? .cancel : .save(.dataURL)
        case "http", "https":
            let fileExtension = url.pathExtension.lowercased()
            if imageExtensions.contains(fileExtension) { return .save(.image) }
            if videoExtensions.contains(fileExtension) { return .cancel }
            if isDownload { return .download }
            return target == .newWindow ? .openInCurrentWebView : .allow
        default:
            return .allow
        }
    }

    static func decision(for response: URLResponse, isMainFrame: Bool, canShowMIMEType: Bool) -> ResponseDecision {
        let isFile = canShowMIMEType == false || isAttachment(response)
        if isVideo(response) { return isFile ? .cancel : .allow }
        // 페이지 안의 프레임은 광고 이미지일 수 있어 파일로 내려 주는 응답만 받습니다.
        let isImagePage = isMainFrame && response.mimeType?.lowercased().hasPrefix("image/") == true
        return isFile || isImagePage ? .download : .allow
    }

    /// 네컷 영상은 저장하지 않으므로 실패로도 세지 않습니다.
    static func isVideo(_ response: URLResponse) -> Bool {
        if isVideo(mimeType: response.mimeType) { return true }
        let fileName = response.suggestedFilename ?? response.url?.lastPathComponent ?? ""
        return videoExtensions.contains((fileName as NSString).pathExtension.lowercased())
    }

    /// 앱이 이동을 막거나 다른 주소로 옮겨 생긴 오류입니다. 페이지를 열지 못한 것이 아닙니다.
    static func isNavigationInterruption(_ error: any Error) -> Bool {
        let nsError = error as NSError
        return (nsError.domain == "WebKitErrorDomain" && nsError.code == 102)
            || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
    }
}

private extension WebViewSavePolicy {
    static func isVideo(mimeType: String?) -> Bool {
        mimeType?.lowercased().hasPrefix("video/") == true
    }

    static func isAttachment(_ response: URLResponse) -> Bool {
        (response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Disposition")?
            .lowercased()
            .hasPrefix("attachment") == true
    }
}
