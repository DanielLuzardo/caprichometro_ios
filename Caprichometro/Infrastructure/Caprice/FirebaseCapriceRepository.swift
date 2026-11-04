//
//  FirebaseCapriceRepository.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import FirebaseFirestore

@MainActor
final class FirestoreCapriceRepository: CapriceRepository {
    private let database: Firestore
    private let readSource: FirestoreSource

    init(database: Firestore, readSource: FirestoreSource = .default) {
        self.database = database
        self.readSource = readSource
    }

    func save(_ caprice: Caprice) async throws -> String {
        var data: [String: Any] = [
            "userId": caprice.userID,
            "type": caprice.type,
            "question": caprice.question,
            "answer1": caprice.answer1,
            "answer2": caprice.answer2,
            "timestamp": caprice.timestamp
        ]

        if !caprice.imageURL.isEmpty {
            data["imageUrl"] = caprice.imageURL
        }

        let document = try await database
            .collection("caprices")
            .addDocument(data: data)

        return document.documentID
    }
    func getCaprices(
        userID: String,
        limit: Int
    ) async throws -> [Caprice] {
        let snapshot = try await database
            .collection("caprices")
            .whereField("userId", isEqualTo: userID)
            .order(by: "timestamp", descending: true)
            .limit(to: limit)
            .getDocuments(source: readSource)

        return snapshot.documents.map { document in
            let data = document.data()

            return Caprice(
                id: document.documentID,
                userID: data["userId"] as? String ?? "",
                type: data["type"] as? String ?? "",
                question: data["question"] as? String ?? "",
                answer1: data["answer1"] as? String ?? "",
                answer2: data["answer2"] as? String ?? "",
                timestamp: data["timestamp"] as? Int64 ?? 0,
                imageURL: data["imageUrl"] as? String ?? ""
            )
        }
    }
}
