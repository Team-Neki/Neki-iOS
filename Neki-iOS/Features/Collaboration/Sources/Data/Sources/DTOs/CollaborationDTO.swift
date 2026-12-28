//
//  CollaborationDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation

/// 목록과 배너가 함께 쓰는 콜라보 한 건입니다.
struct CollaborationDTO: Decodable {
    let id: Int
    let name: String
    let imageURLString: String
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

    enum CodingKeys: String, CodingKey {
        case id = "collaborationId"
        case name = "collaborationName"
        case imageURLString = "collaborationImageUrl"
        case brandID = "brandId"
        case brandName
        case brandImageURLString = "brandImageUrl"
        case status
        case startDate
        case endDate
        case isNew
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        imageURLString = try container.decode(String.self, forKey: .imageURLString)
        brandID = try container.decode(Int.self, forKey: .brandID)
        brandName = try container.decode(String.self, forKey: .brandName)
        status = try container.decode(String.self, forKey: .status)

        // 로고·날짜·새 콜라보 표시는 화면에 보여 주기만 하는 값이라, 읽지 못해도 그 값만 비우고 콜라보는 그대로 받습니다.
        brandImageURLString = try? container.decodeIfPresent(String.self, forKey: .brandImageURLString)
        startDate = try? container.decodeIfPresent(Date.self, forKey: .startDate)
        endDate = try? container.decodeIfPresent(Date.self, forKey: .endDate)
        isNew = (try? container.decodeIfPresent(Bool.self, forKey: .isNew)) ?? false
    }

    /// 모르는 진행 상태면 `nil`입니다. 그 콜라보만 빼고 나머지 목록은 그대로 보여 주려는 것입니다.
    func toEntity() -> Collaboration? {
        guard let status = CollaborationStatusDTO(rawValue: self.status)?.toEntity() else { return nil }
        return Collaboration(
            id: id,
            name: name,
            imageURL: URL(string: imageURLString),
            brand: CollaborationBrand(
                id: brandID,
                name: brandName,
                imageURL: brandImageURLString.flatMap(URL.init(string:))
            ),
            status: status,
            startDate: startDate,
            endDate: endDate,
            isNew: isNew
        )
    }
}
