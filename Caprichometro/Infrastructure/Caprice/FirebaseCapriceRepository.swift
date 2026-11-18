//
//  FirebaseCapriceRepository.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import FirebaseFirestore
import FirebaseAuth
import Foundation

@MainActor
private final class CapriceReadCache {
    private struct Entry {
        let caprices: [Caprice]
        let cachedAt: Date
    }

    private struct InFlightRequest {
        let id: UUID
        let task: Task<[Caprice], Error>
    }

    static let shared = CapriceReadCache()

    private let timeToLive: TimeInterval = 30
    private var entries: [String: Entry] = [:]
    private var inFlightRequests: [String: InFlightRequest] = [:]
    private var revisions: [String: Int] = [:]

    func caprices(
        for userID: String,
        load: @escaping @MainActor () async throws -> [Caprice]
    ) async throws -> [Caprice] {
        removeExpiredEntries(relativeTo: Date())
        if let entry = entries[userID] {
            let age = Date().timeIntervalSince(entry.cachedAt)
            if age >= 0, age < timeToLive {
                return entry.caprices
            }
            entries[userID] = nil
        }

        if let inFlight = inFlightRequests[userID] {
            return try await inFlight.task.value
        }

        let requestID = UUID()
        let revision = revisions[userID, default: 0]
        let task = Task { @MainActor in
            try await load()
        }
        inFlightRequests[userID] = InFlightRequest(
            id: requestID,
            task: task
        )

        do {
            let caprices = try await task.value
            if revisions[userID, default: 0] == revision {
                entries[userID] = Entry(caprices: caprices, cachedAt: Date())
            }
            if inFlightRequests[userID]?.id == requestID {
                inFlightRequests[userID] = nil
            }
            return caprices
        } catch {
            if inFlightRequests[userID]?.id == requestID {
                inFlightRequests[userID] = nil
            }
            throw error
        }
    }

    private func removeExpiredEntries(relativeTo now: Date) {
        entries = entries.filter { _, entry in
            let age = now.timeIntervalSince(entry.cachedAt)
            return age >= 0 && age < timeToLive
        }
    }

    func invalidate(userID: String) {
        entries[userID] = nil
        revisions[userID, default: 0] += 1
        inFlightRequests[userID] = nil
    }
}

@MainActor
final class FirestoreCapriceRepository: CapriceRepository, FinalDecisionRepository {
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
            "timestamp": caprice.timestamp,
            "visibleToUserIds": caprice.visibleToUserIDs
        ]

        if !caprice.imageURL.isEmpty {
            data["imageUrl"] = caprice.imageURL
        }
        if let price = caprice.price {
            data["price"] = price
        }
        if let nearbyCell = caprice.nearbyCell {
            data["nearbyCell"] = nearbyCell
        }
        if let locationCell = caprice.locationCell {
            data["locationCell"] = locationCell
        }

        let document = try await database
            .collection("caprices")
            .addDocument(data: data)

        CapriceReadCache.shared.invalidate(userID: caprice.userID)
        return document.documentID
    }

    func setFinalDecision(
        capriceID: String,
        authorID: String,
        option: Int,
        decidedAt: Int64
    ) async throws {
        guard Auth.auth().currentUser?.uid == authorID else {
            throw AuthenticationError.invalidCredentials
        }

        try await database.collection("caprices").document(capriceID).updateData([
            "finalDecision": option,
            "finalDecisionAt": decidedAt
        ])
        CapriceReadCache.shared.invalidate(userID: authorID)
    }

    func deleteCaprices(for userID: String) async throws {
        CapriceReadCache.shared.invalidate(userID: userID)
        while true {
            try ensureDeletionSession(userID)
            let snapshot = try await database.collection("caprices")
                .whereField("userId", isEqualTo: userID)
                .limit(to: 450).getDocuments(source: .server)
            try ensureDeletionSession(userID)
            guard !snapshot.isEmpty else { return }

            for document in snapshot.documents {
                // El padre debe seguir existiendo si falla la limpieza de sus votos.
                try await deleteVotes(in: document.reference, for: userID)
                try ensureDeletionSession(userID)
                // Las fotos Base64 pueden ser grandes: no agrupar todos los padres.
                try await document.reference.delete()
            }
        }
    }

    private func deleteVotes(in caprice: DocumentReference, for userID: String) async throws {
        while true {
            try ensureDeletionSession(userID)
            let snapshot = try await caprice.collection("votes")
                .limit(to: 450).getDocuments(source: .server)
            try ensureDeletionSession(userID)
            guard !snapshot.isEmpty else { return }
            let batch = database.batch()
            for document in snapshot.documents { batch.deleteDocument(document.reference) }
            try await batch.commit()
        }
    }

    private func ensureDeletionSession(_ userID: String) throws {
        guard !userID.isEmpty, Auth.auth().currentUser?.uid == userID else {
            throw AuthenticationError.invalidCredentials
        }
    }

    func getCaprices(
        userID: String,
        limit: Int
    ) async throws -> [Caprice] {
        guard limit > 0 else { return [] }
        try Task.checkCancellation()

        let caprices: [Caprice]
        if readSource == .server {
            caprices = try await CapriceReadCache.shared.caprices(for: userID) { [self] in
                try await fetchCaprices(userID: userID)
            }
        } else {
            caprices = try await fetchCaprices(userID: userID)
        }
        try Task.checkCancellation()
        return Array(caprices.prefix(limit))
    }

    private func fetchCaprices(userID: String) async throws -> [Caprice] {
        try Task.checkCancellation()
        // Como Android: consulta simple, sin índice compuesto de usuario + fecha.
        let snapshot = try await database
            .collection("caprices")
            .whereField("userId", isEqualTo: userID)
            .getDocuments(source: readSource)
        try Task.checkCancellation()

        let caprices = snapshot.documents.map { document in
            let data = document.data()
            let rawVisibleToUserIDs = data["visibleToUserIds"]
            let visibleToUserIDs = rawVisibleToUserIDs == nil
                ? []
                : (rawVisibleToUserIDs as? [String] ?? [data["userId"] as? String ?? ""])

            return Caprice(
                id: document.documentID,
                userID: data["userId"] as? String ?? "",
                type: data["type"] as? String ?? "",
                question: data["question"] as? String ?? "",
                answer1: data["answer1"] as? String ?? "",
                answer2: data["answer2"] as? String ?? "",
                price: data["price"] as? Double,
                timestamp: data["timestamp"] as? Int64 ?? 0,
                imageURL: data["imageUrl"] as? String ?? "",
                visibleToUserIDs: visibleToUserIDs,
                nearbyCell: data["nearbyCell"] as? String,
                locationCell: data["locationCell"] as? String,
                finalDecision: data["finalDecision"] as? Int,
                finalDecisionAt: data["finalDecisionAt"] as? Int64
            )
        }
        // El límite se aplica después de ordenar, para conservar los más recientes.
        return caprices.sorted {
            if $0.timestamp != $1.timestamp { return $0.timestamp > $1.timestamp }
            return $0.id < $1.id
        }
    }
}
