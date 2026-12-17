//
//  FetchPhotoBoothsDTO.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/26/26.
//

import Foundation

/// 지도 영역 내 포토부스 조회
enum FetchPhotoBoothsDTO {
    struct Request: Encodable {
        /// 좌상단부터 시계방향으로 5개의 꼭짓점으로 표현된 영역
        let coordinates: [GeographicCoordinate]
        let brandIDs: [Int] = []
        /// 가까운 순 정렬의 기준이 되는 사용자 현재 위치입니다.
        ///
        /// 주지 않으면 키째 빠지고, 정렬이 브랜드, 지점 이름 순으로 바뀝니다.
        let userLocation: GeographicCoordinate?
        
        enum CodingKeys: String, CodingKey {
            case coordinates
            case brandIDs = "brandIds"
            case userLocation
        }
        
        /// 지도 영역과 사용자 현재 위치로 요청을 만듭니다.
        ///
        /// - Parameters:
        ///   - bounds: 조회할 지도 영역
        ///   - userCoordinate: 사용자 현재 위치. 위치를 알 수 없으면 `nil`을 전달합니다.
        init(bounds: GeographicBoundingBox, userCoordinate: GeographicCoordinate?) {
            let topLeft = GeographicCoordinate(latitude: bounds.maxLatitude, longitude: bounds.minLongitude)
            let topRight = GeographicCoordinate(latitude: bounds.maxLatitude, longitude: bounds.maxLongitude)
            let bottomRight = GeographicCoordinate(latitude: bounds.minLatitude, longitude: bounds.maxLongitude)
            let bottomLeft = GeographicCoordinate(latitude: bounds.minLatitude, longitude: bounds.minLongitude)
            self.coordinates = [topLeft, topRight, bottomRight, bottomLeft, topLeft]
            self.userLocation = userCoordinate
        }
    }
    
    struct Response: Decodable {
        let photoBooths: [PhotoBoothDTO]
        
        enum CodingKeys: String, CodingKey {
            case photoBooths = "items"
        }
    }
}

