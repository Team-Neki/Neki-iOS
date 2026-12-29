//
//  DiscordWebhookDTOTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct DiscordWebhookDTOTests {
    @Test("알림에 브랜드, 원인, 앱 정보를 담는다")
    func request_containsDiagnostics() throws {
        let request = DiscordWebhookDTO.Request(
            report: try makeReport(
                urlString: "https://imagenetworks.web.app/v/id",
                brand: .photosignatureCode,
                reason: .httpStatus(404),
                request: .init(stage: .image, host: "cdn.example.com")
            ),
            appDescription: "1.4.3 / appStore / com.example"
        )
        let embed = try #require(request.embeds.first)
        let values = Dictionary(uniqueKeysWithValues: embed.fields.map { ($0.name, $0.value) })

        #expect(values["🏷️ Brand"] == "포토시그니처 CODE")
        #expect(values["🔎 Reason"] == "httpStatus (404)")
        #expect(values["📱 App"] == "1.4.3 / appStore / com.example")
        #expect(values["🌐 Host"] == "imagenetworks.web.app")
        #expect(values["📍 Failed Request"] == "image / cdn.example.com")
        #expect(values["🔗 Full URL"] == "https://imagenetworks.web.app/v/id")
    }

    @Test("사용자 ID는 미지원 브랜드 알림에만 담는다", arguments: [
        (QRCodeBrand?.none, "7"),
        (.harufilm, nil)
    ] as [(QRCodeBrand?, String?)])
    func request_containsUserIDOnlyForUnsupportedBrand(brand: QRCodeBrand?, expected: String?) throws {
        let request = DiscordWebhookDTO.Request(
            report: try makeReport(urlString: "https://example.com/id", brand: brand, reason: .unexpectedStructure),
            appDescription: "-"
        )
        let fields = try #require(request.embeds.first).fields

        #expect(fields.first { $0.name == "👤 User ID" }?.value == expected)
        #expect(fields.first { $0.name == "🔗 Full URL" }?.value == "https://example.com/id")
    }

    @Test("긴 주소는 Discord 필드 상한에 맞춰 순서대로 나눈다")
    func request_splitsLongURL() throws {
        let urlString = "https://example.com/?token=" + String(repeating: "a", count: 2_000)
        let request = DiscordWebhookDTO.Request(
            report: try makeReport(urlString: urlString, brand: nil, reason: .unsupportedBrand),
            appDescription: "-"
        )
        let urlValues = try #require(request.embeds.first).fields.filter { $0.name.hasPrefix("🔗") }.map(\.value)

        #expect(urlValues.count == 2)
        #expect(urlValues.allSatisfy { $0.count <= 1_024 })
        #expect(urlValues.joined() == urlString)
    }

    @Test("웹훅 주소와 QR 주소는 로그에 남기지 않는다")
    func endpoint_hidesSecretsFromLog() throws {
        let report = try makeReport(urlString: "https://example.com/qr", brand: nil, reason: .unsupportedBrand)

        #expect(QRCodeScannerEndpoint.notifyFailure(report).networkLogPolicy == .metadataOnlyHidingLastPath)
    }
}

private extension DiscordWebhookDTOTests {
    func makeReport(
        urlString: String,
        brand: QRCodeBrand?,
        reason: QRParsingFailure.Reason,
        request: QRParsingFailure.FailedRequest? = nil
    ) throws -> QRCodeFailureReport {
        QRCodeFailureReport(
            sourceURL: try #require(URL(string: urlString)),
            brand: brand,
            reason: reason,
            request: request,
            userID: 7
        )
    }
}
