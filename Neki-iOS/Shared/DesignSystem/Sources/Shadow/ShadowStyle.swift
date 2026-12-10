//
//  ShadowStyle.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 10/22/26.
//

import SwiftUI

/// Neki 그림자 스타일입니다.
///
/// Figma 효과 스타일과 같은 그림자를 그립니다.
/// Figma의 블러는 SwiftUI 그림자 반경의 두 배로 퍼지므로, 반경은 Figma 블러의 절반으로 둡니다.
public enum ShadowStyle {
    /// 화면 위에 떠 있는 버튼과 검색 필드의 그림자입니다.
    ///
    /// - Figma: `btn_shadow` (#00000040, X 0, Y 2, 블러 8)
    case button
    /// 화면 오른쪽 아래에 떠 있는 플로팅 버튼의 그림자입니다.
    ///
    /// - Figma: `floating_shadow` (#00000052, X 0, Y 0, 블러 16)
    case floating
    /// 버튼에서 펼쳐지는 메뉴의 그림자입니다.
    ///
    /// - Figma: `dropdown_shadow` (#00000033, X 0, Y 0, 블러 5)
    case dropdown

    var color: Color {
        switch self {
        case .button: .black.opacity(0.25)
        case .floating: .black.opacity(0.32)
        case .dropdown: .black.opacity(0.2)
        }
    }

    var radius: CGFloat {
        switch self {
        case .button: 4
        case .floating: 8
        case .dropdown: 2.5
        }
    }

    var x: CGFloat {
        switch self {
        case .button, .floating, .dropdown: .zero
        }
    }

    var y: CGFloat {
        switch self {
        case .button: 2
        case .floating, .dropdown: .zero
        }
    }
}
