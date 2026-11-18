//
//  UserProfile.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import Foundation

struct UserProfile: Equatable, Identifiable, Sendable {
    let id: String
    let username: String
    let createdAt: Date
    let bio: String
    let locationCell: String?

    init(
        id: String,
        username: String,
        createdAt: Date,
        bio: String = "",
        locationCell: String? = nil
    ) {
        self.id = id
        self.username = username
        self.createdAt = createdAt
        self.bio = bio
        self.locationCell = locationCell
    }
}
