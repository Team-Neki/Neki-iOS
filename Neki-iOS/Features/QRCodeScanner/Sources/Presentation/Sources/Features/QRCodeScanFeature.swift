//
//  QRCodeScanFeature.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/16/26.
//

import UIKit
import ComposableArchitecture
import AVFoundation
import os

@Reducer
struct QRCodeScanFeature {
    @ObservableState
    struct State {
        var isLightOn: Bool = false
        var isLoading: Bool = false
        
        var webViewURL: URL?
        
        var isManualDownloadNeededAlertPresented: Bool = false
        var isUnsupportedBrandAlertPresented: Bool = false
        var isExpiredAlertPresented: Bool = false
        var isWebViewPresented: Bool = false
        
        var isCameraActive: Bool {
            isLoading == false &&
            isWebViewPresented == false &&
            isManualDownloadNeededAlertPresented == false &&
            isUnsupportedBrandAlertPresented == false &&
            isExpiredAlertPresented == false
        }
    }
    
    enum Action: BindableAction {
        // View Actions
        case closeButtonTapped
        case lightButtonTapped
        case openGalleryButtonTapped
        case openSuggestBrandPage
        case openWebViewButtonTapped
        case closeWebViewButtonTapped
        case closeExpiredAlertButtonTapped
        
        // System & Alert Actions
        case codeScanned(String)
        /// 웹뷰를 닫고 다른 QR을 읽은 뒤에도 늦게 올 수 있어, 웹뷰를 연 QR 주소를 함께 받습니다.
        case webViewImageDownloadResult(Result<QRCodeWebDownload, Error>, qrCodeURL: URL)
        
        // Internal Actions
        case parseQRResult(Result<ParsedQRResult, Error>, qrCodeString: String)
        /// 웹뷰에서 받은 데이터가 이미지가 아닙니다.
        case webViewImageRejected(QRCodeWebDownload, qrCodeURL: URL)
        case requestImageProcessing(Data, qrCodeString: String)
        case imageProcessingResult(ImageUploadEntity?, qrCodeString: String)
        
        // Delegate Actions
        case addPhotoFromGalleryButtonTapped
        /// 줄인 사진을 넘깁니다. 서버에는 아직 올리지 않았습니다.
        case addPhotoFromQRScanner(ImageUploadEntity)
        
        // Binding Actions
        case binding(BindingAction<State>)
    }
    
    @Dependency(\.dismiss) private var dismiss
    @Dependency(\.qrScannerClient) private var qrScannerClient
    @Dependency(\.openURL) private var openURL
    
    var body: some ReducerOf<Self> {
        BindingReducer()
        
        Reduce { (state: inout State, action: Action) -> Effect<Action> in
            switch action {
                // MARK: - User Interaction
            case .closeButtonTapped:
                return .run { _ in await dismiss() }
                
            case .lightButtonTapped:
                state.isLightOn.toggle()
                return .none
                
            case .openWebViewButtonTapped:
                state.isManualDownloadNeededAlertPresented = false
                state.isWebViewPresented = true
                return .none
                
            case .closeWebViewButtonTapped:
                state.isWebViewPresented = false
                state.webViewURL = nil
                return .none
                
            case .openGalleryButtonTapped:
                state.isUnsupportedBrandAlertPresented = false
                return .send(.addPhotoFromGalleryButtonTapped)
                
            case .openSuggestBrandPage:
                Logger.presentation.debug("브랜드 제안 페이지 이동 요청")
                return .run { _ in
                    guard let url = URL(string: "https://tally.so/r/0QekXy") else { return }
                    await openURL(url)
                }
                
            case .closeExpiredAlertButtonTapped:
                state.isExpiredAlertPresented = false
                return .send(.addPhotoFromGalleryButtonTapped)
                
                // MARK: - Scanning Flow
            case .codeScanned(let urlString):
                guard state.isLoading == false, state.isCameraActive else { return .none }
                state.isLoading = true
                Logger.presentation.debug("QR 스캔 감지: \(urlString)")
                
                return .run { send in
                    await send(.parseQRResult(Result { try await qrScannerClient.parse(urlString) }, qrCodeString: urlString))
                }
                
            case let .parseQRResult(.success(parsed), qrCodeString):
                Logger.domain.info("✅ QR 파싱 성공: \(parsed.brand.description)")
                return .send(.requestImageProcessing(parsed.originalImage, qrCodeString: qrCodeString))
                
            case let .parseQRResult(.failure(error), _):
                state.isLoading = false
                Logger.domain.info("QR 파싱 실패: \(error)")
                return handleError(error, state: &state)
                
                // MARK: - WebView Download Flow
            case let .webViewImageDownloadResult(.success(download), qrCodeURL):
                state.isWebViewPresented = false
                state.isLoading = true
                Logger.presentation.debug("웹뷰에서 데이터 수신 성공")
                return .run { send in
                    guard await qrScannerClient.isImage(download.data) else {
                        await send(.webViewImageRejected(download, qrCodeURL: qrCodeURL))
                        return
                    }
                    await send(.requestImageProcessing(download.data, qrCodeString: qrCodeURL.absoluteString))
                }
                
            case let .webViewImageRejected(download, qrCodeURL):
                state.isLoading = false
                Logger.presentation.error("웹뷰에서 받은 데이터가 이미지가 아님: \(download.mimeType ?? "unknown")")
                // TODO: 토스트
                return reportFailure(
                    .invalidImage,
                    at: .init(stage: .webViewImage, url: download.sourceURL),
                    received: download,
                    qrCodeString: qrCodeURL.absoluteString
                )
                
            case let .webViewImageDownloadResult(.failure(error), qrCodeURL):
                state.isLoading = false
                state.isWebViewPresented = false
                Logger.presentation.error("웹뷰 다운로드 실패: \(error)")
                // TODO: 토스트
                return reportWebViewFailure(error, qrCodeURL: qrCodeURL)
                
                // MARK: - Image Processing Logic
            case let .requestImageProcessing(imageData, qrCodeString):
                return .run { send in
                    let image = try await qrScannerClient.processImage(imageData)
                    await send(.imageProcessingResult(image, qrCodeString: qrCodeString))
                } catch: { error, send in
                    Logger.domain.error("이미지 처리 실패: \(error)")
                    await send(.imageProcessingResult(nil, qrCodeString: qrCodeString))
                }
                
            case let .imageProcessingResult(image, qrCodeString):
                state.isLoading = false
                guard let image else {
                    Logger.presentation.error("이미지 압축 실패")
                    // TODO: 토스트
                    return reportFailure(.imageProcessingFailed, qrCodeString: qrCodeString)
                }
                return .send(.addPhotoFromQRScanner(image))
                
            default:
                return .none
            }
        }
    }
    
