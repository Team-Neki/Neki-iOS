//
//  PhotoShareTarget+.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/1/26.
//

import SwiftUI

extension PhotoShareTarget {
    /// 공유 시트에서 로고 아래에 보이는 이름입니다.
    var displayName: String {
        switch self {
        case .instagramStory: "스토리"
        case .kakaoTalk: "카카오톡"
        }
    }

    /// 공유 시트에 보이는 로고입니다.
    ///
    /// 각 서비스에서 받은 파일을 바꾸지 않고 그대로 넣고, 공유 시트가 시안처럼 둥근 사각형으로 잘라 그립니다.
    var logoImage: ImageResource {
        switch self {
        case .instagramStory: .imgInstagramShare
        case .kakaoTalk: .imgKakaotalkShare
        }
    }

    /// 공유 시트의 로고 자리(56) 가운데에 로고를 그리는 너비입니다.
    ///
    /// 시안의 로고는 자리 안쪽에 여백을 두고 약 50 크기로 보입니다.
    /// 카카오톡 공식 아이콘은 파일에 여백이 없어 50으로 그리고, 인스타그램 로고 파일은 그 여백을 담고 있어 자리 크기 그대로 그립니다.
    var logoWidth: CGFloat {
        switch self {
        case .instagramStory: 56
        case .kakaoTalk: 50
        }
    }
}
