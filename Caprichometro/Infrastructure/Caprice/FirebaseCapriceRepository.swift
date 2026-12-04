//
//  FirebaseCapriceRepository.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import FirebaseFirestore
import FirebaseAuth
import Foundation

private struct FriendsCapriceBatchRead {
    let caprices: [Caprice]
    let isComplete: Bool
}

@MainActor
private final class CapriceReadCache {
    private struct Entry {
        let caprices: [Caprice]
        let cachedAt: Date
        let fetchedLimit: Int
        let isComplete: Bool
    }

    private struct InFlightRequest {
        let id: UUID
        let limit: Int
        let revision: Int
        let task: Task<FriendsCapriceBatchRead, Error>
    }

    static let shared = CapriceReadCache()

    private let timeToLive: TimeInterval = 30
    private var entries: [String: Entry] = [:]
    private var inFlightRequests: [String: InFlightRequest] = [:]
    private var batchRequestUserIDs: [UUID: Set<String>] = [:]
    private var revisions: [String: Int] = [:]
    private var sessionGeneration = 0

    func caprices(
        for userIDs: [String],
        limitPerUser: Int,
        load: @escaping @MainActor () async throws -> FriendsCapriceBatchRead
    ) async throws -> [Caprice] {
        let userIDs = Array(Set(userIDs).filter { !$0.isEmpty }).sorted()
        guard !userIDs.isEmpty else { return [] }
        let requestSessionGeneration = sessionGeneration
        let now = Date()
        removeExpiredEntries(relativeTo: now)

        let cachedEntries = userIDs.compactMap { userID -> [Caprice]? in
            guard let entry = entries[userID] else { return nil }
            let age = now.timeIntervalSince(entry.cachedAt)
            let hasEnoughData = entry.isComplete || entry.fetchedLimit >= limitPerUser
            return age >= 0 && age < timeToLive && hasEnoughData ? entry.caprices : nil
        }
        if cachedEntries.count == userIDs.count {
            return cachedEntries.flatMap { $0 }
        }

        let startingRevisions = Dictionary(
            uniqueKeysWithValues: userIDs.map { ($0, revisions[$0, default: 0]) }
        )
        let requestID = UUID()
        batchRequestUserIDs[requestID] = Set(userIDs)
        defer { batchRequestUserIDs[requestID] = nil }

        let result = try await load()
        try Task.checkCancellation()
        guard sessionGeneration == requestSessionGeneration else {
            throw CancellationError()
        }
        if result.isComplete {
            let capricesByUserID = Dictionary(grouping: result.caprices, by: \.userID)
            let cachedAt = Date()
            for userID in userIDs where revisions[userID, default: 0] == startingRevisions[userID] {
                entries[userID] = Entry(
                    caprices: capricesByUserID[userID] ?? [],
                    cachedAt: cachedAt,
                    fetchedLimit: limitPerUser,
                    isComplete: true
                )
            }
        }
        return result.caprices
    }

