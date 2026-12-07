//
//  ImageDownloadRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 7/8/26.
//

import Foundation

protocol ImageDownloadRepository {
    func downloadImages(urls: [URL]) async throws -> Int
    /// 이미 받은 사진을 갤러리에 저장합니다. 갤러리 권한이 없거나 저장하지 못하면 오류를 던집니다.
    func saveImage(data: Data) async throws
}
