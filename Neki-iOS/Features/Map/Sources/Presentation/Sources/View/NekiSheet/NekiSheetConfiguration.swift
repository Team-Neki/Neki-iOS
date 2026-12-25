//
//  NekiSheetConfiguration.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/28/25.
//

import SwiftUI

struct NekiSheetConfiguration: Equatable {
    var detents: Set<NekiSheetDetent>
    var cornerRadius: CGFloat
    var indicatorSize: CGSize
    var indicatorColor: Color
    var backgroundColor: Color
    var shadowColor: Color
    var shadowRadius: CGFloat
    var bottomInset: CGFloat
    /// 시트를 가장 높이 올렸을 때(`large`) 위에 남길 여백입니다.
    var topInset: CGFloat
    /// 시트가 정해진 높이로 움직일 때 쓰는 스프링의 강성입니다.
    var springStiffness: Double
    /// 시트가 정해진 높이로 움직일 때 쓰는 스프링의 감쇠입니다.
    var springDamping: Double
    
    init(
        detents: Set<NekiSheetDetent> = [.large, .fraction(0.305), .fraction(0.134), .hidden],
        cornerRadius: CGFloat = 20,
        indicatorSize: CGSize = .init(width: 40, height: 5),
        indicatorColor: Color = .gray.opacity(0.4),
        backgroundColor: Color = .white,
        shadowColor: Color = .black.opacity(0.1),
        shadowRadius: CGFloat = 10,
        bottomInset: CGFloat = .zero,
        topInset: CGFloat = .zero,
        springStiffness: Double = 300,
        springDamping: Double = 30
    ) {
        self.detents = detents
        self.cornerRadius = cornerRadius
        self.indicatorSize = indicatorSize
        self.indicatorColor = indicatorColor
        self.backgroundColor = backgroundColor
        self.shadowColor = shadowColor
        self.shadowRadius = shadowRadius
        self.bottomInset = bottomInset
        self.topInset = topInset
        self.springStiffness = springStiffness
        self.springDamping = springDamping
    }
    
    /// 시트가 정해진 높이로 움직일 때의 애니메이션입니다.
    var animation: Animation { settlingAnimation(initialVelocity: .zero) }
    
    /// 손잡이를 놓은 뒤 손가락 속도를 이어받아 붙는 애니메이션입니다.
    ///
    /// - Parameter initialVelocity: 남은 거리에 대한 비율로 나타낸 초당 속도
    func settlingAnimation(initialVelocity: Double) -> Animation {
        .interpolatingSpring(stiffness: springStiffness, damping: springDamping, initialVelocity: initialVelocity)
    }
}

struct NekiSheetConfigurationKey: EnvironmentKey {
    typealias Value = NekiSheetConfiguration
    
    static let defaultValue: Value = .init()
}

extension EnvironmentValues {
    var sheetConfiguration: NekiSheetConfiguration {
        get { self[NekiSheetConfigurationKey.self] }
        set { self[NekiSheetConfigurationKey.self] = newValue }
    }
}
