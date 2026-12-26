//
//  NekiSheet.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/28/25.
//

import SwiftUI

public struct NekiSheet<Content: View, Controllers: View>: View {
    @Environment(\.sheetConfiguration) private var configuration
    @Binding var selection: NekiSheetDetent
    @State private var translation: CGFloat = .zero
    @State private var controllerHeight: CGFloat = .zero
    @GestureState private var isHandleDragging: Bool = false
    
    let controllers: () -> Controllers
    let content: () -> Content
    
    private let controllerSpacing: CGFloat = 12
    private let indicatorAreaHeight: CGFloat = 24
    /// 손잡이 터치 영역을 시트 위쪽 바깥으로 넓히는 길이입니다. 시트 위 버튼과의 간격(`controllerSpacing`)보다 짧게 둡니다.
    private let handleTopExtension: CGFloat = 8
    /// 손잡이 터치 영역을 시트 내용 쪽으로 넓히는 길이입니다. 내용 첫 줄 위의 여백 안에 들어갑니다.
    private let handleBottomExtension: CGFloat = 12
    /// 손잡이를 탭할 때의 작은 흔들림을 드래그로 보지 않을 거리입니다.
    private let handleMinimumDragDistance: CGFloat = 4
    /// 시트를 끝까지 끌어올릴 때 시트 위 버튼이 서서히 사라지는 구간의 길이입니다.
    private let controllerFadeDistance: CGFloat = 60
    
    /// 시트 위에 지도 버튼을 띄우는 높이인지 여부입니다. 결과 없음 높이에서도 띄워 현위치로 옮길 수 있게 합니다.
    var isControllersVisible: Bool {
        selection == MapFeature.SheetStage.first.detent
            || selection == MapFeature.SheetStage.second.detent
            || selection == MapFeature.SheetStage.emptySearchResult.detent
    }
    
    public var body: some View {
        GeometryReader { proxy in
            let layout = NekiSheetLayout(
                selection: selection,
                detents: configuration.detents,
                totalHeight: proxy.size.height,
                bottomInset: configuration.bottomInset,
                topInset: configuration.topInset
            )
            let sheetHeight = layout.height(draggedBy: translation)
            let hiddenHeight = max(layout.maxHeight - sheetHeight, .zero)
            
            VStack(spacing: .zero) {
                indicator
                content()
                    .environment(\.nekiSheetVisibleContentHeight, max(sheetHeight - indicatorAreaHeight, .zero))
                    .environment(\.nekiSheetHiddenContentHeight, hiddenHeight)
            }
            // 최대 높이보다 더 끌어올린 동안에는 시트 아래가 비지 않도록 그만큼 늘립니다.
            .frame(width: proxy.size.width, height: max(layout.maxHeight, sheetHeight))
            .background(configuration.backgroundColor)
            .clipShape(PresentationCornerShape(radius: configuration.cornerRadius, corners: [.topLeft, .topRight]))
            .overlay(alignment: .top) { handle(layout: layout) }
            .overlay(alignment: .top) { controllersLayer(distanceToTop: layout.maxHeight - sheetHeight) }
            .shadow(
                color: selection == .hidden ? .clear : configuration.shadowColor,
                radius: selection == .hidden ? .zero : configuration.shadowRadius
            )
            .padding(.bottom, selection == .hidden ? 0 : configuration.bottomInset)
            .frame(height: proxy.size.height, alignment: .bottom)
            .offset(y: hiddenHeight)
            .allowsHitTesting(selection != .hidden)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        // 끌지 않고 높이가 바뀔 때도 시트의 애니메이션으로 움직입니다. 이미 정해진 애니메이션이 있으면 그대로 따릅니다.
        .transaction(value: selection) { $0.animation = $0.animation ?? configuration.animation }
        .onChange(of: isHandleDragging) { _, isDragging in
            // 전화나 알림으로 드래그가 끊기면 `onEnded`가 불리지 않으므로 여기서 원래 높이로 되돌립니다.
            guard isDragging == false, translation != .zero else { return }
            withAnimation(configuration.animation) { translation = .zero }
        }
    }
}


// MARK: - NekiSheet + Subviews

private extension NekiSheet {
    var indicator: some View {
        RoundedRectangle(cornerRadius: configuration.indicatorSize.height / 2)
            .fill(configuration.indicatorColor)
            .frame(width: configuration.indicatorSize.width, height: configuration.indicatorSize.height)
            .frame(maxWidth: .infinity)
            .frame(height: indicatorAreaHeight)
    }
    
    /// 인디케이터 위에 겹치는 투명한 터치 영역입니다. 시트 높이는 이 영역으로만 조정합니다.
    func handle(layout: NekiSheetLayout) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: handleTopExtension + indicatorAreaHeight + handleBottomExtension)
            .contentShape(.rect)
            .onTapGesture { withAnimation(configuration.animation) { selection = .large } }
            .gesture(handleDragGesture(layout: layout))
            .offset(y: -handleTopExtension)
    }
    
    /// 시트 위쪽에 띄우는 버튼입니다. 시트와 함께 움직이되 시트의 높이 계산에는 영향을 주지 않습니다.
    ///
    /// 버튼이 최대 높이의 시트보다 위로 올라가 다른 화면 요소와 겹치기 전에 완전히 사라집니다.
    @ViewBuilder
    func controllersLayer(distanceToTop: CGFloat) -> some View {
        if isControllersVisible {
            let remainingDistance = distanceToTop - controllerHeight - controllerSpacing
            controllers()
                .measureHeight { controllerHeight = $0 }
                .frame(height: .zero, alignment: .bottom)
                .offset(y: -controllerSpacing)
                .opacity(min(max(remainingDistance / controllerFadeDistance, .zero), 1))
        }
    }
}


