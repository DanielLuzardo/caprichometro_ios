//
//  UserProfile.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import Foundation

struct UserProfile: Equatable, Identifiable {
    let id: String
    let username: String
    let createdAt: Date
    let bio: String
    let photoURL: String

    init(
        id: String,
        username: String,
        createdAt: Date,
        bio: String = "",
        photoURL: String = ""
    ) {
        self.id = id
        self.username = username
        self.createdAt = createdAt
        self.bio = bio
        self.photoURL = photoURL
    }
}
