//
//  AppRouteLinkParser.swift
//  Neki-iOS
//
//  Created by SwainYun on 6/14/26.
//

import Foundation

protocol AppRouteLinkParsing: Sendable {
    func parse(_ url: URL) throws -> AppRouteRequest
}

struct AppRouteLinkParser: AppRouteLinkParsing {
    /// 앱 링크(Universal Link)로 연결한 웹 주소입니다.
    static let webHost = "neki.suitestudy.com"

    private let allowedSchemes: Set<String>

    init(allowedSchemes: Set<String> = ["neki", "neki-dev"]) {
        self.allowedSchemes = allowedSchemes
    }

    func parse(_ url: URL) throws -> AppRouteRequest {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || allowedSchemes.contains(scheme)
        else {
            throw AppRouteLinkError.unsupportedScheme
        }

        // 카카오톡처럼 앱 링크가 동작하지 않는 브라우저에서는 웹이 같은 주소를 앱 스킴으로 다시 엽니다.
        if components.host?.lowercased() == Self.webHost {
            return try webRequest(from: components)
        }
        guard allowedSchemes.contains(scheme) else {
            throw AppRouteLinkError.unsupportedScheme
        }

        guard components.user == nil,
              components.password == nil,
              components.port == nil,
              components.fragment == nil,
              let host = components.host?.lowercased()
        else {
            throw AppRouteLinkError.unsupportedRoute
        }

        if host == "shareextension" {
            guard let appGroupID = components.queryItems?.first(where: { $0.name == "appGroupID" })?.value else {
                throw AppRouteLinkError.unsupportedRoute
            }
            return .shareExtension(appGroupID: appGroupID)
        }

        guard components.query == nil else {
            throw AppRouteLinkError.unsupportedRoute
        }

        let pathComponents = components.path
            .split(separator: "/")
            .map(String.init)

        switch host {
        case "map":
            if pathComponents.isEmpty {
                return .map
            }
            guard pathComponents.count == 2 else {
                throw AppRouteLinkError.unsupportedRoute
            }
            switch pathComponents[0] {
            case "brand":
                return .mapBrand(try resourceID(from: pathComponents[1]))
            case "booth":
                return .mapBooth(try resourceID(from: pathComponents[1]))
            default:
                throw AppRouteLinkError.unsupportedRoute
            }

        case "archive":
            if pathComponents.isEmpty {
                return .archive
            }
            guard pathComponents.count == 2, pathComponents[0] == "photo" else {
                throw AppRouteLinkError.unsupportedRoute
            }
            return .archivePhoto(try resourceID(from: pathComponents[1]))

        case "pose":
            guard pathComponents.isEmpty else {
                throw AppRouteLinkError.unsupportedRoute
            }
            return .pose

        case "mypage":
            guard pathComponents.isEmpty else {
                throw AppRouteLinkError.unsupportedRoute
            }
            return .myPage

        case "notification":
            guard pathComponents.isEmpty else {
                throw AppRouteLinkError.unsupportedRoute
            }
            return .notificationList

        default:
            throw AppRouteLinkError.unsupportedRoute
        }
    }

    /// 웹 주소와 경로가 같은 링크를 해석합니다. 지금은 공유받은 사진만 받습니다.
    ///
    /// 개발 서버에서 만든 링크에는 경로에 `dev`가 더 붙습니다. 앱은 자기 서버에서만 사진을 찾으므로 둘을 구분하지 않습니다.
    private func webRequest(from components: URLComponents) throws -> AppRouteRequest {
        let path = components.path.split(separator: "/").map(String.init)
        guard path.count == 4 || (path.count == 5 && path[1] == "dev"),
              path.first == "app",
              path.suffix(3).starts(with: ["share", "photo"]),
              let token = path.last,
              token.wholeMatch(of: #/[A-Za-z0-9_-]{43}/#) != nil
        else {
            throw AppRouteLinkError.unsupportedRoute
        }
        return .receivedPhoto(token: token)
    }

    private func resourceID(
        from rawValue: String
    ) throws -> AppRouteRequest.ResourceID {
        guard let id = Int(rawValue), id > 0 else {
            throw AppRouteLinkError.invalidResourceID
        }
        return id
    }
}
