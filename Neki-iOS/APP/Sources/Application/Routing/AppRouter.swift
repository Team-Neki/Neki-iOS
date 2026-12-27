//
//  AppRouter.swift
//  Neki-iOS
//
//  Created by SwainYun on 6/16/26.
//

import ComposableArchitecture
import Foundation

struct AppRouter {
    private let linkParser: any AppRouteLinkParsing

    init(linkParser: any AppRouteLinkParsing = AppRouteLinkParser()) {
        self.linkParser = linkParser
    }

    func handleOpenURL(
        state: inout AppCoordinator.State,
        url: URL
    ) -> Effect<AppCoordinator.Action> {
        guard let routeRequest = routeRequest(from: url) else { return .none }
        state.pendingRouteRequest = routeRequest
        return executePendingRouteIfNeeded(state: &state)
    }

    func navigateToNextScreen(
        state: inout AppCoordinator.State,
        sessionStatus: UserSessionStatus,
        notificationGuideEntry: NotificationGuideEntry = .regular
    ) -> Effect<AppCoordinator.Action> {
        switch sessionStatus {
        case let .signedIn(user):
            guard user.allRequiredTermsAgreed else {
                state.route = .termsAgreement(.init())
                return .none
            }

            state.route = .mainTab(.init(notificationGuideEntry: notificationGuideEntry))
            return .merge(
                .send(.checkPushNotificationAuthorization),
                executePendingRouteIfNeeded(state: &state)
            )

        case .signedOut, .expired:
            if state.hasSeenOnboarding {
                state.route = .auth(.init())
                if case .expired = sessionStatus {
                    state.toastItem = .init("다시 로그인 해주세요.")
                }
            } else {
                state.route = .onboarding(.init())
            }
            return .none
        }
    }

    func executePendingRouteIfNeeded(
        state: inout AppCoordinator.State
    ) -> Effect<AppCoordinator.Action> {
        guard let request = state.pendingRouteRequest else { return .none }
        guard case .mainTab = state.route else { return .none }
        // 필수 업데이트 안내는 닫을 수 없습니다. 앱을 새로 켰을 때처럼 안내만 보이도록 링크를 열지 않습니다.
        guard state.versionAlert != .updateNeeded else { return .none }
        state.pendingRouteRequest = nil
        return route(to: request)
    }

    func route(
        to request: AppRouteRequest
    ) -> Effect<AppCoordinator.Action> {
        .send(.route(.mainTab(.route(request))))
    }

    private func routeRequest(from url: URL) -> AppRouteRequest? {
        try? linkParser.parse(url)
    }
}
