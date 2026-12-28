//
//  NekiTabBar.swift
//  Neki-iOS
//
//  Created by OneTen on 1/18/26.
//

import SwiftUI

enum NekiTab: CaseIterable {
    case archive, pose, collaboration, map, myPage
    
    var title: String {
        switch self {
        case .archive: return "아카이빙"
        case .pose: return "포즈"
        case .collaboration: return "콜라보"
        case .map: return "네컷지도"
        case .myPage: return "마이"
        }
    }
    
    func icon(isSelected: Bool) -> ImageResource {
        switch self {
        case .archive: return isSelected ? .iconTabArchiveFill : .iconTabArchive
        case .pose:    return isSelected ? .iconTabPoseFill    : .iconTabPose
        case .collaboration: return isSelected ? .iconTabCollaborationFill : .iconTabCollaboration
        case .map:     return isSelected ? .iconTabMapFill     : .iconTabMap
        case .myPage:  return isSelected ? .iconTabMypageFill  : .iconTabMypage
        }
    }
}

struct NekiTabBar: View {
    @Binding var selectedTab: NekiTab
    
    var body: some View {
        HStack(spacing: .zero) {
            ForEach(NekiTab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(alignment: .center, spacing: 2) {
                        Image(tab.icon(isSelected: selectedTab == tab))
                            .frame(width: 26, height: 26)
                        
                        Text(tab.title)
                            .nekiFont(selectedTab == tab ? .caption12SemiBold : .caption12Medium)
                            .foregroundColor(selectedTab == tab ? .gray800 : .gray500)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 52, alignment: .center)
        .background(.white)
        .shadow(color: .black.opacity(0.04), radius: 5, y: -2)
    }
}
