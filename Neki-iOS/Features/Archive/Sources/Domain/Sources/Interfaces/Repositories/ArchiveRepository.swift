//
//  ArchiveRepository.swift
//  Neki-iOS
//
//  Created by OneTen on 1/25/26.
//

import Foundation

protocol ArchiveRepository: Sendable {
    // Create
    func addFolder(name: String) async throws -> Int
    func registerPhoto(folderID: Int?, uploads: [(mediaID: Int, memo: String?, uploadMethod: PhotoUploadMethod)], favorite: Bool?) async throws
    /// 사진을 보여 주는 공유 링크를 발급받습니다.
    func issueShareLink(storageKey: String) async throws -> PhotoShareLink
    /// 공유받은 사진을 보관함에 저장합니다. `folderID`를 넘기면 그 앨범에도 담습니다.
    ///
    /// 이미 저장한 사진이면 앨범도 그대로 둔 채 성공합니다. 더 볼 수 없는 링크면 `ReceivedPhotoError.linkUnavailable`을 던집니다.
    func saveReceivedPhoto(token: String, folderID: Int?) async throws
    
    // Read
    func refreshPhotos(scope: ArchivePhotoScope, size: Int?, sortOrder: ArchivePhotoSortOrder?) async throws -> ArchivePhotoSnapshot
    func fetchNextPhotos(scope: ArchivePhotoScope, size: Int?, sortOrder: ArchivePhotoSortOrder?) async throws -> ArchivePhotoSnapshot
    func getAlbumList() async throws -> [AlbumEntity]
    func getFavoriteAlbumInfo() async throws -> FavoriteAlbumEntity
    
    // Update
    func toggleFavorite(photoID: Int, request: Bool) async throws
    func excludePhotosInAlbum(albumID: Int, photoIDs: [Int]) async throws
    func editAlbumName(albumID: Int, name: String) async throws
    func updatePhotoMemo(photoID: Int, createdAt: Date, memo: String) async throws
    func duplicatePhoto(photoIDs: [Int], targetFolderIDs: [Int]) async throws
    func movePhoto(sourceFolderId: Int, photoIDs: [Int], targetFolderIDs: [Int]) async throws
    
    // Delete
    func deletePhotoList(photoIDs: [Int]) async throws
    func deleteFolders(folderIDs: [Int], deletePhotos: Bool) async throws
    func clearCache() async throws
}

public enum PhotoUploadMethod: String, Sendable {
    case qr = "QR"
    case direct = "DIRECT_UPLOAD"
}
