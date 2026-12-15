//
//  CollaborationBannerCarousel.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI

/// 콜라보 탭 위쪽 배너입니다.
///
/// 가운데 카드 양옆으로 앞뒤 배너가 살짝 보이고, 끝없이 이어집니다.
/// 4초마다 다음 배너로 넘어가다가, 손으로 넘기면 이 화면이 다시 만들어질 때까지 저절로 넘어가지 않습니다.
struct CollaborationBannerCarousel: View {
    let banners: [Collaboration]
    let onTap: (Collaboration) -> Void

    /// 가운데에 온 카드의 자리 번호입니다. 같은 배너를 여러 번 되풀이해 늘어놓은 줄에서의 번호입니다.
    @State private var position: Int?
    @State private var isAutoAdvanceStopped: Bool = false
    /// 저절로 넘기는 움직임이 이어지는 동안입니다. 이때 바뀐 자리는 손으로 넘긴 것으로 치지 않습니다.
    @State private var isMovingAutomatically: Bool = false

    init(banners: [Collaboration], onTap: @escaping (Collaboration) -> Void) {
        self.banners = banners
        self.onTap = onTap
        self._position = State(initialValue: Self.homePosition(of: 0, bannerCount: banners.count))
    }

    var body: some View {
        VStack(spacing: 13) {
            cards

            // 배너가 하나뿐이어도 점이 놓일 높이는 그대로 두어, 아래 목록의 자리가 달라지지 않게 합니다.
            pageIndicator
                .opacity(isLooping ? 1 : 0)
        }
        .task(id: isAutoAdvanceStopped) {
            guard isLooping, isAutoAdvanceStopped == false else { return }
            // 처음 넘어가기까지도 4초가 되게 맞춥니다.
            do { try await Task.sleep(for: Constants.autoAdvanceSettleTime) } catch { return }
            await advanceAutomatically()
        }
    }
}

// MARK: - SubViews

private extension CollaborationBannerCarousel {
    @ViewBuilder
    var cards: some View {
        if isLooping {
            loopingCards
        } else if let banner = banners.first {
            // 한 장뿐이면 넘길 곳이 없어, 스크롤 없이 같은 자리에 둡니다.
            BannerCard(collaboration: banner)
                .aspectRatio(Constants.cardAspectRatio, contentMode: .fit)
                .padding(.horizontal, Constants.sideMargin)
                .onTapGesture {
                    onTap(banner)
                }
        }
    }

    var loopingCards: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Constants.cardSpacing) {
                ForEach(0..<positionCount, id: \.self) { position in
                    card(at: position)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $position, anchor: .center)
        .contentMargins(.horizontal, Constants.sideMargin, for: .scrollContent)
        .scrollIndicators(.never)
        // 배너에 끌기 제스처를 따로 붙이면 배너를 짚고 화면을 위아래로 넘길 수 없게 되어, 스크롤이 알려 주는 것만으로 알아챕니다.
        .onChange(of: position) {
            // 저절로 넘긴 것이 아닌데 가운데 카드가 바뀌었으면 손으로 넘긴 것입니다.
            guard isMovingAutomatically == false else { return }
            isAutoAdvanceStopped = true
        }
        .modifier(UserScrollObserver {
            isAutoAdvanceStopped = true
        })
    }

    func card(at position: Int) -> some View {
        BannerCard(collaboration: banners[position % banners.count])
            .aspectRatio(Constants.cardAspectRatio, contentMode: .fit)
            .containerRelativeFrame(.horizontal)
            .visualEffect { content, proxy in
                let distance: CGFloat = Self.distanceFromCenter(of: proxy)
                let scale: CGFloat = 1 - (1 - Constants.sideCardScale) * abs(distance)
                let opacity: Double = 1 - (1 - Constants.sideCardOpacity) * abs(distance)
                // 줄어든 카드가 가운데 카드와 벌어지지 않게, 가운데 쪽 가장자리를 붙잡고 줄입니다.
                let anchor: UnitPoint = distance > .zero ? .leading : .trailing
                return content
                    .scaleEffect(scale, anchor: anchor)
                    .opacity(opacity)
            }
            .onTapGesture {
                cardTapped(at: position)
            }
    }

    var pageIndicator: some View {
        HStack(spacing: 5) {
            ForEach(banners.indices, id: \.self) { index in
                Capsule()
                    .fill(index == currentBannerIndex ? Color.primary500 : Color.gray200)
                    .frame(width: index == currentBannerIndex ? 18 : 6, height: 6)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: currentBannerIndex)
    }
}

// MARK: - Helpers

private extension CollaborationBannerCarousel {
    /// 배너가 둘 이상일 때만 넘기고 되풀이합니다.
    var isLooping: Bool { banners.count > 1 }

    /// 같은 배너 한 벌을 여러 번 되풀이해 늘어놓은 줄의 길이입니다.
    var positionCount: Int { banners.count * Constants.loopCount }

    var currentBannerIndex: Int {
        guard let position, banners.isEmpty == false else { return .zero }
        return position % banners.count
    }

    /// 되풀이한 줄 한가운데에서 `bannerIndex`번째 배너가 놓인 자리입니다. 여기서는 어느 쪽으로도 끝까지 넘기기 어렵습니다.
    static func homePosition(of bannerIndex: Int, bannerCount: Int) -> Int {
        guard bannerCount > 1 else { return .zero }
        return bannerCount * (Constants.loopCount / 2) + bannerIndex
    }

