//
//  FirestoreFriendshipRepository.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import FirebaseFirestore
import FirebaseAuth

@MainActor
private final class FriendshipBlockCache {
    private struct Entry<Value: Sendable> {
        let value: Value
        let storedAt: TimeInterval
    }

    private struct Flight<Value: Sendable> {
        let id: UUID
        let task: Task<Value, Error>
    }

    private struct PairKey: Hashable {
        let first: String
        let second: String

        init(_ userID: String, _ otherUserID: String) {
            if userID <= otherUserID {
                first = userID
                second = otherUserID
            } else {
                first = otherUserID
                second = userID
            }
        }
    }

    static let shared = FriendshipBlockCache()

    private let timeToLive: TimeInterval = 15
    private var blockedIDs: [String: Entry<Set<String>>] = [:]
    private var blockedIDsFlights: [String: Flight<Set<String>>] = [:]
    private var pairStates: [PairKey: Entry<Bool>] = [:]
    private var pairFlights: [PairKey: Flight<Bool>] = [:]

    func blockedUserIDs(
        for userID: String,
        load: @escaping @MainActor () async throws -> Set<String>
    ) async throws -> Set<String> {
        if let entry = blockedIDs[userID], isFresh(entry.storedAt) {
            return entry.value
        }

        let flight: Flight<Set<String>>
        if let existingFlight = blockedIDsFlights[userID] {
            flight = existingFlight
        } else {
            let createdFlight = Flight(
                id: UUID(),
                task: Task { @MainActor in try await load() }
            )
            blockedIDsFlights[userID] = createdFlight
            flight = createdFlight
        }

        do {
            let value = try await flight.task.value
            if blockedIDsFlights[userID]?.id == flight.id {
                blockedIDs[userID] = Entry(
                    value: value,
                    storedAt: ProcessInfo.processInfo.systemUptime
                )
                blockedIDsFlights[userID] = nil
            }
            return value
        } catch {
            if blockedIDsFlights[userID]?.id == flight.id {
                blockedIDsFlights[userID] = nil
            }
            throw error
        }
    }

    func isBlocked(
        between userID: String,
        and otherUserID: String,
        load: @escaping @MainActor () async throws -> Bool
    ) async throws -> Bool {
        let key = PairKey(userID, otherUserID)
        if let entry = pairStates[key], isFresh(entry.storedAt) {
            return entry.value
        }

        let flight: Flight<Bool>
        if let existingFlight = pairFlights[key] {
            flight = existingFlight
        } else {
            let createdFlight = Flight(
                id: UUID(),
                task: Task { @MainActor in try await load() }
            )
            pairFlights[key] = createdFlight
            flight = createdFlight
        }

        do {
            let value = try await flight.task.value
            if pairFlights[key]?.id == flight.id {
                pairStates[key] = Entry(
                    value: value,
                    storedAt: ProcessInfo.processInfo.systemUptime
                )
                pairFlights[key] = nil
            }
            return value
        } catch {
            if pairFlights[key]?.id == flight.id {
                pairFlights[key] = nil
            }
            throw error
        }
    }

    func invalidate(_ userID: String, and otherUserID: String) {
        for id in [userID, otherUserID] {
            blockedIDs[id] = nil
            blockedIDsFlights[id]?.task.cancel()
            blockedIDsFlights[id] = nil
        }

        let key = PairKey(userID, otherUserID)
        pairStates[key] = nil
        pairFlights[key]?.task.cancel()
        pairFlights[key] = nil
    }

    func clear() {
        blockedIDsFlights.values.forEach { $0.task.cancel() }
        pairFlights.values.forEach { $0.task.cancel() }
        blockedIDs.removeAll()
        blockedIDsFlights.removeAll()
        pairStates.removeAll()
        pairFlights.removeAll()
    }

    private func isFresh(_ storedAt: TimeInterval) -> Bool {
        ProcessInfo.processInfo.systemUptime - storedAt < timeToLive
    }
}

@MainActor
final class FirestoreFriendshipRepository: FriendshipRepository {
    private let database: Firestore

