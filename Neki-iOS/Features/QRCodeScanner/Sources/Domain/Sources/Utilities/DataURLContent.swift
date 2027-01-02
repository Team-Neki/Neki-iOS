//
//  DataURLContent.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/2/27.
//

import Foundation

/// `data:` 주소에 담긴 내용입니다.
struct DataURLContent: Equatable, Sendable {
    let data: Data
    let mimeType: String
    let textEncodingName: String?

    /// - Returns: `data:` 주소가 아니거나 내용을 해석할 수 없으면 `nil`입니다.
    init?(_ string: String) {
        guard let header = Self.header(of: string) else { return nil }
        let payload = string[string.index(after: header.endIndex)...]
        let parameters = header.split(separator: ";", omittingEmptySubsequences: false).dropFirst()
        let isBase64 = parameters.last?.lowercased() == "base64"

        let decodedPayload = Self.percentDecoded(payload)
        guard let data = isBase64
                ? Data(base64Encoded: decodedPayload, options: .ignoreUnknownCharacters)
                : decodedPayload
        else { return nil }

        self.data = data
        self.mimeType = Self.mimeType(inHeader: header)
        self.textEncodingName = parameters
            .first { $0.lowercased().hasPrefix("charset=") }
            .map { String($0.dropFirst("charset=".count)) }
    }

    /// 내용을 해석하지 않고 형식만 읽습니다.
    static func mimeType(of string: String) -> String? {
        header(of: string).map(mimeType(inHeader:))
    }
}

private extension DataURLContent {
    static func header(of string: String) -> Substring? {
        let scheme = "data:"
        guard string.prefix(scheme.count).lowercased() == scheme,
              let commaIndex = string.firstIndex(of: ",")
        else { return nil }
        return string[string.index(string.startIndex, offsetBy: scheme.count)..<commaIndex]
    }

    /// 이미지처럼 글자가 아닌 데이터도 담기므로 문자열이 아니라 바이트로 되돌립니다.
    static func percentDecoded(_ payload: Substring) -> Data {
        let percent = UInt8(ascii: "%")
        let bytes = Data(payload.utf8)
        guard bytes.contains(percent) else { return bytes }

        var decoded = Data(capacity: bytes.count)
        var index = bytes.startIndex
        while index < bytes.endIndex {
            if bytes[index] == percent,
               index + 2 < bytes.endIndex,
               let high = Character(UnicodeScalar(bytes[index + 1])).hexDigitValue,
               let low = Character(UnicodeScalar(bytes[index + 2])).hexDigitValue {
                decoded.append(UInt8(high << 4 | low))
                index += 3
            } else {
                decoded.append(bytes[index])
                index += 1
            }
        }
        return decoded
    }

    static func mimeType(inHeader header: Substring) -> String {
        let mimeType = header.prefix { $0 != ";" }.lowercased()
        return mimeType.isEmpty ? "text/plain" : mimeType
    }
}
