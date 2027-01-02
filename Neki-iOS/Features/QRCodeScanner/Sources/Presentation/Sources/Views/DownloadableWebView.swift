//
//  DownloadableWebView.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/22/26.
//

import SwiftUI
import WebKit
import os

/// 웹뷰에서 고른 이미지를 앱이 직접 내려받다 난 오류입니다. 페이지를 여는 중에 난 오류와 구분합니다.
struct WebViewImageDownloadError: Error {
    enum Cause {
        case httpStatus(Int)
        case transport(any Error)
    }

    let url: URL
    let cause: Cause
}

struct DownloadableWebView: UIViewRepresentable {
    let url: URL
    let onDownloadCompleted: (QRCodeWebDownload) -> Void
    let onError: (Error) -> Void
    
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        // 새 창 링크도 같은 웹뷰에서 열므로 사진 페이지로 돌아올 수 있어야 합니다.
        webView.allowsBackForwardNavigationGestures = true
        return webView
    }
    
    func updateUIView(_ uiView: WKWebView, context: Context) {
        guard uiView.url == nil else { return }
        let request = URLRequest(url: url)
        uiView.load(request)
    }
    
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) { coordinator.cancelSaving() }
}


// MARK: - DownloadableWebView + Nested Types

extension DownloadableWebView {
    @MainActor
    final class Coordinator: NSObject {
        private struct PendingDownload {
            let fileURL: URL
            let response: URLResponse
        }

        let parent: DownloadableWebView
        private var pendingDownloads: [WKDownload: PendingDownload] = [:]
        /// 저장을 거듭 눌러도 사진을 한 번만 넘깁니다. 결과를 넘기면 웹뷰가 닫히므로 되돌리지 않습니다.
        private var isSaving = false
        private var savingTask: Task<Void, Never>?
        
        init(parent: DownloadableWebView) { self.parent = parent }
    }
}


// MARK: - DownloadableWebView.Coordinator + Saving

private extension DownloadableWebView.Coordinator {
    func save(_ source: WebViewSavePolicy.Source, from url: URL, in webView: WKWebView) {
        guard isSaving == false else { return }
        isSaving = true
        let pageURL = webView.url ?? parent.url
        savingTask = Task {
            do {
                switch source {
                case .dataURL:
                    finish(with: try await Self.decodeDataURL(url.absoluteString, sourceURL: pageURL))
                case .image:
                    finish(with: try await downloadImage(from: url))
                }
            } catch {
                fail(with: error)
            }
        }
    }

    /// 받는 동안 웹뷰가 닫혔으면 결과를 넘기지 않습니다.
    func finish(with download: QRCodeWebDownload) {
        guard Task.isCancelled == false else { return }
        parent.onDownloadCompleted(download)
    }

    func fail(with error: any Error) {
        guard Task.isCancelled == false else { return }
        isSaving = true
        Logger.presentation.error("❌ 웹뷰 이미지 저장 실패: \(error.localizedDescription)")
        parent.onError(error)
    }

    func downloadImage(from url: URL) async throws -> QRCodeWebDownload {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(from: url)
        } catch {
            throw WebViewImageDownloadError(url: url, cause: .transport(error))
        }
        if let error = Self.httpError(in: response, requesting: url) { throw error }
        return QRCodeWebDownload(data: data, response: response, requestedURL: url)
    }

    static func httpError(in response: URLResponse, requesting url: URL?) -> WebViewImageDownloadError? {
        guard let statusCode = (response as? HTTPURLResponse)?.statusCode,
              (200..<300).contains(statusCode) == false,
              let url = response.url ?? url
        else { return nil }
        return WebViewImageDownloadError(url: url, cause: .httpStatus(statusCode))
    }

    /// 사진 크기만큼 걸리므로 메인 스레드 밖에서 해석합니다.
    @concurrent
    nonisolated static func decodeDataURL(_ string: String, sourceURL: URL) async throws -> QRCodeWebDownload {
        guard let content = DataURLContent(string) else { throw QRParseError.parsingFailed }
        return QRCodeWebDownload(
            data: content.data,
            sourceURL: sourceURL,
            mimeType: content.mimeType,
            textEncodingName: content.textEncodingName
        )
    }

    /// 내려받은 임시 파일을 읽고 지웁니다.
    @concurrent
    nonisolated static func takeFile(at fileURL: URL) async throws -> Data {
        defer { try? FileManager.default.removeItem(at: fileURL) }
        return try Data(contentsOf: fileURL)
    }
}

