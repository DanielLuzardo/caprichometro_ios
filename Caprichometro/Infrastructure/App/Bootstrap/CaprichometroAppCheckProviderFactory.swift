//
//  CaprichometroAppCheckProviderFactory.swift
//  Caprichometro
//
//  Created by Danii on 13/11/2026.
//


import FirebaseAppCheck
import FirebaseCore

final class CaprichometroAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        if #available(iOS 14.0, *) {
            return AppAttestProvider(app: app)
        } else {
            return DeviceCheckProvider(app: app)
        }
    }
}
