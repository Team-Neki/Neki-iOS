//
//  FontStyleModifier.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/5/26.
//

import SwiftUI

struct FontStyleModifier: ViewModifier {
    public let style: FontStyle
    
    public init(style: FontStyle) {
        self.style = style
    }
    
    private var calculatedLineSpacing: CGFloat { style.lineHeight - style.fontSize }
    private var calculatedTracking: CGFloat { style.letterSpacing }
    
    func body(content: Content) -> some View {
        content
            .font(.custom(style.fontName, size: style.fontSize, relativeTo: style.textStyle))
            .lineSpacing(calculatedLineSpacing)
            .tracking(calculatedTracking)
    }
}

/// 줄마다 스타일의 줄 높이를 꽉 채우는 폰트 스타일 적용입니다.
struct LineHeightFilledFontStyleModifier: ViewModifier {
    let style: FontStyle
    
    /// 스타일의 줄 높이에서 글꼴이 원래 차지하는 한 줄 높이를 뺀 값입니다. 기본 글자 크기로 계산합니다.
    private var lineHeightGap: CGFloat { max(style.lineHeight - UIFont.neki(style).lineHeight, .zero) }
    
    func body(content: Content) -> some View {
        content
            .font(.custom(style.fontName, size: style.fontSize, relativeTo: style.textStyle))
            .lineSpacing(lineHeightGap)
            .tracking(style.letterSpacing)
            .padding(.vertical, lineHeightGap / 2)
    }
}

public extension View {
    /// Neki 폰트 스타일을 적용합니다.
    func nekiFont(_ style: FontStyle) -> some View {
        modifier(FontStyleModifier(style: style))
    }
    
    /// Neki 폰트 스타일을 적용하고, 줄마다 스타일의 줄 높이를 꽉 채웁니다.
    ///
    /// `nekiFont(_:)`는 줄 사이에만 간격을 넣어, 한 줄이면 줄 높이보다 낮고 여러 줄이면 줄 사이가 줄 높이보다 벌어집니다.
    /// 글자가 몇 줄이든 높이가 `줄 수 × 줄 높이`가 되어야 하는 자리에 씁니다.
    func nekiFontFillingLineHeight(_ style: FontStyle) -> some View {
        modifier(LineHeightFilledFontStyleModifier(style: style))
    }
}

public extension Font {
    /// Neki 폰트를 사용합니다.
    ///
    /// - Attention: Neki 스타일을 제외한 폰트만을 사용하려고 할때 유용합니다. 일부 스타일은 누락될 수 있습니다.
    ///     * 줄간격
    ///     * 자간
    static func neki(_ style: FontStyle) -> Self {
        .custom(style.fontName, size: style.fontSize, relativeTo: style.textStyle)
    }
}

public extension UIFont {
    static func neki(_ style: FontStyle) -> UIFont {
        guard let font = UIFont(name: style.fontName, size: style.fontSize) else {
            let weight: UIFont.Weight
            
            if style.fontName.contains("SemiBold") { weight = .semibold }
            else if style.fontName.contains("Bold") { weight = .bold }
            else if style.fontName.contains("Medium") { weight = .medium }
            else { weight = .regular }
            return .systemFont(ofSize: style.fontSize, weight: weight)
        }
        return font
    }
}
