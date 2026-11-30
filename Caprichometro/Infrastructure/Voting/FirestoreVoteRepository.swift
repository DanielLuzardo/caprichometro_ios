import FirebaseAuth
import FirebaseFirestore

@MainActor
final class FirestoreVoteRepository: VoteRepository {
    private lazy var database = Firestore.firestore()
    private nonisolated static let transactionErrorDomain = "Caprichometro.VoteRepository"

    func castVote(_ vote: Vote) async throws -> Vote {
        try await writeVote(vote, allowChange: false)
    }

    func updateVote(_ vote: Vote) async throws -> Vote {
        try await writeVote(vote, allowChange: true)
    }

    private func writeVote(_ vote: Vote, allowChange: Bool) async throws -> Vote {
        try ensureSession(vote.voterID)
        try Task.checkCancellation()
        guard !vote.capriceID.isEmpty else { throw CastVoteError.invalidCaprice }
        guard vote.option == 1 || vote.option == 2 else { throw CastVoteError.invalidOption }
        let database = self.database
        let capriceReference = database.collection("caprices").document(vote.capriceID)
        let voteReference = capriceReference.collection("votes").document(vote.voterID)

        do {
            let result = try await database.runTransaction { transaction, errorPointer -> Any? in
                do {
                    guard Auth.auth().currentUser?.uid == vote.voterID else { throw CastVoteError.missingUserID }
                    let caprice = try transaction.getDocument(capriceReference)
                    guard let data = caprice.data(),
                          let authorID = data["userId"] as? String, !authorID.isEmpty,
                          let timestamp = data["timestamp"] as? Int64 else { throw CastVoteError.invalidCaprice }
                    guard authorID != vote.voterID else { throw CastVoteError.ownCaprice }
                    let rawVisibleToUserIDs = data["visibleToUserIds"]
                    let visibleToUserIDs = rawVisibleToUserIDs == nil
                        ? []
                        : (rawVisibleToUserIDs as? [String] ?? [authorID])
                    let isNearbyDiscoverable = (data["nearbyCell"] as? String)?.isEmpty == false
                    guard isNearbyDiscoverable
                            || visibleToUserIDs.isEmpty
                            || visibleToUserIDs.contains(vote.voterID) else {
                        throw CastVoteError.capriceNotVisible
                    }

                    let previousVote = try transaction.getDocument(voteReference)
                    if previousVote.exists {
                        let previousData = previousVote.data() ?? [:]
                        let existingVote = try Self.decodeVote(previousData, capriceID: vote.capriceID, voterID: vote.voterID)
                        if !allowChange || existingVote.option == vote.option {
                            return previousData // El reintento inicial conserva su voto; rectificar la misma opción no escribe.
                        }
                    } else if allowChange {
                        throw CastVoteError.voteNotFound
                    }

                    let now = Int64(Date().timeIntervalSince1970 * 1_000)
                    guard timestamp <= Int64.max - 300_000, now < timestamp + 300_000 else { throw CastVoteError.pollClosed }
                    if !isNearbyDiscoverable {
                        let members = [authorID, vote.voterID].sorted()
                        let friendship = try transaction.getDocument(
                            database.collection("friendships").document(members.joined(separator: "_"))
                        )
                        let relationship = friendship.data() ?? [:]
                        guard relationship["status"] as? String == "accepted",
                              let memberIDs = relationship["memberIDs"] as? [String],
                              memberIDs.sorted() == members else { throw CastVoteError.notFriends }
                    }
                    for (blockerID, blockedID) in [(authorID, vote.voterID), (vote.voterID, authorID)] {
                        let block = try transaction.getDocument(
                            database.collection("userBlocks").document(blockerID)
                                .collection("blockedUsers").document(blockedID)
                        )
                        guard !block.exists else { throw CastVoteError.userBlocked }
                    }
                    guard Auth.auth().currentUser?.uid == vote.voterID else { throw CastVoteError.missingUserID }
                    let submittedAt = Int64(Date().timeIntervalSince1970 * 1_000)
                    guard submittedAt < timestamp + 300_000 else { throw CastVoteError.pollClosed }
                    let voteData: [String: Any] = ["option": vote.option, "voterId": vote.voterID, "timestamp": submittedAt]
                    transaction.setData(voteData, forDocument: voteReference)
                    return voteData
                } catch {
                    if let voteError = error as? CastVoteError {
                        errorPointer?.pointee = NSError(domain: Self.transactionErrorDomain, code: voteError.rawValue)
                    } else {
                        errorPointer?.pointee = error as NSError
                    }
                    return nil
                }
            }
            try ensureSession(vote.voterID)
            guard let data = result as? [String: Any] else { throw CastVoteError.invalidVoteData }
            return try Self.decodeVote(data, capriceID: vote.capriceID, voterID: vote.voterID)
        } catch let error as NSError {
            if error.domain == Self.transactionErrorDomain, let voteError = CastVoteError(rawValue: error.code) {
                throw voteError
            }
            throw error
        }
    }

    func getUserVote(capriceID: String, voterID: String) async throws -> Vote? {
        try ensureSession(voterID)
        guard !capriceID.isEmpty else { throw CastVoteError.invalidCaprice }
        try Task.checkCancellation()
        let snapshot = try await database.collection("caprices").document(capriceID)
            .collection("votes").document(voterID).getDocument(source: .server)
        try Task.checkCancellation()
        try ensureSession(voterID)
        guard snapshot.exists else { return nil }
        return try Self.decodeVote(snapshot.data() ?? [:], capriceID: capriceID, voterID: voterID)
    }

    private func ensureSession(_ voterID: String) throws {
        guard !voterID.isEmpty, Auth.auth().currentUser?.uid == voterID else { throw CastVoteError.missingUserID }
    }

    private nonisolated static func decodeVote(_ data: [String: Any], capriceID: String, voterID: String) throws -> Vote {
        guard let option = data["option"] as? Int, option == 1 || option == 2,
              (data["voterId"] as? String ?? voterID) == voterID else { throw CastVoteError.invalidVoteData }
        return Vote(capriceID: capriceID, voterID: voterID, option: option, timestamp: data["timestamp"] as? Int64 ?? 0)
    }

    func observeVotes(capriceID: String) -> AsyncThrowingStream<[Vote], Error> {
        let query = database.collection("caprices").document(capriceID).collection("votes")
        return AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let observationTask = Task { @MainActor in
                do {
                    for try await snapshot in query.snapshots(includeMetadataChanges: true) {
                        try Task.checkCancellation()
                        // Esperar datos confirmados: una caché vacía no es prueba de cero votos.
                        guard !snapshot.metadata.isFromCache, !snapshot.metadata.hasPendingWrites else { continue }
                        continuation.yield(Self.decodeVotes(snapshot, capriceID: capriceID))
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in observationTask.cancel() }
        }
    }

    func getVotes(capriceID: String) async throws -> [Vote] {
        try Task.checkCancellation()
        let snapshot = try await database.collection("caprices").document(capriceID)
            .collection("votes").getDocuments(source: .server)
        try Task.checkCancellation()
        return Self.decodeVotes(snapshot, capriceID: capriceID)
    }

    private nonisolated static func decodeVotes(_ snapshot: QuerySnapshot, capriceID: String) -> [Vote] {
        snapshot.documents.compactMap { document in
            let data = document.data()
            guard let option = data["option"] as? Int, option == 1 || option == 2 else { return nil }
            return Vote(
                capriceID: capriceID,
                voterID: data["voterId"] as? String ?? document.documentID,
                option: option,
                timestamp: data["timestamp"] as? Int64 ?? 0
            )
        }
    }
}
