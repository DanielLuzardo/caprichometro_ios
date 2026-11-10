//
//  Caprice.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

struct Caprice: Identifiable, Hashable, Sendable {
    let id: String
    let userID: String
    let type: String
    let question: String
    let answer1: String
    let answer2: String
    let timestamp: Int64
    let imageURL: String

    init(
        id: String,
        userID: String,
        type: String,
        question: String,
        answer1: String,
        answer2: String,
        timestamp: Int64,
        imageURL: String = ""
    ) {
        self.id = id
        self.userID = userID
        self.type = type
        self.question = question
        self.answer1 = answer1
        self.answer2 = answer2
        self.timestamp = timestamp
        self.imageURL = imageURL
    }

    var expirationTimestamp: Int64 {
        timestamp + 5 * 60 * 1_000
    }
}
