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
    private var revisions: [String: Int] = [:]

    func caprices(
        for userIDs: [String],
        limitPerUser: Int,
        load: @escaping @MainActor () async throws -> FriendsCapriceBatchRead
    ) async throws -> [Caprice] {
        let userIDs = Array(Set(userIDs).filter { !$0.isEmpty }).sorted()
        guard !userIDs.isEmpty else { return [] }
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
        let result = try await load()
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
