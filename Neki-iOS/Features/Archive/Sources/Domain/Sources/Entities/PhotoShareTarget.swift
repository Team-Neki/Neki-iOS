//
//  PhotoShareTarget.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/1/26.
//

/// 사진 상세에서 사진을 공유할 수 있는 곳입니다.
///
/// 공유 시트는 선언한 순서대로 버튼을 놓습니다.
enum PhotoShareTarget: CaseIterable, Equatable, Sendable {
    /// 사진을 그대로 인스타그램 스토리로 넘깁니다.
    case instagramStory
    /// 사진의 공유 링크를 발급받아 카카오톡으로 보냅니다.
    case kakaoTalk
}