    private func reportFailure(
        _ reason: QRParsingFailure.Reason,
        at request: QRParsingFailure.FailedRequest? = nil,
        received: QRCodeWebDownload? = nil,
        qrCodeString: String
    ) -> Effect<Action> {
        .run { _ in await qrScannerClient.reportFailure(qrCodeString, reason, request, received) }
    }
    
    /// 웹뷰 오류를 실패 원인으로 바꿔 알립니다. 알릴 원인인지는 알림 정책이 정합니다.
    private func reportWebViewFailure(_ error: any Error, qrCodeURL: URL) -> Effect<Action> {
        let qrCodeString = qrCodeURL.absoluteString
        if let downloadError = error as? WebViewImageDownloadError {
            switch downloadError.cause {
            case let .httpStatus(statusCode):
                return reportFailure(
                    .httpStatus(statusCode),
                    at: .init(stage: .webViewImage, url: downloadError.url),
                    qrCodeString: qrCodeString
                )
            case let .transport(error):
                return reportFailure(
                    .init(transportError: error),
                    at: .init(stage: .webViewImage, url: downloadError.url, transportError: error),
                    qrCodeString: qrCodeString
                )
            }
        }
        if let urlError = error as? URLError {
            return reportFailure(
                .init(transportError: urlError),
                at: .init(stage: .webViewPage, url: qrCodeURL, transportError: urlError),
                qrCodeString: qrCodeString
            )
        }

        let nsError = error as NSError
        return reportFailure(
            .webViewDownloadFailed(domain: nsError.domain, code: nsError.code),
            qrCodeString: qrCodeString
        )
    }
    
    private func handleError(_ error: Error, state: inout State) -> Effect<Action> {
        Logger.domain.error("QR 파싱 실패: \(error)")
        
        guard let qrError = error as? QRParseError else {
            // TODO: 알 수 없는 에러 경우에 토스트
            return .none
        }
        
        switch qrError {
        case let .fallbackToWebView(url):
            Logger.presentation.notice("⚠️ 웹뷰 폴백 UI 활성화")
            state.webViewURL = url
            state.isManualDownloadNeededAlertPresented = true
            
        case .unsupportedBrand:
            Logger.presentation.notice("⚠️ 비지원 브랜드")
            state.isUnsupportedBrandAlertPresented = true
            
        case .invalidURL:
            // TODO: 토스트 또는 로그 등 에러 추적하기
            break
            
        case .parsingFailed:
            // TODO: 토스트 또는 로그 등 에러 추적하기
            break
            
        case .urlConstructionFailed:
            // TODO: 토스트 또는 로그 등 에러 추적하기
            break
            
        case .networkError(_):
            // TODO: 토스트 또는 로그 등 에러 추적하기
            break
            
        case .imageDownloadFailed:
            Logger.presentation.notice("⚠️ 만료된 QR 코드")
            state.isExpiredAlertPresented = true
            
        @unknown default:
            break
        }
        return .none
    }
}