// MARK: - NekiSheet + Nested Types

private extension NekiSheet {
    struct PresentationCornerShape: Shape {
        var radius: CGFloat
        var corners: UIRectCorner
        
        func path(in rect: CGRect) -> Path {
            let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: .init(width: radius, height: radius))
            return Path(path.cgPath)
        }
    }
}


// MARK: - NekiSheet + Helper

private extension NekiSheet {
    /// 손잡이는 시트와 함께 움직이므로, 끈 거리가 흔들리지 않도록 화면 기준 좌표로 잽니다.
    func handleDragGesture(layout: NekiSheetLayout) -> some Gesture {
        DragGesture(minimumDistance: handleMinimumDragDistance, coordinateSpace: .global)
            .updating($isHandleDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { translation = $0.translation.height }
            .onEnded { settle(from: $0, layout: layout) }
    }

    /// 손잡이를 놓은 위치에서 가장 가까운 높이에 붙입니다.
    func settle(from value: DragGesture.Value, layout: NekiSheetLayout) {
        let releasedTranslation = value.translation.height
        let velocity = layout.settlingVelocity(from: value.velocity.height, draggedBy: releasedTranslation)
        
        withAnimation(configuration.settlingAnimation(initialVelocity: velocity)) {
            selection = layout.nearestDetent(draggedBy: releasedTranslation) ?? selection
            translation = .zero
        }
    }
}


// MARK: - NekiSheet + Accessor

public extension View {
    /// 뷰 계층에 NekiSheet를 추가합니다.
    ///
    /// - Parameters:
    ///     - selection: 시트 높이 상태 바인딩
    ///     - content: 시트 내부 컨텐츠
    func nekiSheet<Content: View, Controllers: View>(
        selection: Binding<NekiSheetDetent>,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder controllers: @escaping () -> Controllers
    ) -> some View {
        ZStack {
            self
            NekiSheet(selection: selection, controllers: controllers, content: content)
        }
    }
    
    /// 시트 하단에 여백을 추가합니다.
    ///
    /// - Parameter height: 띄울 높이 (기본값: 현재 디바이스의 탭바 높이)
    func nekiSheetBottomInset(_ height: CGFloat = .screenTabBarHeight) -> some View {
        transformEnvironment(\.sheetConfiguration) { $0.bottomInset = height }
    }

    /// 시트를 가장 높이 올렸을 때(`large`) 위에 여백을 남깁니다.
    ///
    /// - Parameter height: 남길 높이. 시트를 그리는 영역(상단 안전 영역 아래)의 위쪽부터 잽니다.
    func nekiSheetTopInset(_ height: CGFloat) -> some View {
        transformEnvironment(\.sheetConfiguration) { $0.topInset = height }
    }

    /// 시트를 끌어 맞출 수 있는 높이를 정합니다.
    ///
    /// - Parameter detents: 끌어 맞출 높이. 지금 높이(`selection`)를 포함해야 그 높이로 그립니다.
    func nekiSheetDetents(_ detents: Set<NekiSheetDetent>) -> some View {
        transformEnvironment(\.sheetConfiguration) { $0.detents = detents }
    }
    
    /// 뷰 영역의 높이를 확인합니다.
    func measureHeight(perform action: @escaping (CGFloat) -> Void) -> some View {
        self.background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { action(proxy.size.height) }
                    .onChange(of: proxy.size.height) { _, newValue in
                        action(newValue)
                    }
            }
        )
    }
}


// MARK: - NekiSheetVisibleContentHeight

private struct NekiSheetVisibleContentHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    /// 시트 내용 중 화면에 드러난 높이입니다. 손잡이 영역은 빼고, 시트를 끄는 동안에도 따라 바뀝니다.
    ///
    /// 시트는 가장 높은 높이로 내용을 그린 뒤 아래로 밀어 두므로, 내용 영역의 가운데는 화면 밖에 놓일 수 있습니다.
    /// 시트 높이와 상관없이 드러난 부분의 가운데에 무언가를 두어야 할 때 씁니다. 시트 밖에서는 `nil`입니다.
    var nekiSheetVisibleContentHeight: CGFloat? {
        get { self[NekiSheetVisibleContentHeightKey.self] }
        set { self[NekiSheetVisibleContentHeightKey.self] = newValue }
    }
}


// MARK: - NekiSheetHiddenContentHeight

private struct NekiSheetHiddenContentHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = .zero
}

extension EnvironmentValues {
    /// 시트 내용 중 화면 아래로 밀려 가려진 높이입니다. 시트를 끄는 동안에도 따라 바뀝니다.
    ///
    /// 스크롤하는 내용의 아래쪽 여백으로 두면 낮은 높이에서도 마지막 항목까지 올려 볼 수 있습니다.
    var nekiSheetHiddenContentHeight: CGFloat {
        get { self[NekiSheetHiddenContentHeightKey.self] }
        set { self[NekiSheetHiddenContentHeightKey.self] = newValue }
    }
}


// MARK: - CGFloat + TabBar Height

public extension CGFloat {
    /// 현재 디바이스 기준 탭바의 총 높이 (표준 높이 49 + 하단 Safe Area)
    static var screenTabBarHeight: CGFloat {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        
        // 탭바 순수 높이(49) + 하단 Safe Area
        return 40 + (window?.safeAreaInsets.bottom ?? 0)
    }
}
