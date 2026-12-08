//
//  CaprichometroApp.swift
//  Caprichometro
//
//  Created by Danii on 23/10/2026.
//

import SwiftUI
import GoogleSignIn
import Observation

@main

struct CaprichometroApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @State private var invitationRouter = FriendInvitationRouter()
    @State private var authViewModel = Self.initialAuthViewModel()
    @State private var userAvatarStore = UserAvatarStore()
    @State private var capriceMediaStore = Self.initialMediaStore()
    @State private var inviteNavigationRouter = InviteNavigationRouter()
    @AppStorage(AppLanguage.storageKey) private var appLanguage = AppLanguage.system.rawValue

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let scenario = AccessibilityAuditScenario.requested {
                AccessibilityAuditHost(scenario: scenario)
            } else {
                liveContent
            }
            #else
            liveContent
            #endif
        }
    }

    private static func initialAuthViewModel() -> AuthViewModel {
        #if DEBUG
        if AccessibilityAuditScenario.requested != nil { return AuthComposition.makePreviewViewModel() }
        #endif
        return AuthComposition.makeViewModel()
    }

    private static func initialMediaStore() -> CapriceMediaStore {
        #if DEBUG
        if AccessibilityAuditScenario.requested != nil { return CapriceMediaStore() }
        #endif
        return CapriceComposition.makeCapriceMediaStore()
    }

    private var liveContent: some View {
        ContentView(viewModel: authViewModel)
            .environment(appDelegate.notificationRouter)
            .environment(userAvatarStore)
            .environment(capriceMediaStore)
            .environment(inviteNavigationRouter)
            .environment(\.locale, AppLanguage(rawValue: appLanguage)?.locale ?? .autoupdatingCurrent)
            .onOpenURL { url in
                if inviteNavigationRouter.handle(url) { return }
                _ = GIDSignIn.sharedInstance.handle(url)
            }
    }
}

@MainActor
@Observable
final class InviteNavigationRouter {
    private(set) var pendingUsername: String?

    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard let username = InviteDeepLink.extractUsername(from: url) else { return false }
        pendingUsername = username
        return true
    }

    func clearPendingInvite() {
        pendingUsername = nil
    }
}
