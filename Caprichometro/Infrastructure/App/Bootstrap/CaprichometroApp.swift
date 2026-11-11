//
//  CaprichometroApp.swift
//  Caprichometro
//
//  Created by Danii on 23/10/2026.
//

import SwiftUI
import GoogleSignIn

@main

struct CaprichometroApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @State private var invitationRouter = FriendInvitationRouter()
    @State private var authViewModel = AuthComposition.makeViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: authViewModel)
                .environment(appDelegate.notificationRouter)
                .environment(invitationRouter)
                .onOpenURL { url in
                    if !invitationRouter.open(url) {
                        _ = GIDSignIn.sharedInstance.handle(url)
                    }
                }
        }
    }
}
