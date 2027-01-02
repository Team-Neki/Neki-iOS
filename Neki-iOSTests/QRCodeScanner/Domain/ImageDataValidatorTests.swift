//
//  ImageDataValidatorTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 1/2/27.
//

import Foundation
import Testing
import UIKit
@testable import Neki_iOS

struct ImageDataValidatorTests {
    @Test("열 수 있는 이미지만 이미지로 본다")
    func isImage_acceptsDecodableImage() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }

        #expect(await ImageDataValidator.isImage(try #require(image.jpegData(compressionQuality: 1))))
        #expect(await ImageDataValidator.isImage(try #require(image.pngData())))
    }

    @Test("HTML, JSON, 빈 데이터는 이미지가 아니다", arguments: ["<!doctype html><html></html>", #"{"result":false}"#, ""])
    func isImage_rejectsOtherData(body: String) async {
        #expect(await ImageDataValidator.isImage(Data(body.utf8)) == false)
    }
}
