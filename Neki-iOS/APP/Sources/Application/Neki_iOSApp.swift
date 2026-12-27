//
//  Neki_iOSApp.swift
//  Neki-iOS
//
//  Created by OneTen on 12/21/25.
//

import SwiftUI
import ComposableArchitecture

@main
struct Neki_iOSApp: App {
    @UIApplicationDelegateAdaptor(NekiApplicationDelegate.self) private var applicationDelegate

    let store = Store(initialState: AppCoordinator.State()) {
        AppCoordinator()
    }
    
    var body: some Scene {
        WindowGroup {
            AppCoordinatorView(store: store)
                .onOpenURL { store.send(.onOpenURL($0)) }
        }
    }
}