    init(database: Firestore? = nil) {
        self.database = database ?? Firestore.firestore()
    }

    static func clearBlockCache() {
        FriendshipBlockCache.shared.clear()
    }

    private static let transactionErrorDomain =
        "Caprichometro.FriendshipRepository"

    private static let relationshipAlreadyExistsCode = 1
    private static let friendshipNotFoundCode = 2
    private static let cannotRespondCode = 3
    private static let invalidFriendshipDataCode = 4
    private static let cannotRemoveCode = 5
    private static let userBlockedCode = 6
    func sendRequest(
        from requesterID: String,
        to recipientID: String
    ) async throws {
        let memberIDs = [requesterID, recipientID].sorted()
        let friendshipID = memberIDs.joined(separator: "_")

        let friendshipReference = database
            .collection("friendships")
            .document(friendshipID)

        let requestData: [String: Any] = [
            "memberIDs": memberIDs,
            "requestedBy": requesterID,
            "status": FriendshipStatus.pending.rawValue,
            "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]

        let firestore = self.database

        do {
            _ = try await database.runTransaction {
                transaction, errorPointer -> Any? in

                let snapshot: DocumentSnapshot

                do {
                    snapshot = try transaction.getDocument(
                        friendshipReference
                    )
                    if try Self.relationshipIsBlocked(
                        between: requesterID, and: recipientID,
                        in: firestore, transaction: transaction
                    ) {
                        errorPointer?.pointee = NSError(
                            domain: Self.transactionErrorDomain,
                            code: Self.userBlockedCode,
                            userInfo: nil
                        )
                        return nil
                    }
                } catch let readError as NSError {
                    errorPointer?.pointee = readError
                    return nil
                }

                if snapshot.exists,
                   !Self.canResendFriendRequest(
                       data: snapshot.data() ?? [:],
                       between: requesterID,
                       and: recipientID
                   ) {
                    errorPointer?.pointee = NSError(
                        domain: Self.transactionErrorDomain,
                        code: Self.relationshipAlreadyExistsCode,
                        userInfo: [
                            NSLocalizedDescriptionKey:
                                "Ya existe una relación entre estos usuarios."
                        ]
                    )
                    return nil
                }

                transaction.setData(
                    requestData,
                    forDocument: friendshipReference
                )

                return nil
            }
        } catch {
            let transactionError = error as NSError

            if transactionError.domain == Self.transactionErrorDomain,
               transactionError.code == Self.relationshipAlreadyExistsCode {
                throw FriendshipRepositoryError.relationshipAlreadyExists
            }

            if transactionError.domain == Self.transactionErrorDomain,
               transactionError.code == Self.userBlockedCode {
                throw FriendshipRepositoryError.userBlocked
            }

            throw error
        }
    }
    func incomingRequests(for userID: String) async throws -> [Friendship] {
        let snapshot = try await database
            .collection("friendships")
            .whereField("memberIDs", arrayContains: userID)
            .whereField("status", isEqualTo: FriendshipStatus.pending.rawValue)
            .getDocuments()

        return snapshot.documents.compactMap { document -> Friendship? in
            guard let friendship = Self.decodeFriendship(
                id: document.documentID,
                data: document.data(),
                for: userID,
                expectedStatus: .pending
            ), friendship.requestedBy != userID else {
                return nil
            }

            return friendship
        }
    }

    func acceptedFriendships(for userID: String) async throws -> [Friendship] {
        let snapshot = try await database
            .collection("friendships")
            .whereField("memberIDs", arrayContains: userID)
            .whereField("status", isEqualTo: FriendshipStatus.accepted.rawValue)
            .getDocuments()

        return snapshot.documents.compactMap { document in
            Self.decodeFriendship(
                id: document.documentID,
                data: document.data(),
                for: userID,
                expectedStatus: .accepted
            )
        }
    }
    
    func observeFriendships(
        for userID: String
    ) -> AsyncThrowingStream<[Friendship], Error> {
        let query = database
            .collection("friendships")
            .whereField("memberIDs", arrayContains: userID)

        return AsyncThrowingStream(
            bufferingPolicy: .bufferingNewest(1)
        ) { continuation in
            let observationTask = Task { @MainActor in
                do {
                    for try await snapshot in query.snapshots {
                        try Task.checkCancellation()

                        let friendships = snapshot.documents.compactMap {
                            document -> Friendship? in

                            let data = document.data()

                            guard
                                let rawStatus = data["status"] as? String,
                                let status = FriendshipStatus(
                                    rawValue: rawStatus
                                )
                            else {
                                return nil
                            }

                            return Self.decodeFriendship(
                                id: document.documentID,
                                data: data,
                                for: userID,
                                expectedStatus: status
                            )
                        }

                        continuation.yield(friendships)
                    }

                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                observationTask.cancel()
            }
        }
    }

    static func decodeFriendship(
        id: String,
        data: [String: Any],
        for userID: String,
        expectedStatus: FriendshipStatus
    ) -> Friendship? {
        guard
            let memberIDs = data["memberIDs"] as? [String],
            let requesterID = data["requestedBy"] as? String,
            let statusRawValue = data["status"] as? String,
            let status = FriendshipStatus(rawValue: statusRawValue),
            let createdAt = data["createdAt"] as? Timestamp,
            let updatedAt = data["updatedAt"] as? Timestamp,
            memberIDs.count == 2,
            Set(memberIDs).count == 2,
            memberIDs.allSatisfy({ !$0.isEmpty }),
            memberIDs.contains(userID),
            memberIDs.contains(requesterID),
            status == expectedStatus
        else {
            print("[FriendRequests] Se omitió una relación con datos inválidos.")
            return nil
        }

        return Friendship(
            id: id,
            memberIDs: memberIDs,
            requestedBy: requesterID,
            status: status,
            createdAt: createdAt.dateValue(),
            updatedAt: updatedAt.dateValue()
        )
    }

    nonisolated static func canRemoveFriendship(
        data: [String: Any],
        between userID: String,
        and friendID: String
    ) -> Bool {
        guard
            !userID.isEmpty,
            !friendID.isEmpty,
            userID != friendID,
            let memberIDs = data["memberIDs"] as? [String],
            memberIDs.count == 2,
            Set(memberIDs) == Set([userID, friendID]),
            data["status"] as? String == "accepted"
        else {
            return false
        }

        return true
    }

    nonisolated static func canResendFriendRequest(
        data: [String: Any],
        between userID: String,
        and friendID: String
    ) -> Bool {
        guard
            !userID.isEmpty,
            !friendID.isEmpty,
            userID != friendID,
            let memberIDs = data["memberIDs"] as? [String],
            memberIDs.count == 2,
            Set(memberIDs) == Set([userID, friendID]),
            let status = data["status"] as? String,
            status == "declined" || status == "rejected"
        else {
            return false
        }

        return true
    }

    func deleteBlocks(for userID: String) async throws {
        while true {
            guard !userID.isEmpty, Auth.auth().currentUser?.uid == userID else {
                throw AuthenticationError.invalidCredentials
            }
            let snapshot = try await database.collection("userBlocks").document(userID)
                .collection("blockedUsers").limit(to: 450).getDocuments(source: .server)
            guard Auth.auth().currentUser?.uid == userID else {
                throw AuthenticationError.invalidCredentials
            }
            guard !snapshot.isEmpty else { return }
            let batch = database.batch()
            for document in snapshot.documents { batch.deleteDocument(document.reference) }
            try await batch.commit()
        }
    }

    func deleteFriendships(for userID: String) async throws {
        // Lotes acotados, también para cuentas con muchas relaciones.
        while true {
            guard Auth.auth().currentUser?.uid == userID else {
                throw AuthenticationError.invalidCredentials
            }
            let snapshot = try await database.collection("friendships")
                .whereField("memberIDs", arrayContains: userID)
                .limit(to: 450).getDocuments(source: .server)
            guard Auth.auth().currentUser?.uid == userID else {
                throw AuthenticationError.invalidCredentials
            }
            guard !snapshot.isEmpty else { return }
            let batch = database.batch()
            for document in snapshot.documents { batch.deleteDocument(document.reference) }
            try await batch.commit()
        }
    }

    func removeFriendship(between userID: String, and friendID: String) async throws {
        let friendshipID = [userID, friendID].sorted().joined(separator: "_")
        let reference = database.collection("friendships").document(friendshipID)

        do {
            _ = try await database.runTransaction { transaction, errorPointer -> Any? in
                let snapshot: DocumentSnapshot
                do {
                    snapshot = try transaction.getDocument(reference)
                } catch let readError as NSError {
                    errorPointer?.pointee = readError
                    return nil
                }

                // Another participant may already have removed the friendship.
                guard snapshot.exists else { return nil }

                guard let data = snapshot.data(),
                      Self.canRemoveFriendship(data: data, between: userID, and: friendID)
                else {
                    errorPointer?.pointee = NSError(
                        domain: Self.transactionErrorDomain,
                        code: Self.cannotRemoveCode,
                        userInfo: nil
                    )
                    return nil
                }

                transaction.deleteDocument(reference)
                return nil
            }
        } catch {
            let transactionError = error as NSError
            if transactionError.domain == Self.transactionErrorDomain,
               transactionError.code == Self.cannotRemoveCode {
                throw FriendshipRepositoryError.cannotRemoveFriendship
            }
            throw error
        }
    }

    private nonisolated static func blockReference(
        from blockerID: String,
        to blockedUserID: String,
        in database: Firestore
    ) -> DocumentReference {
        database.collection("userBlocks").document(blockerID)
            .collection("blockedUsers").document(blockedUserID)
    }

    private nonisolated static func relationshipIsBlocked(
        between userID: String,
        and otherUserID: String,
        in database: Firestore,
        transaction: Transaction
    ) throws -> Bool {
        let outgoing = try transaction.getDocument(
            blockReference(from: userID, to: otherUserID, in: database)
        )
        let incoming = try transaction.getDocument(
            blockReference(from: otherUserID, to: userID, in: database)
        )
        return outgoing.exists || incoming.exists
    }

    func isBlocked(between userID: String, and otherUserID: String) async throws -> Bool {
        let database = self.database
        return try await FriendshipBlockCache.shared.isBlocked(
            between: userID,
            and: otherUserID
        ) { [database] in
            async let outgoing = Self.blockReference(
                from: userID, to: otherUserID, in: database
            ).getDocument()
            async let incoming = Self.blockReference(
                from: otherUserID, to: userID, in: database
            ).getDocument()

            let (outgoingSnapshot, incomingSnapshot) = try await (outgoing, incoming)
            return outgoingSnapshot.exists || incomingSnapshot.exists
        }
    }

    func blockedUserIDs(for userID: String) async throws -> [String] {
        let database = self.database
        let blockedIDs = try await FriendshipBlockCache.shared.blockedUserIDs(
            for: userID
        ) { [database] in
            let snapshot = try await database.collection("userBlocks").document(userID)
                .collection("blockedUsers").getDocuments()
            return Set(snapshot.documents.map(\.documentID))
        }
        return blockedIDs.sorted()
    }

    func unblockUser(_ blockedUserID: String, by blockerID: String) async throws {
        try await Self.blockReference(
            from: blockerID, to: blockedUserID, in: database
        ).delete()
        FriendshipBlockCache.shared.invalidate(blockerID, and: blockedUserID)
    }

    func blockUser(_ blockedUserID: String, by blockerID: String) async throws {
        let database = self.database
        let blockReference = Self.blockReference(from: blockerID, to: blockedUserID, in: database)
        let friendshipID = [blockerID, blockedUserID].sorted().joined(separator: "_")
        let friendshipReference = database.collection("friendships").document(friendshipID)

        do {
            _ = try await database.runTransaction { transaction, errorPointer -> Any? in
                let friendship: DocumentSnapshot
                let existingBlock: DocumentSnapshot
                do {
                    friendship = try transaction.getDocument(friendshipReference)
                    existingBlock = try transaction.getDocument(blockReference)
                } catch let readError as NSError {
                    errorPointer?.pointee = readError
                    return nil
                }

                if friendship.exists {
                    guard let members = friendship.data()?["memberIDs"] as? [String],
                          members.count == 2,
                          Set(members) == Set([blockerID, blockedUserID]) else {
                        errorPointer?.pointee = NSError(
                            domain: Self.transactionErrorDomain,
                            code: Self.invalidFriendshipDataCode,
                            userInfo: nil
                        )
                        return nil
                    }
                }

                if !existingBlock.exists {
                    transaction.setData(
                        ["createdAt": FieldValue.serverTimestamp()],
                        forDocument: blockReference
                    )
                }
                if friendship.exists {
                    transaction.deleteDocument(friendshipReference)
                }
                return nil
            }
            FriendshipBlockCache.shared.invalidate(blockerID, and: blockedUserID)
        } catch {
            let transactionError = error as NSError
            if transactionError.domain == Self.transactionErrorDomain,
               transactionError.code == Self.invalidFriendshipDataCode {
                throw FriendshipRepositoryError.invalidFriendshipData
            }
            throw error
        }
    }

    func respond(
        to friendshipID: String,
        by userID: String,
        with decision: FriendRequestDecision
    ) async throws {
        let friendshipReference = database
            .collection("friendships")
            .document(friendshipID)

        let firestore = self.database

        do {
            _ = try await database.runTransaction {
                transaction, errorPointer -> Any? in

                let snapshot: DocumentSnapshot

                do {
                    snapshot = try transaction.getDocument(friendshipReference)
                } catch let readError as NSError {
                    errorPointer?.pointee = readError
                    return nil
                }

                guard let data = snapshot.data() else {
                    errorPointer?.pointee = NSError(
                        domain: Self.transactionErrorDomain,
                        code: Self.friendshipNotFoundCode,
                        userInfo: nil
                    )
                    return nil
                }

                guard
                    let memberIDs = data["memberIDs"] as? [String],
                    let requesterID = data["requestedBy"] as? String,
                    let status = data["status"] as? String
                else {
                    errorPointer?.pointee = NSError(
                        domain: Self.transactionErrorDomain,
                        code: Self.invalidFriendshipDataCode,
                        userInfo: nil
                    )
                    return nil
                }

                guard
                    memberIDs.count == 2,
                    memberIDs.contains(userID),
                    memberIDs.contains(requesterID),
                    requesterID != userID,
                    status == FriendshipStatus.pending.rawValue
                else {
                    errorPointer?.pointee = NSError(
                        domain: Self.transactionErrorDomain,
                        code: Self.cannotRespondCode,
                        userInfo: nil
                    )
                    return nil
                }

                guard let otherUserID = memberIDs.first(where: { $0 != userID }) else {
                    errorPointer?.pointee = NSError(
                        domain: Self.transactionErrorDomain,
                        code: Self.invalidFriendshipDataCode,
                        userInfo: nil
                    )
                    return nil
                }
                do {
                    if try Self.relationshipIsBlocked(
                        between: userID, and: otherUserID,
                        in: firestore, transaction: transaction
                    ) {
                        errorPointer?.pointee = NSError(
                            domain: Self.transactionErrorDomain,
                            code: Self.userBlockedCode,
                            userInfo: nil
                        )
                        return nil
                    }
                } catch let readError as NSError {
                    errorPointer?.pointee = readError
                    return nil
                }

                transaction.updateData(
                    [
                        "status": decision.status.rawValue,
                        "updatedAt": FieldValue.serverTimestamp()
                    ],
                    forDocument: friendshipReference
                )

                return nil
            }
        } catch {
            let transactionError = error as NSError

            guard transactionError.domain == Self.transactionErrorDomain else {
                throw error
            }

            switch transactionError.code {
            case Self.friendshipNotFoundCode:
                throw FriendshipRepositoryError.friendshipNotFound
            case Self.invalidFriendshipDataCode:
                throw FriendshipRepositoryError.invalidFriendshipData
            case Self.cannotRespondCode:
                throw FriendshipRepositoryError.cannotRespondToFriendRequest
            case Self.userBlockedCode:
                throw FriendshipRepositoryError.userBlocked
            default:
                throw error
            }
        }
    }
}
