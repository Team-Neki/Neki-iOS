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
            // 페이지가 누르자마자 주소를 폐기할 수 있어, 내려받기 링크는 바로 웹뷰에 맡깁니다.
            return isDownload ? .download : .save(.blob)
        case "data":
            guard target != .subframe || isDownload else { return .allow }
            return isVideo(mimeType: DataURLContent.mimeType(of: url.absoluteString)) ? .cancel : .save(.dataURL)
        case "http", "https":
            let fileExtension = url.pathExtension.lowercased()
            if imageExtensions.contains(fileExtension) { return .save(.image) }
            if videoExtensions.contains(fileExtension) { return .cancel }
            if isDownload { return .download }
            return target == .newWindow ? .openInCurrentWebView : .allow
        case "about", nil:
            return .allow
        default:
            // 다른 앱을 여는 주소는 웹뷰가 열지 못해 페이지 오류가 됩니다.
            return .cancel
        }
    }

    static func decision(for response: URLResponse, isMainFrame: Bool, canShowMIMEType: Bool) -> ResponseDecision {
        // 페이지 안의 프레임은 광고나 추적용일 수 있어 첨부 파일로 내려 주는 응답만 받습니다.
        let isFile = isAttachment(response) || (isMainFrame && canShowMIMEType == false)
        if isVideo(response) { return isFile ? .cancel : .allow }
        let isImagePage = isMainFrame && response.mimeType?.lowercased().hasPrefix("image/") == true
        return isFile || isImagePage ? .download : .allow
    }

    /// 네컷 영상은 저장하지 않으므로 실패로도 세지 않습니다.
    ///
    /// - Parameter suggestedFilename: 링크의 `download` 속성에 적힌 이름처럼 응답에는 없는 파일 이름입니다.
    static func isVideo(_ response: URLResponse, suggestedFilename: String? = nil) -> Bool {
        if isVideo(mimeType: response.mimeType) { return true }
        return [suggestedFilename, response.suggestedFilename]
            .compactMap { ($0 as NSString?)?.pathExtension.lowercased() }
            .contains(where: videoExtensions.contains)
    }

    /// 앱이 이동을 막거나 다른 주소로 옮겼을 때, 또는 웹뷰가 영상을 재생할 때 나는 오류입니다. 페이지를 열지 못한 것이 아닙니다.
    static func isNavigationInterruption(_ error: any Error) -> Bool {
        let nsError = error as NSError
        let frameLoadInterrupted = 102
        let mediaHandledLoad = 204
        return (nsError.domain == "WebKitErrorDomain" && [frameLoadInterrupted, mediaHandledLoad].contains(nsError.code))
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
