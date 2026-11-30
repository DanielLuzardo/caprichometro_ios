//
//  CapriceFeedItem.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//


struct CapriceFeedItem: Identifiable, Sendable {
    let caprice: Caprice
    let author: UserProfile
    var canOpenAuthorProfile = true
    let approximateDistanceMeters: Double?

    init(
        caprice: Caprice,
        author: UserProfile,
        canOpenAuthorProfile: Bool = true,
        approximateDistanceMeters: Double? = nil
    ) {
        self.caprice = caprice
        self.author = author
        self.canOpenAuthorProfile = canOpenAuthorProfile
        self.approximateDistanceMeters = approximateDistanceMeters
    }

    var id: String {
        return caprice.id
    }
}
