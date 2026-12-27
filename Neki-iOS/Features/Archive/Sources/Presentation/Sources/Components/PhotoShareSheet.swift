//
//  PhotoShareSheet.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/1/26.
//

import SwiftUI

/// 사진 상세에서 공유 버튼을 누르면 띄우는, 사진을 공유할 곳을 고르는 바텀시트입니다.
///
/// 시안의 시트 높이는 163(내용 129 + 홈 표시줄 34)이지만, 시스템 시트로는 이 높이를 만들 수 없어 가장 가까운 150으로 둡니다.
/// 시스템 시트는 디텐트가 150 이하이면 그 높이 그대로 그리고, 150을 넘으면 하단 Safe Area(34)를 더해 184 이상으로 그립니다(iOS 26.0 시뮬레이터에서 잼).
/// 내용은 Safe Area와 상관없이 위에 붙여, 핸들·로고·글자 위치를 시안과 같게 둡니다.
/// 버튼 줄은 높이가 고정이라, 글자는 버튼 안에 들어오는 xxxLarge까지만 키웁니다.
struct PhotoShareSheet: View {
    let onSelect: (PhotoShareTarget) -> Void

    private enum Constants {
        static let dragHandleSize = CGSize(width: 45, height: 4)
        static let dragHandleVerticalPadding: CGFloat = 10
        static let rowSpacing: CGFloat = 5
        static let buttonSize = CGSize(width: 80, height: 100)
        static let buttonSpacing: CGFloat = 36
        static let logoSize: CGFloat = 56
        /// 시안은 로고 자리(56)를 모서리 12로 잘라 그립니다.
        static let logoCornerRadius: CGFloat = 12
        static let logoLabelSpacing: CGFloat = 8
        static let labelStyle: FontStyle = .body14Medium
        /// 시트 높이입니다. 내용(핸들 영역 24 + 줄 간격 5 + 버튼 줄 100 = 129) 아래에 21의 여백이 남습니다.
        static let sheetHeight: CGFloat = 150
    }

    var body: some View {
        // 내용(129)이 홈 표시줄을 뺀 영역(116)보다 커서, 내용으로 크기를 잡으면 그 영역 가운데에 놓여 위가 잘립니다.
        // 크기는 빈 뷰로 잡아 Safe Area까지 넓히고, 내용은 크기에 영향이 없는 오버레이로 시트 맨 위에 붙입니다.
        Color.clear
            .overlay(alignment: .top) {
                VStack(spacing: Constants.rowSpacing) {
                    dragHandle

                    HStack(spacing: Constants.buttonSpacing) {
                        ForEach(PhotoShareTarget.allCases, id: \.self) { target in
                            targetButton(target)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .presentationDetents([.height(Constants.sheetHeight)])
            .presentationBackground(.white)
            .presentationCornerRadius(20)
            .presentationDragIndicator(.hidden)
    }
}


// MARK: - PhotoShareSheet + Subviews

private extension PhotoShareSheet {
    var dragHandle: some View {
        Capsule()
            .fill(.gray100)
            .frame(width: Constants.dragHandleSize.width, height: Constants.dragHandleSize.height)
            .padding(.vertical, Constants.dragHandleVerticalPadding)
    }

    func targetButton(_ target: PhotoShareTarget) -> some View {
        Button {
            onSelect(target)
        } label: {
            VStack(spacing: Constants.logoLabelSpacing) {
                // 로고는 비율 그대로 그리고, 시안처럼 둥근 사각형으로 잘라 로고 자리 가운데에 둡니다.
                // 카카오톡 공식 아이콘은 사각형 아래에 그림자가 붙어 있어(68×69), 위를 맞춰 사각형만 남깁니다.
                Image(target.logoImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: target.logoWidth, height: target.logoWidth, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: logoCornerRadius(for: target)))
                    .frame(width: Constants.logoSize, height: Constants.logoSize)
                    .accessibilityHidden(true)

                // 글꼴 설정은 한 줄 글자에 줄 높이를 넣지 않아, 시안처럼 줄 높이(20) 가운데에 글자를 둡니다.
                Text(target.displayName)
                    .nekiFont(Constants.labelStyle)
                    .foregroundStyle(.gray900)
                    .lineLimit(1)
                    .frame(minHeight: Constants.labelStyle.lineHeight)
            }
            .frame(width: Constants.buttonSize.width, height: Constants.buttonSize.height)
            .contentShape(.rect)
        }
    }

    /// 로고를 자르는 모서리 반경입니다.
    /// 로고를 자리보다 작게 그리면 모서리도 같은 비율로 줄여, 시안과 같은 모양으로 보이게 합니다.
    func logoCornerRadius(for target: PhotoShareTarget) -> CGFloat {
        Constants.logoCornerRadius * target.logoWidth / Constants.logoSize
    }
}


// MARK: - Preview

#Preview("내용") {
    PhotoShareSheet { _ in }
}

#Preview("바텀시트로 띄운 모습") {
    Color.gray50
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            PhotoShareSheet { _ in }
        }
}
