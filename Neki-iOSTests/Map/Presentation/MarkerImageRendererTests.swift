//
//  MarkerImageRendererTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 1/1/27.
//

import Testing
import UIKit
@testable import Neki_iOS

struct MarkerImageRendererTests {
    /// 배지를 그릴 때마다 SVG를 새로 그리면 이 테스트를 실행하는 프로세스가 SIGSEGV로 종료될 수 있습니다.
    @Test("일반·선택 즐겨찾기 마커를 동시에 그려도 종료되지 않는다")
    func favoriteMarkers_renderConcurrently() async {
        let displayScale: CGFloat = 3
        let markerCount = 8
        let roundCount = 30

        for _ in 0..<roundCount {
            let hasExpectedSizes = await withTaskGroup(of: Bool.self) { group in
                for index in 0..<markerCount {
                    let isSelected = index.isMultiple(of: 2)
                    group.addTask(priority: .userInitiated) {
                        let image = MarkerImageRenderer.render(
                            brandImage: nil,
                            isSelected: isSelected,
                            isFavorite: true,
                            displayScale: displayScale
                        )
                        return image.size == MarkerImageRenderer.renderedSize(isSelected: isSelected, isFavorite: true)
                    }
                }
                return await group.reduce(true) { $0 && $1 }
            }

            #expect(hasExpectedSizes)
        }
    }
}
