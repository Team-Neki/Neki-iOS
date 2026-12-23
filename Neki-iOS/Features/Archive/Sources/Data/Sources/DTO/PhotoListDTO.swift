//
//  PhotoListDTO.swift
//  Neki-iOS
//
//  Created by OneTen on 1/24/26.
//

import Foundation

public enum PhotoListDTO {
    public struct Request: Encodable {
        let folderId: Int?
        let page: Int?
        let size: Int?
        let sortOrder: String? // ASC, DESC
    }
    
    public typealias Response = PhotoListData
    
    public struct PhotoListData: Decodable {
        let items: [PhotoListItem]
        let hasNext: Bool
        let totalCount: Int
        
        func toEntity() -> [PhotoEntity] {
            items.map {
                PhotoEntity(
                    id: $0.photoID,
                    imageURL: URL(string: $0.imageURL),
                    isFavorite: $0.favorite,
                    createdAt: $0.createdAt,
                    folderID: $0.folderID,
                    memo: $0.memo ?? "",
                    width: $0.width,
                    height: $0.height,
                    contentType: $0.contentType,
                    storageKey: $0.storageKey
                )
            }
        }
    }
    
    public struct PhotoListItem: Decodable {
        let photoID: Int
        let imageURL: String
        let folderID: Int?
        let favorite: Bool
        let contentType: String
        let createdAt: Date
        let memo: String?
        let width, height: Int?
        /// 공유 기능이 배포되기 전의 서버는 내려주지 않을 수 있습니다. 없어도 사진 목록은 보여 줍니다.
        let storageKey: String?
        
        enum CodingKeys: String, CodingKey {
            case photoID = "photoId"
            case imageURL = "imageUrl"
            case folderID = "folderId"
            case favorite = "favorite"
            case contentType, createdAt, memo, width, height, storageKey
        }
    }
    
}
