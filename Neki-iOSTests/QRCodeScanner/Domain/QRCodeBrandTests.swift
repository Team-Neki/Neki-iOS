//
//  QRCodeBrandTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Testing
@testable import Neki_iOS

struct QRCodeBrandTests {
    @Test("도메인 자신과 하위 도메인을 대소문자 구분 없이 인식한다", arguments: [
        (QRCodeBrand.life4cut, "api.life4cut.net"),
        (.life4cut, "download.life-4cut.net"),
        (.photoism, "qr.SeoBuk.kr"),
        (.photogray, "pgshort.aprd.io"),
        (.auraPic, "pos.aurapic.co.kr"),
        (.theSayCheese, "thesaycheese.co.kr"),
        (.theSayCheese, "www.thesaycheese.co.kr"),
        (.harufilm, "haru.mx2.co.kr"),
        (.harufilm, "haru4.mx2.co.kr"),
        (.harufilm, "haru12.mx2.co.kr")
    ])
    func supports_brandHosts(brand: QRCodeBrand, host: String) {
        #expect(brand.supports(host: host))
    }

    @Test("이름이 비슷하거나 도메인을 함께 쓰는 다른 호스트는 인식하지 않는다", arguments: [
        (QRCodeBrand.photoism, "seobuk.kr.example.com"),
        (.photoism, "notseobuk.kr"),
        (.harufilm, "mx2.co.kr"),
        (.harufilm, "other.mx2.co.kr"),
        (.harufilm, "haruka.mx2.co.kr"),
        (.harufilm, "haru4.mx2.co.kr.example.com")
    ])
    func supports_rejectsOtherHosts(brand: QRCodeBrand, host: String) {
        #expect(brand.supports(host: host) == false)
    }
}
