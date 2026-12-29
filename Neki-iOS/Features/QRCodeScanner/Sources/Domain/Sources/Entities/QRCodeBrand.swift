//
//  QRCodeBrand.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/6/26.
//

import Foundation


// MARK: - QRCodeBrand + URL Hosts

public enum QRCodeBrand: CustomStringConvertible, Sendable {
    case life4cut
    case photoism
    case photogray
    case photosignature
    case photosignatureCode
    case monoMansion
    case planBStudio
    case harufilm
    case auraPic
    case theSayCheese
    case pixPixLink

    /// 브랜드로 인식할 QR 주소의 호스트 규칙입니다.
    var hostRules: [QRCodeHostRule] {
        switch self {
        case .life4cut: [.domain("life4cut.net"), .domain("life-4cut.net")]
        case .photoism: [.domain("seobuk.kr")]
        case .photogray: [.domain("aprd.io")]
        case .photosignature: [.domain("photoqr3.kr"), .domain("photosignature-viewer.web.app")]
        case .photosignatureCode: [.domain("imagenetworks.web.app")]
        case .monoMansion: [.domain("qr.mono-mansion.com")]
        case .planBStudio: []
        // 다른 서비스도 쓸 수 있는 도메인이라 전체를 허용하지 않습니다.
        case .harufilm: [.numberedSubdomain(prefix: "haru", domain: "mx2.co.kr")]
        case .auraPic: [.domain("aurapic.co.kr")]
        case .theSayCheese: [.domain("thesaycheese.co.kr")]
        case .pixPixLink: [.domain("t.pixpixlink.com")]
        }
    }

    func supports(host: String) -> Bool { hostRules.contains { $0.matches(host) } }
    
    public var description: String {
        switch self {
        case .life4cut: return "인생네컷"
        case .photoism: return "포토이즘"
        case .photogray: return "포토그레이"
        case .photosignature: return "포토시그니처"
        case .photosignatureCode: return "포토시그니처 CODE"
        case .monoMansion: return "모노맨션"
        case .planBStudio: return "플랜비스튜디오"
        case .harufilm: return "하루필름"
        case .auraPic: return "아우라픽"
        case .theSayCheese: return "더세이치즈"
        case .pixPixLink: return "PixPixLink"
        }
    }
}