    func caprices(
        for userID: String,
        limit: Int,
        load: @escaping @MainActor () async throws -> FriendsCapriceBatchRead
    ) async throws -> [Caprice] {
        let requestSessionGeneration = sessionGeneration
        removeExpiredEntries(relativeTo: Date())
        if let entry = entries[userID] {
            let age = Date().timeIntervalSince(entry.cachedAt)
            let hasEnoughData = entry.isComplete || entry.fetchedLimit >= limit
            if age >= 0, age < timeToLive, hasEnoughData {
                return Array(entry.caprices.prefix(limit))
            }
        }

        if let inFlight = inFlightRequests[userID] {
            let result = try await inFlight.task.value
            try Task.checkCancellation()
            guard sessionGeneration == requestSessionGeneration else {
                throw CancellationError()
            }
            if revisions[userID, default: 0] == inFlight.revision {
                entries[userID] = Entry(
                    caprices: result.caprices,
                    cachedAt: Date(),
                    fetchedLimit: inFlight.limit,
                    isComplete: result.isComplete
                )
            }
            if inFlightRequests[userID]?.id == inFlight.id {
                inFlightRequests[userID] = nil
            }
            if inFlight.limit >= limit || result.isComplete {
                return Array(result.caprices.prefix(limit))
            }
        }

        let requestID = UUID()
        let revision = revisions[userID, default: 0]
        let task = Task { @MainActor in
            try await load()
        }
        inFlightRequests[userID] = InFlightRequest(
            id: requestID,
            limit: limit,
            revision: revision,
            task: task
        )

        do {
            let result = try await task.value
            try Task.checkCancellation()
            guard sessionGeneration == requestSessionGeneration else {
                throw CancellationError()
            }
            if revisions[userID, default: 0] == revision {
                entries[userID] = Entry(
                    caprices: result.caprices,
                    cachedAt: Date(),
                    fetchedLimit: limit,
                    isComplete: result.isComplete
                )
            }
            if inFlightRequests[userID]?.id == requestID {
                inFlightRequests[userID] = nil
            }
            return Array(result.caprices.prefix(limit))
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

    func clear() {
        sessionGeneration += 1
        let batchUserIDs = batchRequestUserIDs.values.reduce(into: Set<String>()) {
            $0.formUnion($1)
        }
        let affectedUserIDs = Set(entries.keys)
            .union(inFlightRequests.keys)
            .union(batchUserIDs)
        for userID in affectedUserIDs {
            revisions[userID, default: 0] += 1
        }
        inFlightRequests.values.forEach { $0.task.cancel() }
        inFlightRequests.removeAll()
        batchRequestUserIDs.removeAll()
        entries.removeAll()
    }
}

@MainActor
final class FirestoreCapriceRepository: CapriceRepository, FinalDecisionRepository {
    private static let friendsBatchDocumentLimit = 200

    private let database: Firestore
    private let readSource: FirestoreSource

    init(database: Firestore, readSource: FirestoreSource = .default) {
        self.database = database
        self.readSource = readSource
    }

    static func clearSessionCache() {
        CapriceReadCache.shared.clear()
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

        if let price = caprice.price {
            data["price"] = price
        }
        if let nearbyCell = caprice.nearbyCell {
            data["nearbyCell"] = nearbyCell
        }
        if let locationCell = caprice.locationCell {
            data["locationCell"] = locationCell
        }

        let document = database.collection("caprices").document()
        if !caprice.imageURL.isEmpty {
            data["hasImage"] = true
            let mediaReference = document.collection("media").document("image")
            let mediaData: [String: Any] = [
                "imageUrl": caprice.imageURL,
                "userId": caprice.userID,
                "createdAt": caprice.timestamp
            ]
            let batch = database.batch()
            batch.setData(data, forDocument: document)
            batch.setData(mediaData, forDocument: mediaReference)
            try await batch.commit()
        } else {
            try await document.setData(data)
        }

        CapriceReadCache.shared.invalidate(userID: caprice.userID)
        return document.documentID
    }

    func updateCaprice(_ caprice: Caprice) async throws {
        try ensureDeletionSession(caprice.userID)

        var updates: [String: Any] = [
            "type": caprice.type,
            "question": caprice.question,
            "answer1": caprice.answer1,
            "answer2": caprice.answer2,
            "hasImage": caprice.hasImage
        ]
        if let price = caprice.price {
            updates["price"] = price
        } else {
            updates["price"] = FieldValue.delete()
        }

        try await database.collection("caprices")
            .document(caprice.id)
            .updateData(updates)
        CapriceReadCache.shared.invalidate(userID: caprice.userID)
    }

    func deleteCaprice(id: String, ownerID: String) async throws {
        try ensureDeletionSession(ownerID)
        CapriceReadCache.shared.invalidate(userID: ownerID)

        let document = database.collection("caprices").document(id)
        let snapshot = try await document.getDocument(source: .server)
        try ensureDeletionSession(ownerID)
        guard snapshot.exists else { throw CapriceRepositoryError.capriceNotFound }
        guard snapshot.data()?["userId"] as? String == ownerID else {
            throw AuthenticationError.invalidCredentials
        }

        // Keep the parent if any child cleanup fails, so a retry can finish it.
        try await deleteSubcollection("votes", in: document, for: ownerID)
        try await deleteSubcollection("media", in: document, for: ownerID)
        try await deleteSubcollection("comments", in: document, for: ownerID)
        // Reports are private to each reporter and cannot be listed by the caprice owner.
        // Do not let that denied query prevent deleting the caprice itself.
        try ensureDeletionSession(ownerID)
        try await document.delete()
        CapriceReadCache.shared.invalidate(userID: ownerID)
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
                // El padre debe seguir existiendo si falla la limpieza de sus subcolecciones.
                try await deleteSubcollection("votes", in: document.reference, for: userID)
                try await deleteSubcollection("media", in: document.reference, for: userID)
                try await deleteSubcollection("comments", in: document.reference, for: userID)
                // Reports are private to each reporter and cannot be listed by the caprice owner.
                try ensureDeletionSession(userID)
                // Las fotos Base64 pueden ser grandes: no agrupar todos los padres.
                try await document.reference.delete()
            }
        }
    }

