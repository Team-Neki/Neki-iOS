//
//  CollaborationHomeView.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI
import ComposableArchitecture

struct CollaborationHomeView: View {
    let store: StoreOf<CollaborationHomeFeature>

    /// 브랜드 칩 줄에 오른쪽으로 더 넘길 칩이 남았는지입니다.
    @State private var hasMoreBrandChips: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: .zero) {
                bannerSection

                sectionHeader

                brandChips
                    .padding(.top, 16)

                collaborationList
                    .padding(.top, 16)
            }
            .padding(.bottom, Constants.tabBarClearance)
        }
        .scrollIndicators(.never)
        .refreshable { await store.send(.refresh).finish() }
        .background(.white)
        .nekiToolbar(
            left: { NekiToolBar.textLeft("콜라보") },
            right: { NekiToolBar.items {
                Button {
                    store.send(.notificationButtonTapped)
                } label: {
                    Image(.iconBellFill)
                }
            } }
        )
        // 화면이 가려져도 받던 요청이 끊기지 않게, 끝나기를 기다리지 않고 보냅니다.
        .onAppear { store.send(.onAppear) }
    }
}

// MARK: - SubViews

private extension CollaborationHomeView {
    @ViewBuilder
    var bannerSection: some View {
        if store.hasLoadedBanners == false {
            // 배너를 받는 동안 같은 크기의 자리를 잡아 두어, 배너가 들어올 때 아래 목록이 밀리지 않게 합니다.
            CollaborationBannerCarousel.Placeholder()
                .padding(.bottom, Constants.bannerBottomSpacing)
        } else if store.banners.isEmpty {
            Color.clear
                .frame(height: Constants.topSpacingWithoutBanner)
        } else {
            CollaborationBannerCarousel(banners: store.banners) { banner in
                store.send(.bannerTapped(banner))
            }
            // 배너 구성이 바뀌면 넘기던 자리를 버리고 처음부터 다시 시작합니다.
            .id(store.banners.map(\.id))
            .padding(.bottom, Constants.bannerBottomSpacing)
        }
    }

    var sectionHeader: some View {
        HStack(spacing: .zero) {
            Text("전체 콜라보 소식")
                .nekiFontFillingLineHeight(.title18Bold)
                .foregroundStyle(.gray900)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                store.send(.moreButtonTapped)
            } label: {
                HStack(spacing: 2) {
                    Text("더보기")
                        .nekiFontFillingLineHeight(.body14SemiBold)
                        .foregroundStyle(.gray500)

                    Image(.iconArrowRight16)
                }
                // 누를 수 있는 범위를 제목 줄 높이만큼, 왼쪽으로 조금 더 넓힙니다.
                .frame(minHeight: FontStyle.title18Bold.lineHeight)
                .padding(.leading, 12)
                .contentShape(.rect)
            }
        }
        .padding(.horizontal, Constants.horizontalPadding)
    }

    var brandChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                Button("전체") {
                    store.send(.allBrandsChipTapped)
                }
                .buttonStyle(.nekiChip(isHighlighted: store.selectedBrandIDs.isEmpty, shape: .capsule, appearance: .outlined))

                ForEach(store.brandChips) { brand in
                    Button(brand.name) {
                        store.send(.brandChipTapped(brand.id))
                    }
                    .buttonStyle(.nekiChip(isHighlighted: store.selectedBrandIDs.contains(brand.id), shape: .capsule, appearance: .outlined))
                }
            }
            .onGeometryChange(for: Bool.self) { proxy in
                // 칩 줄의 오른쪽 끝이 화면에 보이는 범위(오른쪽 여백 제외)를 넘는지 봅니다.
                guard let visibleBounds = proxy.bounds(of: .scrollView(axis: .horizontal)) else { return false }
                return proxy.size.width > visibleBounds.maxX - Constants.horizontalPadding + 1
            } action: { hasMoreBrandChips in
                self.hasMoreBrandChips = hasMoreBrandChips
            }
        }
        .scrollIndicators(.never)
        .contentMargins(.horizontal, Constants.horizontalPadding, for: .scrollContent)
        .overlay(alignment: .trailing) {
            // 오른쪽으로 칩이 더 있으면 끝을 흐리게 덮습니다. 끝까지 넘기면 마지막 칩이 가려지지 않게 걷어 냅니다.
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0), location: 0),
                    .init(color: .white, location: 0.9375)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 55)
            .opacity(hasMoreBrandChips ? 1 : 0)
            .animation(.easeInOut(duration: 0.15), value: hasMoreBrandChips)
            .allowsHitTesting(false)
        }
    }

    var collaborationList: some View {
        Group {
            if store.isListEmpty {
                CollaborationEmptyView(description: "콜라보 소식이 없어요.")
                    .padding(.vertical, Constants.emptyViewVerticalPadding)
            } else {
                collaborationGrid
            }
        }
        .frame(maxWidth: .infinity, minHeight: store.visibleCollaborations.isEmpty ? Constants.emptyListMinHeight : nil, alignment: .top)
        .nekiLoading(isPresented: store.isListLoading, style: .inline)
    }

    var collaborationGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: Constants.gridColumnSpacing, alignment: .top),
                GridItem(.flexible(), alignment: .top)
            ],
            spacing: Constants.gridRowSpacing
        ) {
            Section {
                ForEach(store.visibleCollaborations) { collaboration in
                    Button {
                        store.send(.cardTapped(collaboration))
                    } label: {
                        CollaborationCard(collaboration: collaboration, today: store.today)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        // 지연 그리드라 화면 근처에 온 카드만 불립니다. 끝 근처 카드가 나타나면 다음 페이지를 부릅니다.
                        guard store.paginationTriggerIDs.contains(collaboration.id) else { return }
                        store.send(.loadMore)
                    }
                }
            } footer: {
                if store.hasNextPage {
                    // 다음 페이지를 받지 못했을 때, 목록 끝으로 다시 내려오면 한 번 더 받게 하는 자리입니다.
                    Color.clear
                        .frame(height: 1)
                        .onAppear { store.send(.loadMore) }
                }
            }
        }
        .padding(.horizontal, Constants.horizontalPadding)
    }
}

private extension CollaborationHomeView {
    enum Constants {
        static let horizontalPadding: CGFloat = 20
        /// 배너 아래 점과 목록 제목 사이입니다.
        static let bannerBottomSpacing: CGFloat = 50
        /// 배너가 없을 때 제목 줄과 목록 제목 사이입니다.
        static let topSpacingWithoutBanner: CGFloat = 16
        static let gridColumnSpacing: CGFloat = 11
        static let gridRowSpacing: CGFloat = 24
        static let emptyViewVerticalPadding: CGFloat = 60
        /// 목록이 비어 있을 때 안내나 로딩 표시가 놓일 최소 높이입니다.
        static let emptyListMinHeight: CGFloat = 240
        /// 화면 아래에 떠 있는 탭바에 마지막 줄이 가려지지 않게 두는 여백입니다.
        static let tabBarClearance: CGFloat = 76
    }
}

#Preview {
    NavigationStack {
        CollaborationHomeView(store: .init(initialState: CollaborationHomeFeature.State(), reducer: { CollaborationHomeFeature() }))
    }
}
