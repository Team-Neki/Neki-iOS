//
//  NetworkLogPolicyTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/26/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct NetworkLogPolicyTests {
    @Test(
        "로그에 남기는 주소에서 정책에 따라 물음표 뒤와 마지막 칸을 뺀다",
        arguments: [
            (NetworkLogPolicy.standard, "https://example.com/api/media/shares/token-1?env=dev#top"),
            (.metadataOnly, "https://example.com/api/media/shares/token-1"),
            (.metadataOnlyHidingLastPath, "https://example.com/api/media/shares/<redacted>")
        ]
    )
    func loggedAddress_removesSecrets(policy: NetworkLogPolicy, expected: String) throws {
        let url = try #require(URL(string: "https://example.com/api/media/shares/token-1?env=dev#top"))

        #expect(policy.loggedAddress(of: url) == expected)
    }
}
