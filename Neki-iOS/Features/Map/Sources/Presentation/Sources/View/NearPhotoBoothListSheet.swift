//
//  NearPhotoBoothListSheet.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/8/26.
//

import SwiftUI
import ComposableArchitecture
import Kingfisher

struct NearPhotoBoothListSheet: View {
    @Environment(\.nekiSheetScrollStateHandler) private var sheetScrollStateHandler
    @Bindable var store: StoreOf<PhotoBoothListFeature>
    @Namespace private var tabNamespace
    @State private var isVerticalScrollAtTop: Bool = true
    @State private var favoriteButtonOverrides: [PhotoBooth.ID: Bool] = [:]
    @State private var pendingFavoriteRemovalIDs: Set<PhotoBooth.ID> = []
    @State private var pendingFavoriteRemovalBooths: IdentifiedArrayOf<PhotoBooth> = []
    @State private var favoriteRemovalReferenceBooths: IdentifiedArrayOf<PhotoBooth> = []
    @State private var delayedFavoriteTasks: [PhotoBooth.ID: Task<Void, Never>] = [:]
    
    private let brandNameFormatter = PhotoBoothNameFormatter()

    private enum Constants {
        static let verticalScrollCoordinateSpaceName = "NearPhotoBoothListSheet.VerticalScroll"
        static let scrollTopThreshold: CGFloat = -1
        /// 시트 손잡이(24pt)와 검색 결과 첫 줄 사이의 간격입니다.
        static let searchResultTopPadding: CGFloat = 4
        static let searchResultSectionSpacing: CGFloat = 4
        /// 검색 결과가 없다는 안내 위의 여백입니다. 칩 줄 아래 간격과 별도로 둡니다.
        static let emptySearchResultTopPadding: CGFloat = 50
    }

    private enum FavoriteRemovalEffect {
        static let delay: Duration = .milliseconds(260)
        static let overrideResetDelay: Duration = .milliseconds(400)
        static let scale: CGFloat = 0.98

        static var animation: Animation { .spring(response: 0.28, dampingFraction: 0.58) }

        static var transition: AnyTransition { .opacity.combined(with: .scale(scale: scale)) }
    }
    
    init(store: StoreOf<PhotoBoothListFeature>) { self.store = store }
    
    var body: some View {
        VStack(spacing: .zero) {
            // 검색 결과의 개수와 `브랜드` 칩은 목록을 스크롤해도 자리를 지킵니다.
            if isSearchResultHeaderPresented {
                searchResultHeader
            }

            listScrollView
        }
        .onChange(of: store.isSearchResultPresented) { _, _ in
            // 목록을 통째로 갈아 끼우면 스크롤이 맨 위로 돌아가므로 시트가 아는 위치도 함께 맞춥니다.
            isVerticalScrollAtTop = true
            sheetScrollStateHandler.updateIsAtTop(true)
        }
        .modifier(SearchResultLoadingModifier(
            isSearchResultPresented: store.isSearchResultPresented,
            isLoading: isSearchResultLoading
        ))
        .sheet(isPresented: $store.isSearchResultBrandFilterSheetPresented) {
            PhotoBoothBrandFilterSheet(store: store)
        }
        .onDisappear {
            delayedFavoriteTasks.values.forEach { $0.cancel() }
            delayedFavoriteTasks.removeAll()
            pendingFavoriteRemovalIDs.removeAll()
            pendingFavoriteRemovalBooths.removeAll()
            favoriteRemovalReferenceBooths.removeAll()
            favoriteButtonOverrides.removeAll()
            isVerticalScrollAtTop = true
            sheetScrollStateHandler.updateIsAtTop(true)
        }
    }
}


// MARK: - NearPhotoBoothListSheet + Subviews

private extension NearPhotoBoothListSheet {
    var listScrollView: some View {
        ScrollView(.vertical) {
            verticalScrollTopReader

            if store.isSearchResultPresented {
                searchResultPhotoBoothListSection
            } else {
                photoBoothBrandFilterOptionsSection

                VStack(spacing: 12) {
                    listTabBar

                    Group {
                        switch store.selectedTab {
                        case .nearby:
                            nearByPhotoBoothListSection
                        case .favorite:
                            favoritePhotoBoothListSection
                        }
                    }
                }
            }
        }
        .coordinateSpace(name: Constants.verticalScrollCoordinateSpaceName)
        .onPreferenceChange(NearPhotoBoothListScrollOffsetPreferenceKey.self) { offset in
            updateVerticalScrollTopState(offset)
        }
    }