private extension QRCodeWebDownload {
    init(data: Data, response: URLResponse, requestedURL: URL) {
        self.init(
            data: data,
            sourceURL: response.url ?? requestedURL,
            mimeType: response.mimeType,
            textEncodingName: response.textEncodingName
        )
    }
}


// MARK: - DownloadableWebView.Coordinator + WKNavigationDelegate

extension DownloadableWebView.Coordinator: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .allow }

        let target: WebViewSavePolicy.Target = switch navigationAction.targetFrame?.isMainFrame {
        case true?: .mainFrame
        case false?: .subframe
        case nil: .newWindow
        }
        switch WebViewSavePolicy.decision(for: url, target: target, isDownload: navigationAction.shouldPerformDownload) {
        case .allow:
            return .allow
        case .cancel:
            return .cancel
        case .openInCurrentWebView:
            webView.load(navigationAction.request)
            return .cancel
        case let .save(source):
            save(source, from: url, in: webView)
            return .cancel
        case .download:
            return isSaving ? .cancel : .download
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        switch WebViewSavePolicy.decision(
            for: navigationResponse.response,
            isMainFrame: navigationResponse.isForMainFrame,
            canShowMIMEType: navigationResponse.canShowMIMEType
        ) {
        case .allow: return .allow
        case .cancel: return .cancel
        case .download: return isSaving ? .cancel : .download
        }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { handleNavigationError(error) }
    
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { handleNavigationError(error) }

    private func handleNavigationError(_ error: any Error) {
        // 저장하는 중이면 저장 결과로 판단합니다.
        guard isSaving == false, WebViewSavePolicy.isNavigationInterruption(error) == false else { return }
        parent.onError(error)
    }
}


// MARK: - DownloadableWebView.Coordinator + WKDownloadDelegate

extension DownloadableWebView.Coordinator: WKDownloadDelegate {
    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String
    ) async -> URL? {
        // 영상을 받는 동안 누른 사진을 놓치지 않도록, 사진일 수 있는 응답이 온 뒤에야 저장 중으로 봅니다.
        guard isSaving == false,
              WebViewSavePolicy.isVideo(response, suggestedFilename: suggestedFilename) == false
        else {
            abandon(download)
            return nil
        }
        if let error = Self.httpError(in: response, requesting: download.originalRequest?.url) {
            abandon(download)
            fail(with: error)
            return nil
        }
        isSaving = true
        let fileURL = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        pendingDownloads[download] = PendingDownload(fileURL: fileURL, response: response)
        return fileURL
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let pending = pendingDownloads.removeValue(forKey: download) else { return }
        let requestedURL = download.originalRequest?.url ?? parent.url
        savingTask = Task {
            do {
                let data = try await Self.takeFile(at: pending.fileURL)
                finish(with: QRCodeWebDownload(data: data, response: pending.response, requestedURL: requestedURL))
            } catch {
                fail(with: error)
            }
        }
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        if let pending = pendingDownloads.removeValue(forKey: download) {
            try? FileManager.default.removeItem(at: pending.fileURL)
        } else if isSaving {
            // 응답을 받기 전에 실패했고 다른 사진을 저장하고 있습니다.
            return
        }
        let url = download.originalRequest?.url ?? parent.url
        fail(with: WebViewImageDownloadError(url: url, cause: .transport(error)))
    }

    /// 웹뷰를 닫으면 저장을 그만두고 받던 파일을 남기지 않습니다. 사용자가 닫은 것이므로 실패로 세지 않습니다.
    func cancelSaving() {
        isSaving = true
        savingTask?.cancel()
        let downloads = pendingDownloads
        pendingDownloads.removeAll()
        for (download, pending) in downloads {
            abandon(download)
            Task {
                _ = await download.cancel()
                try? FileManager.default.removeItem(at: pending.fileURL)
            }
        }
    }

    /// 받지 않기로 한 내려받기가 취소되며 내는 오류는 실패로 세지 않습니다.
    private func abandon(_ download: WKDownload) { download.delegate = nil }
}
