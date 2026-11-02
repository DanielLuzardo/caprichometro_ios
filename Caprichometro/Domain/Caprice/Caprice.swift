//
//  Caprice.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

struct Caprice: Identifiable, Hashable {
    let id: String
    let userID: String
    let type: String
    let question: String
    let answer1: String
    let answer2: String
    let timestamp: Int64
    var expirationTimestamp: Int64 {
        timestamp + 5 * 60 * 1_000
    }
}