    var verticalScrollTopReader: some View {
        GeometryReader { proxy in
            Color.clear
                .preference(
                    key: NearPhotoBoothListScrollOffsetPreferenceKey.self,
                    value: proxy.frame(in: .named(Constants.verticalScrollCoordinateSpaceName)).minY
                )
        }
        .frame(height: .zero)
    }

    var photoBoothBrandFilterOptionsSection: some View {
        Section {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 2) {
                    ForEach(store.selectableBrands, id: \.self) { brand in
                        filterCell(brand)
                    }
                }
            }
            .scrollIndicators(.never)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollDisabled(false)
        } header: {
            HStack(spacing: .zero) {
                Text("네컷 사진 브랜드")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 20)
                    .padding(.top, 4)
                    .nekiFont(.title18Bold)
                
                Button {
                    store.send(.didTapBrandReorderButton)
                } label: {
                    Text("편집")
                        .nekiFont(.body14Medium)
                        .foregroundStyle(.gray600)
                }
                .padding(.top, 4)
                .padding(.trailing, 20)
            }
        }
    }
    
    @ViewBuilder
    func filterCell(_ brand: PhotoBoothBrand) -> some View {
        let isSelected: Bool = store.filteredBrands.contains(brand)
        let brandNameStyle: FontStyle = isSelected ? .body14SemiBold : .body14Medium
        
        Button {
            store.send(.selectFilterOption(brand))
        } label: {
            VStack(spacing: 8) {
                KFImage(brand.imageURL)
                    .resizable()
                    .onFailureImage(.imgDefaultBrandOriginal)
                    .frame(width: 56, height: 56)
                    .clipShape(.circle)
                    .overlay {
                        ZStack {
                            Circle()
                                .fill(isSelected ? .primary400.opacity(0.5) : .clear)
                            
                            if isSelected {
                                Image(.iconCheckmarkWhite)
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                
                Text(brandNameFormatter.format(brand: brand))
                    .font(.neki(brandNameStyle))
                    .tracking(brandNameStyle.letterSpacing)
                    .foregroundStyle(isSelected ? .primary400 : .gray900)
                    .lineLimit(2)
                    .lineSpacing(4)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 56)
            .padding(.horizontal, 5)
            .padding(.bottom, 48)
        }
    }
    
    var listTabBar: some View {
        HStack(spacing: 0) {
            ForEach(PhotoBoothListFeature.ListTab.allCases) { tab in
                let isSelected = store.selectedTab == tab
                
                Button {
                    store.send(.selectTab(tab), animation: .easeInOut(duration: 0.2))
                } label: {
                    HStack(spacing: 2) {
                        Image(tab == .nearby ? .iconPinClip : .iconDoubleHeart)
                            .resizable()
                            .frame(width: 20, height: 20)
                            .saturation(isSelected ? 1 : 0)
                        
                        Text(tab.title)
                            .nekiFont(.body14SemiBold)
                            .foregroundStyle(isSelected ? .gray800 : .gray500)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(.white)
                                .matchedGeometryEffect(id: "selectedPhotoBoothListTab", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .clipShape(.rect(cornerRadius: 8))
            }
        }
        .padding(4)
        .background(.gray50)
        .clipShape(.rect(cornerRadius: 8))
        .padding(.horizontal, 20)
    }

    var nearByPhotoBoothListSection: some View {
        Section {
            if store.visibleBooths.isEmpty {
                unavailableView("지금 보고 있는 곳에는 네컷 사진관이 없어요\n지도를 살짝 옮겨볼까요?")
            } else {
                LazyVStack(alignment: .leading, spacing: .zero) {
                    ForEach(store.visibleBooths) { photoBooth in
                        photoBoothCell(photoBooth)
                            .transition(Self.FavoriteRemovalEffect.transition)
                    }
                }
                .animation(Self.FavoriteRemovalEffect.animation, value: store.visibleBooths.map(\.id))
            }
        }
        .frame(maxHeight: .infinity)
    }
    
    var favoritePhotoBoothListSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                favoriteBoothsListHeader

                if displayedFavoriteBooths.isEmpty {
                    unavailableView("저장한 포토부스가 없어요.")
                } else {
                    LazyVStack(alignment: .leading, spacing: .zero) {
                        ForEach(displayedFavoriteBooths) { photoBooth in
                            photoBoothCell(photoBooth)
                                .transition(Self.FavoriteRemovalEffect.transition)
                        }
                    }
                    .animation(Self.FavoriteRemovalEffect.animation, value: displayedFavoriteBoothIDs)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// 검색 결과의 개수와 `브랜드` 칩입니다. 목록과 달리 스크롤하지 않습니다.
    var searchResultHeader: some View {
        VStack(alignment: .leading, spacing: Constants.searchResultSectionSpacing) {
            searchResultBoothCountText
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)

            // 결과에 브랜드가 하나도 없으면 시트를 열어도 고를 게 없으므로 칩을 두지 않습니다.
            if store.selectableBrands.isEmpty == false {
                searchResultBrandFilterChipRow
            } else if store.visibleBooths.isEmpty {
                // 결과가 0곳이면 칩은 숨기되 자리는 남겨, 결과 없음 안내가 칩이 있을 때와 같은 위치에 오게 합니다.
                searchResultBrandFilterChipRow
                    .hidden()
            }
        }
        .padding(.top, Constants.searchResultTopPadding)
    }

    /// 검색 결과를 탭 없이 목록으로 노출합니다. 개수와 `브랜드` 칩은 스크롤하지 않도록 ``searchResultHeader``에 둡니다.
    ///
    /// 결과를 조회하는 동안에는 개수와 칩까지 비워 두고, 로딩 인디케이터는 시트 목록 영역 전체에 겁니다.
    /// 조회가 실패하면 검색 화면과 같은 실패 문구를, 결과가 없으면 검색 화면과 같은 결과 없음 아이콘을 보여 줍니다.
    @ViewBuilder
    var searchResultPhotoBoothListSection: some View {
        switch store.searchResultPhase {
        case .loading:
            EmptyView()

        case let .failure(failure):
            SearchResultFailureView(failure: failure)

        case .loaded:
            if store.visibleBooths.isEmpty {
                PhotoBoothSearchMessageView(
                    image: .iconNoResult,
                    title: "이 주변에는 아직 포토부스가 없어요.\n다른 곳을 검색해보세요!"
                )
                .frame(maxWidth: .infinity)
                .padding(.top, Constants.searchResultSectionSpacing + Constants.emptySearchResultTopPadding)
            } else {
                LazyVStack(alignment: .leading, spacing: .zero) {
                    ForEach(store.visibleBooths) { photoBooth in
                        photoBoothCell(photoBooth)
                    }
                }
                .padding(.top, Constants.searchResultSectionSpacing)
            }
        }
    }

    var searchResultBoothCountText: some View {
        Text(searchResultBoothCountTitle)
            .nekiFont(.body14Medium)
            .foregroundStyle(.gray400)
    }

    /// 개수만 굵은 서체와 진한 색으로 강조한 검색 결과 개수 문구입니다.
    var searchResultBoothCountTitle: AttributedString {
        var count = AttributedString("\(store.visibleBooths.count)")
        count.font = .neki(.body14SemiBold)
        count.foregroundColor = Color.gray600
        return count + AttributedString("곳의 포토부스를 찾았어요.")
    }

    /// 브랜드 필터 바텀시트를 여는 칩입니다.
    ///
    /// 고른 브랜드가 없으면 `브랜드`, 있으면 첫 브랜드 이름(둘 이상이면 나머지 개수까지)을 적고 첫 브랜드 이름을 강조색으로 칠합니다.
    var searchResultBrandFilterChipRow: some View {
        HStack(spacing: .zero) {
            Button {
                store.send(.didTapSearchResultBrandFilterChip)
            } label: {
                searchResultBrandFilterChipLabel
            }
            .buttonStyle(SearchResultBrandFilterChipStyle())

            Spacer(minLength: .zero)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    /// 브랜드 필터 칩의 문구입니다. 고른 브랜드가 있으면 첫 브랜드 이름만 강조색으로 칠하고, 나머지 개수는 칩의 기본 색으로 둡니다.
    var searchResultBrandFilterChipLabel: Text {
        var title = AttributedString(store.searchResultBrandFilterChipTitle)
        if let brandName = store.searchResultBrandFilterChipBrandName,
           let brandNameRange = title.range(of: brandName) {
            title[brandNameRange].foregroundColor = Color.primary500
        }
        return Text(title)
    }

    var favoriteBoothsListHeader: some View {
        HStack(alignment: .center) {
            HStack(spacing: 0) {
                Text("저장한 포토부스 총 ")
                    .nekiFont(.body14Medium)
                    .foregroundStyle(.gray300)

                Text("\(store.favoriteBoothCount)")
                    .nekiFont(.body14SemiBold)
                    .foregroundStyle(.gray400)

                Text("곳")
                    .nekiFont(.body14Medium)
                    .foregroundStyle(.gray300)
            }
            
            Spacer()
            
            HStack(spacing: 8) {
                Button {
                    store.send(.selectFavoriteSortOrder(.saved))
                } label: {
                    Text("저장순")
                        .foregroundStyle(store.favoriteSortOrder == .saved ? .gray700 : .gray300)
                        .nekiFont(store.favoriteSortOrder == .saved ? .caption12SemiBold : .caption12Regular)
                        .frame(width: 38, height: 22)
                }
                
                Rectangle()
                    .foregroundStyle(.gray75)
                    .frame(width: 1)
                    .fixedSize()
                
                Button {
                    store.send(.selectFavoriteSortOrder(.distance))
                } label: {
                    Text("거리순")
                        .foregroundStyle(store.favoriteSortOrder == .distance ? .gray700 : .gray300)
                        .nekiFont(store.favoriteSortOrder == .distance ? .caption12SemiBold : .caption12Regular)
                        .frame(width: 38, height: 22)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    func photoBoothCell(_ photoBooth: PhotoBooth) -> some View {
        HStack(spacing: 16) {
            KFImage(photoBooth.brand.imageURL)
                .resizable()
                .onFailureImage(.imgDefaultBrandOriginal)
                .cancelOnDisappear(true)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.gray75, lineWidth: 0.5) }
            
            VStack(alignment: .leading, spacing: 6) {
                Text(photoBooth.brand.name)
                    .nekiFont(.title18SemiBold)
                    .foregroundStyle(.gray900)
                    .lineLimit(1)
                
                HStack(spacing: 6) {
                    Text(photoBooth.name)
                        .nekiFont(.body14Medium)
                        .foregroundStyle(.gray600)
                        .lineLimit(1)

                    photoBoothDistanceLabel(photoBooth)
                }
            }
            
            Spacer()
            
            Button {
                handleFavoriteButtonTap(photoBooth)
            } label: {
                Image(isFavoritePresented(for: photoBooth) ? .iconHeart24Fill : .iconHeart24Gray)
            }
            .buttonStyle(.plain)
            .disabled(pendingFavoriteRemovalIDs.contains(photoBooth.id))
        }
        .contentShape(.rect)
        .onTapGesture { store.send(.didTapBooth(photoBooth)) }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    func photoBoothDistanceLabel(_ photoBooth: PhotoBooth) -> some View {
        // 지역 목록은 조회할 때의 사용자 위치로 앱이 잰 거리, 즐겨찾기는 사용자 위치 기준 거리를 사용합니다.
        // 검색 결과는 서버가 검색 기준 좌표로 잰 거리를 쓰되, 위치를 모른 채 검색했으면 표기하지 않습니다.
        let usesUserLocation = store.isSearchResultPresented == false && store.selectedTab == .favorite
        let source = usesUserLocation ? store.favoriteSortCoordinate : nil
        let measuredDistance: GeographicDistance?
        if usesUserLocation {
            measuredDistance = source.flatMap { _ in store.favoriteDistances[photoBooth.coordinate] }
        } else if store.isSearchResultPresented, store.isSearchResultDistanceVisible == false {
            measuredDistance = nil
        } else {
            measuredDistance = photoBooth.nearbyDistance
        }

        return PhotoBoothDistanceLabel(
            coordinate: photoBooth.coordinate,
            source: source,
            measuredDistance: measuredDistance
        )
        .equatable()
    }

    func unavailableView(_ message: String) -> some View {
        VStack(alignment: .center, spacing: 12) {
            Image(.iconPlace)
            
            Text(message)
                .nekiFont(.body16Medium)
                .foregroundStyle(.gray500)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 375, alignment: .center)
    }

    func isFavoritePresented(for photoBooth: PhotoBooth) -> Bool {
        favoriteButtonOverrides[photoBooth.id] ?? photoBooth.isFavorite
    }

    /// 검색 결과를 보여 줄 부스 목록을 조회하는 중인지 여부입니다.
    var isSearchResultLoading: Bool {
        store.isSearchResultPresented && store.searchResultPhase == .loading
    }

    /// 검색 결과의 개수와 `브랜드` 칩을 목록 위에 둘지 여부입니다. 조회하는 동안이나 실패했을 때는 두지 않습니다.
    var isSearchResultHeaderPresented: Bool {
        store.isSearchResultPresented && store.searchResultPhase == .loaded
    }

    func handleFavoriteButtonTap(_ photoBooth: PhotoBooth) {
        guard photoBooth.isFavorite else {
            store.send(.didTapFavorite(photoBooth), animation: Self.FavoriteRemovalEffect.animation)
            return
        }

        favoriteButtonOverrides[photoBooth.id] = false

        guard store.selectedTab == .favorite else {
            store.send(.didTapFavorite(photoBooth), animation: Self.FavoriteRemovalEffect.animation)
            resetFavoriteButtonOverride(photoBooth.id, after: Self.FavoriteRemovalEffect.overrideResetDelay)
            return
        }

        guard pendingFavoriteRemovalIDs.contains(photoBooth.id) == false else { return }
        if favoriteRemovalReferenceBooths.isEmpty {
            favoriteRemovalReferenceBooths = store.visibleFavoriteBooths
        }
        if pendingFavoriteRemovalBooths[id: photoBooth.id] == nil {
            pendingFavoriteRemovalBooths.append(photoBooth)
        }
        pendingFavoriteRemovalIDs.insert(photoBooth.id)
        store.send(.didTapFavorite(photoBooth), animation: Self.FavoriteRemovalEffect.animation)
        delayedFavoriteTasks[photoBooth.id]?.cancel()
        delayedFavoriteTasks[photoBooth.id] = Task { @MainActor in
            try? await Task.sleep(for: Self.FavoriteRemovalEffect.delay)
            guard Task.isCancelled == false else { return }
            withAnimation(Self.FavoriteRemovalEffect.animation) {
                pendingFavoriteRemovalIDs.remove(photoBooth.id)
                pendingFavoriteRemovalBooths.remove(id: photoBooth.id)
                favoriteButtonOverrides[photoBooth.id] = nil
                if pendingFavoriteRemovalIDs.isEmpty {
                    favoriteRemovalReferenceBooths.removeAll()
                }
            }
            delayedFavoriteTasks[photoBooth.id] = nil
        }
    }

    func resetFavoriteButtonOverride(_ id: PhotoBooth.ID, after delay: Duration) {
        delayedFavoriteTasks[id]?.cancel()
        delayedFavoriteTasks[id] = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard Task.isCancelled == false else { return }
            favoriteButtonOverrides[id] = nil
            delayedFavoriteTasks[id] = nil
        }
    }

    var displayedFavoriteBooths: [PhotoBooth] {
        guard pendingFavoriteRemovalIDs.isEmpty == false else { return Array(store.visibleFavoriteBooths) }

        let referenceBooths = favoriteRemovalReferenceBooths.isEmpty
            ? store.visibleFavoriteBooths
            : favoriteRemovalReferenceBooths
        var displayedBooths: [PhotoBooth] = []

        referenceBooths.forEach { photoBooth in
            if let visibleBooth = store.visibleFavoriteBooths[id: photoBooth.id] {
                displayedBooths.append(visibleBooth)
            } else if pendingFavoriteRemovalIDs.contains(photoBooth.id),
                      let pendingBooth = pendingFavoriteRemovalBooths[id: photoBooth.id] {
                displayedBooths.append(pendingBooth)
            }
        }

        store.visibleFavoriteBooths.forEach { photoBooth in
            if referenceBooths[id: photoBooth.id] == nil { displayedBooths.append(photoBooth) }
        }

        return displayedBooths
    }

    var displayedFavoriteBoothIDs: [PhotoBooth.ID] {
        displayedFavoriteBooths.map(\.id)
    }

    func updateVerticalScrollTopState(_ offset: CGFloat) {
        let isAtTop = offset >= Constants.scrollTopThreshold
        guard isVerticalScrollAtTop != isAtTop else { return }
        isVerticalScrollAtTop = isAtTop
        sheetScrollStateHandler.updateIsAtTop(isAtTop)
    }
}


// MARK: - SearchResultBrandFilterChipStyle

/// 검색 결과 위에 놓이는 외곽선 형태의 드롭다운 칩입니다.
///
/// 디자인 시스템의 `NekiChipButtonStyle`(회색 채움, 20pt 화살표)과 달리 흰 바탕에 1.2pt 테두리와 24pt 화살표를 씁니다.
/// 브랜드를 골라도 모양은 그대로이고, 라벨이 첫 브랜드 이름을 강조색으로 적어 필터가 걸려 있음을 알립니다.
private struct SearchResultBrandFilterChipStyle: ButtonStyle {
    private enum Constants {
        static let borderWidth: CGFloat = 1.2
        static let leadingPadding: CGFloat = 12
        static let trailingPadding: CGFloat = 9
        static let verticalPadding: CGFloat = 6
        static let pressedOpacity: Double = 0.6
    }

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: .zero) {
            configuration.label
                .nekiFont(.body14SemiBold)
                .foregroundStyle(.gray600)

            Image(.iconChevronDown)
                .renderingMode(.template)
                .foregroundStyle(.gray400)
        }
        .padding(.leading, Constants.leadingPadding)
        .padding(.trailing, Constants.trailingPadding)
        .padding(.vertical, Constants.verticalPadding)
        .background { Capsule().fill(.white) }
        .overlay { Capsule().strokeBorder(.gray50, lineWidth: Constants.borderWidth) }
        .opacity(configuration.isPressed ? Constants.pressedOpacity : 1)
    }
}


// MARK: - SearchResultLoadingModifier

/// 검색 결과를 조회하는 동안 시트에서 드러난 부분의 가운데에 로딩 인디케이터를 띄웁니다.
///
/// 시트는 가장 높은 높이로 내용을 그린 뒤 아래로 밀어 두므로, 목록 영역 전체에 로딩을 걸면 인디케이터가 화면 밖에 놓입니다.
/// 검색 결과를 보는 동안에는 목록 영역을 드러난 높이로 맞춘 뒤 로딩을 걸고, 남는 아래쪽은 비워 시트 안의 배치를 그대로 둡니다.
/// 드러난 높이는 시트를 끄는 동안 계속 바뀌므로 목록이 아니라 이 수정자에서만 읽습니다.
private struct SearchResultLoadingModifier: ViewModifier {
    @Environment(\.nekiSheetVisibleContentHeight) private var visibleContentHeight
    let isSearchResultPresented: Bool
    let isLoading: Bool

    func body(content: Content) -> some View {
        content
            .frame(height: isSearchResultPresented ? visibleContentHeight : nil, alignment: .top)
            .nekiLoading(isPresented: isLoading, style: .inline)
            .frame(maxHeight: .infinity, alignment: .top)
    }
}


// MARK: - SearchResultFailureView

/// 검색 결과 조회가 실패했음을 검색 화면과 같은 문구로 알립니다.
///
/// 시트 높이와 상관없이 드러난 부분의 가운데에 오도록 드러난 높이만큼 자리를 차지합니다.
/// 문구보다 낮게 내린 시트에서는 위에서부터 보이도록 그보다 줄이지 않습니다.
private struct SearchResultFailureView: View {
    @Environment(\.nekiSheetVisibleContentHeight) private var visibleContentHeight
    let failure: PhotoBoothSearchFailure

    var body: some View {
        PhotoBoothSearchMessageView(failure: failure)
            .frame(maxWidth: .infinity, minHeight: visibleContentHeight)
    }
}


// MARK: - NearPhotoBoothListScrollOffsetPreferenceKey

private struct NearPhotoBoothListScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = .zero

    static func reduce(
        value: inout CGFloat,
        nextValue: () -> CGFloat
    ) {
        value = nextValue()
    }
}
