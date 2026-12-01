//
//  QRCodeScanFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 11/28/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

@MainActor
struct QRCodeScanFeatureTests {
    /// QR 화면이 사진을 받는 경로입니다.
    enum ImageSource: CaseIterable {
        /// QR을 읽어 사진을 내려받습니다.
        case qrCode
        /// 직접 내려받아야 하는 브랜드라 웹뷰에서 사진을 받습니다.
        case webView
    }

    @Test("QR이나 웹뷰로 받은 사진은 줄이기만 하고 올리지 않은 채 넘긴다", arguments: ImageSource.allCases)
    func imageReceived_passesProcessedImageWithoutUploading(source: ImageSource) async {
        let processedImage = ImageUploadEntity(data: Data([0x01]), format: .jpeg)
        let processInputs = LockIsolated<[Data]>([])
        let passedImageIDs = LockIsolated<[UUID]>([])
        let store = Store(initialState: QRCodeScanFeature.State(user: .dummy)) {
            Reduce<QRCodeScanFeature.State, QRCodeScanFeature.Action> { _, action in
                if case let .addPhotoFromQRScanner(image) = action {
                    passedImageIDs.withValue { $0.append(image.id) }
                }
                return .none
            }
            QRCodeScanFeature()
        } withDependencies: {
            $0.qrScannerClient.parse = { _, _ in ParsedQRResult(brand: .life4cut, originalImage: Self.originalImage) }
            $0.qrScannerClient.processImage = { data in
                processInputs.withValue { $0.append(data) }
                return processedImage
            }
            $0.imageUploadClient.upload = { _, _ in
                Issue.record("앨범을 고르기 전에 사진을 올렸습니다.")
                return []
            }
        }

        switch source {
        case .qrCode:
            await store.send(.codeScanned("https://life4cut.example/qr")).finish()
        case .webView:
            await store.send(.webViewImageDownloadResult(.success(Self.originalImage))).finish()
        }

        #expect(processInputs.value == [Self.originalImage])
        #expect(passedImageIDs.value == [processedImage.id])
        #expect(store.isLoading == false)
    }
}


// MARK: - Helpers

private extension QRCodeScanFeatureTests {
    /// QR로 내려받은 원본 사진입니다.
    static let originalImage = Data([0xFF, 0xD8, 0xFF, 0xD9])
}