    private func deleteSubcollection(
        _ name: String,
        in caprice: DocumentReference,
        for userID: String
    ) async throws {
        while true {
            try ensureDeletionSession(userID)
            let snapshot = try await caprice.collection(name)
                // Image data URIs can make a multi-document batch exceed Firestore's 10 MiB limit.
                .limit(to: name == "media" ? 1 : 450).getDocuments(source: .server)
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

    func countCaprices(for userID: String) async throws -> Int {
        let snapshot = try await database.collection("caprices")
            .whereField("userId", isEqualTo: userID)
            .count
            .getAggregation(source: .server)
        return snapshot.count.intValue
    }

    func getCaprices(
        userID: String,
        limit: Int
    ) async throws -> [Caprice] {
        guard !userID.isEmpty, limit > 0 else { return [] }
        try Task.checkCancellation()

        let caprices: [Caprice]
        if readSource == .server {
            caprices = try await CapriceReadCache.shared.caprices(for: userID, limit: limit) { [self] in
                try await fetchCaprices(userID: userID, limit: limit)
            }
        } else {
            caprices = try await fetchCaprices(userID: userID, limit: limit).caprices
        }
        try Task.checkCancellation()
        return Array(caprices.prefix(limit))
    }

    func getCaprices(
        userIDs: [String],
        limitPerUser: Int
    ) async throws -> [Caprice] {
        guard limitPerUser > 0 else { return [] }
        let userIDs = Array(Set(userIDs).filter { !$0.isEmpty }).sorted()
        guard !userIDs.isEmpty else { return [] }
        try Task.checkCancellation()

        let caprices: [Caprice]
        if readSource == .server {
            caprices = try await CapriceReadCache.shared.caprices(
                for: userIDs,
                limitPerUser: limitPerUser
            ) { [self] in
                try await fetchCaprices(
                    userIDs: userIDs,
                    limitPerBatch: Self.friendsBatchDocumentLimit
                )
            }
        } else {
            caprices = try await fetchCaprices(
                userIDs: userIDs,
                limitPerBatch: Self.friendsBatchDocumentLimit
            ).caprices
        }
        try Task.checkCancellation()
        let capricesByUserID = Dictionary(grouping: caprices, by: \.userID)
        return userIDs.flatMap { userID in
            (capricesByUserID[userID] ?? [])
                .sorted {
                    if $0.timestamp != $1.timestamp { return $0.timestamp > $1.timestamp }
                    return $0.id < $1.id
                }
                .prefix(limitPerUser)
        }
    }

    private func fetchCaprices(userID: String, limit: Int) async throws -> FriendsCapriceBatchRead {
        try Task.checkCancellation()
        let baseQuery = database.collection("caprices")
            .whereField("userId", isEqualTo: userID)

        let snapshot: QuerySnapshot
        do {
            snapshot = try await baseQuery
                .order(by: "timestamp", descending: true)
                .limit(to: limit)
                .getDocuments(source: readSource)
        } catch {
            guard isFailedPrecondition(error) else { throw error }

            // Como Android, si falta el índice ordenamos localmente una muestra acotada.
            let fallbackLimit = max(limit, 100)
            let fallbackSnapshot = try await baseQuery
                .limit(to: fallbackLimit)
                .getDocuments(source: readSource)
            try Task.checkCancellation()
            let fallbackCaprices = fallbackSnapshot.documents.compactMap { document in
                FirestoreCapriceDecoder.decodePermissive(
                    id: document.documentID,
                    data: document.data()
                )
            }
            let sorted = fallbackCaprices.sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp > $1.timestamp }
                return $0.id < $1.id
            }
            return FriendsCapriceBatchRead(
                caprices: Array(sorted.prefix(limit)),
                isComplete: fallbackSnapshot.documents.count < fallbackLimit
            )
        }

        try Task.checkCancellation()
        let caprices = snapshot.documents.compactMap { document in
            FirestoreCapriceDecoder.decodePermissive(
                id: document.documentID,
                data: document.data()
            )
        }
        return FriendsCapriceBatchRead(
            caprices: caprices,
            isComplete: snapshot.documents.count < limit
        )
    }

