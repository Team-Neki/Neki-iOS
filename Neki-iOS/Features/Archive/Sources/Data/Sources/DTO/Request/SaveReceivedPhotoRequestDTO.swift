//
//  SaveReceivedPhotoRequestDTO.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/24/26.
//

import Foundation

struct SaveReceivedPhotoRequestDTO: Encodable {
    let token: String
    let folderId: Int?
}
