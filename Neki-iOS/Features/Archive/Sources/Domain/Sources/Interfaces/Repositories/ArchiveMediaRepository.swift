//
//  ArchiveMediaRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 7/3/26.
//

import Foundation

protocol ArchiveMediaRepository: Sendable {
    func fetchOriginalImageData(from url: URL) async throws -> Data
    /// 인스타그램 스토리로 사진을 넘길 수 있는지(인스타그램이 설치되어 있는지)입니다.
    @MainActor
    func canShareInstagramStory() -> Bool
    /// 사진을 인스타그램 스토리 배경으로 넘기고 인스타그램을 엽니다. 인스타그램을 열지 못하면 오류를 던집니다.
    @MainActor
    func shareInstagramStory(imageData: Data) async throws
    /// 카카오톡으로 공유 링크를 보낼 수 있는지(카카오톡이 설치되어 있는지)입니다.
    @MainActor
    func canShareKakaoTalk() -> Bool
    /// 공유 링크를 담은 메시지를 만들고 카카오톡의 공유 대상 선택 화면을 엽니다. 카카오톡을 열지 못하면 오류를 던집니다.
    @MainActor
    func shareKakaoTalk(link: PhotoShareLink, imageWidth: Int?, imageHeight: Int?) async throws
}