    /// 카드가 가운데에서 얼마나 벗어났는지를 카드 한 장 거리로 나눈 값입니다. 가운데면 0, 바로 옆이면 ±1이고 그 밖은 ±1로 봅니다.
    nonisolated static func distanceFromCenter(of proxy: GeometryProxy) -> CGFloat {
        // 스크롤 영역의 가운데를 카드 자신의 좌표로 받아 견줍니다. 양옆 여백이 좌표에 들어가는지와 상관없이 가운데는 같습니다.
        guard let container = proxy.bounds(of: .scrollView(axis: .horizontal)) else { return .zero }
        let step = proxy.size.width + Constants.cardSpacing
        guard step > .zero else { return .zero }
        return min(max((proxy.size.width / 2 - container.midX) / step, -1), 1)
    }

    func cardTapped(at tappedPosition: Int) {
        guard let position, tappedPosition != position else {
            onTap(banners[tappedPosition % banners.count])
            return
        }
        // 옆에 살짝 보이는 카드를 누르면 열지 않고 그 카드를 가운데로 가져옵니다. 손으로 넘긴 것과 같게 봅니다.
        isAutoAdvanceStopped = true
        withAnimation { self.position = tappedPosition }
    }

    func advanceAutomatically() async {
        defer { isMovingAutomatically = false }
        do {
            while true {
                try await Task.sleep(for: Constants.autoAdvanceInterval - Constants.autoAdvanceSettleTime)
                isMovingAutomatically = true

                // 오래 켜 두어 줄 끝에 가까워졌으면, 같은 배너가 놓인 한가운데 자리로 소리 없이 옮겨 둡니다.
                if let position {
                    let home = Self.homePosition(of: position % banners.count, bannerCount: banners.count)
                    if abs(position - home) >= banners.count * Constants.recenterLoopDistance {
                        self.position = home
                        try await Task.sleep(for: .milliseconds(50))
                    }
                }

                if let current = position {
                    withAnimation(.easeInOut(duration: 0.4)) { position = current + 1 }
                }
                // 넘어가는 움직임이 끝난 뒤부터 다시, 자리가 바뀌면 손으로 넘긴 것으로 봅니다.
                try await Task.sleep(for: Constants.autoAdvanceSettleTime)
                isMovingAutomatically = false
            }
        } catch {
            return
        }
    }
}

// MARK: - UserScrollObserver

/// 손으로 배너를 끌기 시작하면 알려 줍니다. 넘기다 만 채 붙잡고 있어도 알 수 있습니다.
///
/// iOS 18부터 쓸 수 있는 방법이라, 그 전 버전에서는 가운데 카드가 바뀐 것으로만 알아챕니다.
private struct UserScrollObserver: ViewModifier {
    let onUserScroll: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, newPhase in
                guard newPhase == .interacting else { return }
                onUserScroll()
            }
        } else {
            content
        }
    }
}

// MARK: - BannerCard

/// 배너 한 장입니다. 이미지 아래쪽을 어둡게 덮고 그 위에 브랜드·이름·기간을 가운데로 맞춰 적습니다.
private struct BannerCard: View {
    let collaboration: Collaboration

    var body: some View {
        CollaborationImage(url: collaboration.imageURL)
            .overlay {
                LinearGradient(
                    colors: [.black.opacity(0), .black.opacity(0.75)],
                    startPoint: UnitPoint(x: 0.5, y: 146.0 / 367.0),
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: .zero) {
                    Text(collaboration.brand.name)
                        .nekiFontFillingLineHeight(.caption12SemiBold)
                        .foregroundStyle(.gray50)
                        .lineLimit(1)

                    Text(collaboration.name)
                        .nekiFontFillingLineHeight(.title20Bold)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.top, 2)

                    Text(collaboration.bannerPeriodText)
                        .nekiFontFillingLineHeight(.body14Medium)
                        .foregroundStyle(.gray50)
                        .lineLimit(1)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 25)
                .padding(.bottom, 24)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(.rect)
    }
}

// MARK: - Placeholder

extension CollaborationBannerCarousel {
    /// 배너를 받는 동안 배너와 같은 크기로 자리를 잡아 두는 빈 카드입니다.
    struct Placeholder: View {
        var body: some View {
            VStack(spacing: 13) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray50)
                    .aspectRatio(Constants.cardAspectRatio, contentMode: .fit)
                    .padding(.horizontal, Constants.sideMargin)

                Color.clear
                    .frame(height: 6)
            }
        }
    }
}

private extension CollaborationBannerCarousel {
    enum Constants {
        /// 화면 양옆에 남기는 폭입니다. 이 안으로 앞뒤 카드가 살짝 보입니다.
        static let sideMargin: CGFloat = 50
        static let cardSpacing: CGFloat = 10
        static let cardAspectRatio: CGFloat = 3.0 / 4.0
        /// 옆 카드의 크기와 불투명도입니다. 가운데 카드가 1일 때의 비율입니다.
        static let sideCardScale: CGFloat = 254.0 / 275.0
        static let sideCardOpacity: CGFloat = 0.55
        static let autoAdvanceInterval: Duration = .seconds(4)
        /// 저절로 넘어가는 움직임이 끝나기까지 넉넉히 잡은 시간입니다.
        static let autoAdvanceSettleTime: Duration = .milliseconds(600)
        /// 배너 한 벌을 되풀이해 늘어놓는 횟수입니다.
        static let loopCount: Int = 1000
        /// 한가운데에서 이만큼 되풀이한 거리 넘게 벗어나면 한가운데로 되돌립니다.
        static let recenterLoopDistance: Int = 100
    }
}
