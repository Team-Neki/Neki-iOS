//
//  QRCodeDumpRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 10/28/26.
//

import Foundation
import Dependencies

protocol QRCodeDumpRepository {
    /// QR 페이지를 다시 요청해 남길 문서를 만듭니다.
    func prepareHTMLDocument(from sourceURL: URL) async throws -> QRCodeDumpDocument
    /// 사진 대신 이미 받은 HTML로 남길 문서를 만듭니다.
    func makeHTMLDocument(from received: QRCodeWebDownload, sourceURL: URL) throws -> QRCodeDumpDocument
    func issueUploadTicket() async throws -> QRCodeDumpUploadTicket
    func upload(_ document: QRCodeDumpDocument, with ticket: QRCodeDumpUploadTicket) async throws
}

private enum QRCodeDumpRepositoryKey: DependencyKey {
    static let liveValue: any QRCodeDumpRepository = DefaultQRCodeDumpRepository()
}

extension DependencyValues {
    var qrCodeDumpRepository: any QRCodeDumpRepository {
        get { self[QRCodeDumpRepositoryKey.self] }
        set { self[QRCodeDumpRepositoryKey.self] = newValue }
    }
}
