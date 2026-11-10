//
//  CapriceFeedItem.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//


struct CapriceFeedItem: Identifiable, Sendable {
    let caprice: Caprice
    let author: UserProfile

    var id: String {
        return caprice.id
    }
}