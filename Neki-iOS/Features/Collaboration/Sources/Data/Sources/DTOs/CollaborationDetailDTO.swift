//
//  CollaborationDetailDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 콜라보 상세 응답입니다.
struct CollaborationDetailDTO: Decodable {
    let id: Int
    let name: String
    /// 1장 이상이고, 첫 장이 목록의 대표 이미지와 같습니다.
    let images: [Image]
    let brandID: Int
    let brandName: String
    /// 로고가 없는 브랜드는 null입니다.
    let brandImageURLString: String?
    /// `ONGOING`·`UPCOMING`·`END` 가운데 하나입니다.
    let status: String
    /// 서버가 모르면 null입니다.
    let startDate: Date?
    /// 서버가 모르면 null입니다.
    let endDate: Date?
    let isNew: Bool
    let description: String?
    /// 원문 링크입니다. 없으면 null입니다.
    let sourceURLString: String?
    /// `WEB`·`INSTAGRAM` 가운데 하나입니다.
    let sourceType: String?

    struct Image: Decodable {
        let imageURLString: String

        enum CodingKeys: String, CodingKey {
            case imageURLString = "imageUrl"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id = "collaborationId"
        case name = "collaborationName"
        case images = "collaborationImages"
        case brandID = "brandId"
        case brandName
        case brandImageURLString = "brandImageUrl"
        case status
        case startDate
        case endDate
        case isNew
        case description
        case sourceURLString = "sourceUrl"
        case sourceType
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        images = try container.decode([Image].self, forKey: .images)
        brandID = try container.decode(Int.self, forKey: .brandID)
        brandName = try container.decode(String.self, forKey: .brandName)
        status = try container.decode(String.self, forKey: .status)

        // 아래 값들은 화면에 보여 주기만 하는 값이라, 읽지 못해도 그 값만 비우고 상세는 그대로 받습니다.
        brandImageURLString = try? container.decodeIfPresent(String.self, forKey: .brandImageURLString)
        startDate = try? container.decodeIfPresent(Date.self, forKey: .startDate)
        endDate = try? container.decodeIfPresent(Date.self, forKey: .endDate)
        isNew = (try? container.decodeIfPresent(Bool.self, forKey: .isNew)) ?? false
        description = try? container.decodeIfPresent(String.self, forKey: .description)
        sourceURLString = try? container.decodeIfPresent(String.self, forKey: .sourceURLString)
        sourceType = try? container.decodeIfPresent(String.self, forKey: .sourceType)
    }

    /// 모르는 진행 상태면 `nil`입니다.
    func toEntity() -> CollaborationDetail? {
        guard let status = CollaborationStatusDTO(rawValue: self.status)?.toEntity() else { return nil }
        let imageURLs = images.compactMap { URL(string: $0.imageURLString) }
        // 모르는 종류는 비워 둡니다. 링크는 종류를 몰라도 열 수 있습니다.
        let sourceType: CollaborationSourceType? = switch self.sourceType {
        case "WEB": .web
        case "INSTAGRAM": .instagram
        default: nil
        }

        return CollaborationDetail(
            collaboration: Collaboration(
                id: id,
                name: name,
                imageURL: imageURLs.first,
                brand: CollaborationBrand(
                    id: brandID,
                    name: brandName,
                    imageURL: brandImageURLString.flatMap(URL.init(string:))
                ),
                status: status,
                startDate: startDate,
                endDate: endDate,
                isNew: isNew
            ),
            imageURLs: imageURLs,
            description: description,
            sourceURL: sourceURLString.flatMap(URL.init(string:)),
            sourceType: sourceType
        )
    }
}
