//
//  ArchiveAddPhotoButton.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import SwiftUI

/// 보관함 첫 화면 오른쪽 아래에 떠 있는 사진 추가 버튼입니다.
///
/// 목록 맨 위에서는 "사진 추가" 글자까지 펼쳐 보이고, 스크롤하면 `+` 원으로 접힙니다.
/// 누르면 "QR 인식 / 갤러리에서 추가" 메뉴가 버튼 위에 뜨고, 버튼은 닫기(`X`)로 바뀝니다.
///
/// - Figma: `btn_home_floating` (text · closed · opened)
struct ArchiveAddPhotoButton: View {
    /// 버튼과 메뉴, 어두운 배경이 함께 바뀌도록 여닫는 쪽에서 쓰는 애니메이션입니다.
    static let animation: Animation = .easeInOut(duration: 0.2)

    /// "사진 추가" 글자까지 펼쳐 보일지입니다. 메뉴가 떠 있는 동안에는 펼치지 않습니다.
    let isExpanded: Bool
    let isMenuPresented: Bool
    let onTap: () -> Void
    let onTapQRScan: () -> Void
    let onTapGallery: () -> Void

    private enum Constants {
        static let menuSpacing: CGFloat = 12
        static let menuWidth: CGFloat = 158
        static let menuCornerRadius: CGFloat = 12
        static let menuVerticalPadding: CGFloat = 12
        static let menuRowHorizontalPadding: CGFloat = 14
        static let menuRowVerticalPadding: CGFloat = 5
        static let menuIconSize: CGFloat = 18
        /// 글자를 펼쳤을 때의 여백입니다. 시안이 `+`와 글자를 가운데보다 1pt 위에 둡니다.
        static let expandedInsets = EdgeInsets(top: 12, leading: 18, bottom: 14, trailing: 22)
        /// 28pt 아이콘을 54pt 원 가운데에 두는 여백입니다.
        static let collapsedInsets = EdgeInsets(top: 13, leading: 13, bottom: 13, trailing: 13)
    }

    private var showsTitle: Bool { isExpanded && !isMenuPresented }

    var body: some View {
        VStack(alignment: .trailing, spacing: Constants.menuSpacing) {
            if isMenuPresented {
                menu
                    .transition(.scale(scale: 0.8, anchor: .bottomTrailing).combined(with: .opacity))
            }

            button
        }
    }
}


// MARK: - Subviews

private extension ArchiveAddPhotoButton {
    var button: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                // 닫기(X)는 시안에서도 같은 `+`를 45도 돌린 모양이라 한 아이콘을 돌려 씁니다.
                Image(.iconPlusLineWhite)
                    .renderingMode(.template)
                    .rotationEffect(.degrees(isMenuPresented ? 45 : 0))

                if showsTitle {
                    Text("사진 추가")
                        .nekiFont(.body16SemiBold)
                        .fixedSize()
                }
            }
            .foregroundStyle(isMenuPresented ? .gray900 : .white)
            .padding(showsTitle ? Constants.expandedInsets : Constants.collapsedInsets)
            .background(isMenuPresented ? .white : .primary400)
            // 접히는 동안 사라지는 글자가 버튼 밖으로 비치지 않게 버튼 모양으로 자릅니다.
            .clipShape(.capsule)
            // 흰 원일 때만 시안의 원 자체 그림자(#00000040, 블러 4)를 더합니다.
            .shadow(color: .black.opacity(isMenuPresented ? 0.25 : .zero), radius: 2)
            .nekiShadow(.floating)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    var menu: some View {
        VStack(spacing: .zero) {
            menuRow(icon: .iconQrcodeScan, title: "QR 인식", action: onTapQRScan)
            menuRow(icon: .iconRoundAddPhotoAlternate, title: "갤러리에서 추가", action: onTapGallery)
        }
        .padding(.vertical, Constants.menuVerticalPadding)
        .frame(width: Constants.menuWidth)
        .background(.white, in: .rect(cornerRadius: Constants.menuCornerRadius))
        .nekiShadow(.dropdown)
    }

    func menuRow(icon: ImageResource, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(icon)
                    .renderingMode(.template)
                    .foregroundStyle(.gray800)
                    .frame(width: Constants.menuIconSize, height: Constants.menuIconSize)

                Text(title)
                    .nekiFont(.body16Medium)
                    .foregroundStyle(.gray900)
                    .frame(minHeight: FontStyle.body16Medium.lineHeight)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Constants.menuRowHorizontalPadding)
            .padding(.vertical, Constants.menuRowVerticalPadding)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}


// MARK: - Dim

/// 사진 추가 메뉴가 떠 있는 동안 화면을 덮는 어두운 배경입니다. 누르면 메뉴를 닫습니다.
///
/// 보관함 화면과 탭바가 서로 다른 계층에 있어, 각자 자기 영역에 같은 배경을 덮습니다.
///
/// - Figma: `dim` (#000000 45%)
struct ArchiveAddPhotoDim: View {
    let onTap: () -> Void

    var body: some View {
        Color.black.opacity(0.45)
            .ignoresSafeArea()
            .onTapGesture(perform: onTap)
    }
}


// MARK: - Preview

#Preview {
    VStack(alignment: .trailing, spacing: 24) {
        ArchiveAddPhotoButton(isExpanded: true, isMenuPresented: false, onTap: {}, onTapQRScan: {}, onTapGallery: {})
        ArchiveAddPhotoButton(isExpanded: false, isMenuPresented: false, onTap: {}, onTapQRScan: {}, onTapGallery: {})
        ArchiveAddPhotoButton(isExpanded: true, isMenuPresented: true, onTap: {}, onTapQRScan: {}, onTapGallery: {})
    }
    .padding(40)
}
