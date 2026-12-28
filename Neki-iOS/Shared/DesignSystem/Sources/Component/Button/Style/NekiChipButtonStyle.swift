//
//  NekiChipButtonStyle.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/2/26.
//

import SwiftUI

public struct NekiChipButtonStyle: ButtonStyle {
    public enum Style { case normal, dropdown }
    public enum Shape { case roundedRectangle, capsule }
    /// 칩을 칠하는 방식입니다.
    public enum Appearance {
        /// 옅은 회색으로 채우고, 고르면 짙은 회색으로 채웁니다.
        case filled
        /// 흰 바탕에 테두리를 두르고, 고르면 테두리 없이 짙게 채웁니다.
        case outlined
    }
    
    let isHighlighted: Bool
    let style: Style
    let shape: Shape
    var appearance: Appearance = .filled
    
    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.label
            
            if case .dropdown = style {
                Image(.iconChipDown)
            }
        }
        .frame(height: 20)
        .nekiFont(appearance == .outlined ? .body14SemiBold : .body14Medium)
        .padding(.leading, horizontalPadding)
        .padding(.trailing, style == .dropdown ? 8 : horizontalPadding)
        .padding(.vertical, appearance == .outlined ? 8 : 7)
        .background(backgroundColor)
        .foregroundStyle(foregroundColor)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay {
            if appearance == .outlined, isHighlighted == false {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(.gray75, lineWidth: 1)
            }
        }
    }
    
    private var cornerRadius: CGFloat { shape == .roundedRectangle ? 12 : 999 }
    
    /// 테두리형은 테두리 1pt를 안쪽 여백에 포함해 셉니다.
    private var horizontalPadding: CGFloat { appearance == .outlined ? 15 : 12 }
    
    private var backgroundColor: Color {
        switch appearance {
        case .filled: isHighlighted ? .gray800 : .gray50
        case .outlined: isHighlighted ? .gray900 : .white
        }
    }
    
    private var foregroundColor: Color {
        switch appearance {
        case .filled: isHighlighted ? .white : .gray700
        case .outlined: isHighlighted ? .white : .gray600
        }
    }
}


// MARK: - NekiChipButtonStyle + Accessor

public extension ButtonStyle where Self == NekiChipButtonStyle {
    static func nekiChip(
        isHighlighted: Bool,
        shape: NekiChipButtonStyle.Shape = .roundedRectangle,
        style: NekiChipButtonStyle.Style = .normal,
        appearance: NekiChipButtonStyle.Appearance = .filled
    ) -> NekiChipButtonStyle {
        NekiChipButtonStyle(isHighlighted: isHighlighted, style: style, shape: shape, appearance: appearance)
    }
}

public extension PrimitiveButtonStyle {
    static func nekiChip(
        isHighlighted: Bool,
        shape: NekiChipButtonStyle.Shape = .roundedRectangle,
        style: NekiChipButtonStyle.Style = .normal,
        appearance: NekiChipButtonStyle.Appearance = .filled
    ) -> NekiChipButtonStyle {
        NekiChipButtonStyle(isHighlighted: isHighlighted, style: style, shape: shape, appearance: appearance)
    }
}