    private func fetchCaprices(
        userIDs: [String],
        limitPerBatch: Int
    ) async throws -> FriendsCapriceBatchRead {
        var caprices: [Caprice] = []
        var isComplete = true
        for lowerBound in stride(from: 0, to: userIDs.count, by: 30) {
            try Task.checkCancellation()
            let upperBound = min(lowerBound + 30, userIDs.count)
            let userIDBatch = Array(userIDs[lowerBound..<upperBound])
            do {
                let snapshot = try await database.collection("caprices")
                    .whereField("userId", in: userIDBatch)
                    .order(by: "timestamp", descending: true)
                    .limit(to: limitPerBatch)
                    .getDocuments(source: readSource)
                try Task.checkCancellation()
                isComplete = isComplete && snapshot.documents.count < limitPerBatch
                caprices.append(contentsOf: snapshot.documents.compactMap { document in
                    FirestoreCapriceDecoder.decodePermissive(
                        id: document.documentID,
                        data: document.data()
                    )
                })
            } catch {
                guard isFailedPrecondition(error) else { throw error }

                // Android falls back to one author at a time when the composite index is missing.
                for userID in userIDBatch {
                    try Task.checkCancellation()
                    let authorRead = try await fetchCaprices(
                        userID: userID,
                        limit: limitPerBatch
                    )
                    caprices.append(contentsOf: authorRead.caprices)
                    isComplete = isComplete && authorRead.isComplete
                }
            }
        }

        let capricesByUserID = Dictionary(grouping: caprices, by: \.userID)
        let sortedCaprices = userIDs.flatMap { userID in
            (capricesByUserID[userID] ?? [])
                .sorted {
                    if $0.timestamp != $1.timestamp { return $0.timestamp > $1.timestamp }
                    return $0.id < $1.id
                }
        }
        return FriendsCapriceBatchRead(caprices: sortedCaprices, isComplete: isComplete)
    }

    private func isFailedPrecondition(_ error: Error) -> Bool {
        let firestoreError = error as NSError
        return firestoreError.domain == FirestoreErrorDomain
            && firestoreError.code == FirestoreErrorCode.failedPrecondition.rawValue
    }
}
