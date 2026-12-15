//
//  CollaborationCard.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI

/// 콜라보 한 건을 대표 이미지와 브랜드·이름·기간으로 보여 주는 카드입니다.
struct CollaborationCard: View {
    enum Size {
        /// 두 줄로 늘어놓는 목록용입니다. 폭은 놓인 칸을 따릅니다.
        case medium
        /// 가로로 넘기는 목록용입니다. 폭이 정해져 있고 이름은 한 줄만 보입니다.
        case small
    }

    let collaboration: Collaboration
    /// 배지를 정할 때 기준으로 삼는 한국 날짜입니다.
    let today: KSTDay
    var size: Size = .medium

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CollaborationImage(url: collaboration.imageURL)
                .aspectRatio(Constants.imageAspectRatio, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    if let badge = collaboration.badge(on: today) {
                        CollaborationBadgeLabel(badge: badge, size: size)
                            .padding(10)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 2) {
                Text(collaboration.brand.name)
                    .nekiFontFillingLineHeight(.caption12Medium)
                    .foregroundStyle(.gray500)
                    .lineLimit(1)

                Text(collaboration.name)
                    .nekiFontFillingLineHeight(.body16SemiBold)
                    .foregroundStyle(.gray900)
                    .lineLimit(size == .medium ? 2 : 1)
                    .multilineTextAlignment(.leading)

                Text(collaboration.cardPeriodText)
                    .nekiFontFillingLineHeight(.caption12Medium)
                    .foregroundStyle(.gray300)
                    .lineLimit(1)
            }
        }
        .frame(width: size == .small ? Constants.smallWidth : nil, alignment: .leading)
        .frame(maxWidth: size == .medium ? .infinity : nil, alignment: .leading)
        .contentShape(.rect)
    }
}

/// 카드 이미지 왼쪽 위에 붙는 배지입니다.
private struct CollaborationBadgeLabel: View {
    let badge: CollaborationBadge
    let size: CollaborationCard.Size

    var body: some View {
        Text(badge.text)
            .nekiFontFillingLineHeight(.caption11SemiBold)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, size == .medium ? 4 : 3)
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var backgroundColor: Color {
        switch badge {
        case .new: .primary400.opacity(0.64)
        case .endingSoon, .openingSoon: .black.opacity(0.52)
        }
    }
}

private extension CollaborationCard {
    enum Constants {
        static let imageAspectRatio: CGFloat = 3.0 / 4.0
        static let smallWidth: CGFloat = 140
    }
}

#Preview {
    let collaboration = Collaboration(
        id: 1,
        name: "겨울 눈사람 한정 프레임",
        imageURL: nil,
        brand: CollaborationBrand(id: 1, name: "포토이즘", imageURL: nil),
        status: .ongoing,
        startDate: nil,
        endDate: nil,
        isNew: true
    )
    return HStack(alignment: .top, spacing: 11) {
        CollaborationCard(collaboration: collaboration, today: Date().kstDay)
        CollaborationCard(collaboration: collaboration, today: Date().kstDay, size: .small)
    }
    .padding(20)
}
