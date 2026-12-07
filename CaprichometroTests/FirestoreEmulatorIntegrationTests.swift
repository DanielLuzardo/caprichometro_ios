import FirebaseCore
import FirebaseFirestore
import Foundation
import XCTest
@testable import Caprichometro

final class FirestoreEmulatorIntegrationTests: XCTestCase {
    @MainActor
    func testProfileReservesUsernameAndCanBeReadBack() async throws {
        let database = try emulatorDatabase()
        let repository = FirestoreUserProfileRepository(database: database)
        let suffix = UUID().uuidString.prefix(8).lowercased()
        let userID = "user_\(suffix)"
        let username = "nightly\(suffix)"

        try await repository.save(UserProfile(
            id: userID,
            username: username,
            createdAt: Date(),
            bio: "Perfil de prueba"
        ))

        let loaded = try await repository.findByID(userID)
        XCTAssertEqual(loaded?.username, username)
        XCTAssertEqual(loaded?.bio, "Perfil de prueba")
        let available = try await repository.isUsernameAvailable(username)
        XCTAssertFalse(available)
    }

    @MainActor
    func testFriendshipRequestAcceptanceAndBlock() async throws {
        let database = try emulatorDatabase()
        let repository = FirestoreFriendshipRepository(database: database)
        let suffix = UUID().uuidString
        let requesterID = "requester_\(suffix)"
        let recipientID = "recipient_\(suffix)"
        let friendshipID = [requesterID, recipientID].sorted().joined(separator: "_")

        try await repository.sendRequest(from: requesterID, to: recipientID)
        let incoming = try await repository.incomingRequests(for: recipientID)
        XCTAssertEqual(incoming.map(\.id), [friendshipID])

        try await repository.respond(to: friendshipID, by: recipientID, with: .accept)
        let accepted = try await repository.acceptedFriendships(for: requesterID)
        XCTAssertEqual(accepted.map(\.id), [friendshipID])

        try await repository.blockUser(recipientID, by: requesterID)
        let blocked = try await repository.isBlocked(between: recipientID, and: requesterID)
        XCTAssertTrue(blocked)
        let deletedFriendship = try await database.collection("friendships")
            .document(friendshipID).getDocument(source: .server)
        XCTAssertFalse(deletedFriendship.exists)
    }

    @MainActor
    func testCapriceAndVoteRoundTrip() async throws {
        let database = try emulatorDatabase()
        let authorID = "author_\(UUID().uuidString)"
        let voterID = "voter_\(UUID().uuidString)"
        let caprice = Caprice(
            id: "",
            userID: authorID,
            type: "Compra",
            question: "¿Me compro esto?",
            answer1: "Sí",
            answer2: "No",
            price: 24.50,
            timestamp: Int64(Date().timeIntervalSince1970 * 1_000),
            visibleToUserIDs: [authorID, voterID]
        )

        let id = try await FirestoreCapriceRepository(database: database).save(caprice)
        let fetched = try await FirestoreCapriceDetailsRepository(database: database)
            .getCaprice(id: id)
        let loaded = try XCTUnwrap(fetched)
        XCTAssertEqual(loaded.id, id)
        XCTAssertEqual(loaded.question, caprice.question)
        XCTAssertEqual(loaded.price, 24.50)
        XCTAssertEqual(loaded.visibleToUserIDs, [authorID, voterID])

        let vote = database.collection("caprices").document(id)
            .collection("votes").document(voterID)
        try await vote.setData([
            "voterId": voterID,
            "option": 2,
            "timestamp": Int64(Date().timeIntervalSince1970 * 1_000)
        ])
        let storedVote = try await vote.getDocument(source: .server)
        XCTAssertEqual(storedVote.data()?["voterId"] as? String, voterID)
        XCTAssertEqual(storedVote.data()?["option"] as? Int, 2)
    }

    @MainActor
    func testImageIsSavedWithCapriceInTheSameBatch() async throws {
        let database = try emulatorDatabase()
        let authorID = "author_\(UUID().uuidString)"
        let imageURL = "https://example.test/nightly-image.webp"
        let caprice = Caprice(
            id: "",
            userID: authorID,
            type: "Compra",
            question: "¿Me compro esta foto?",
            answer1: "Sí",
            answer2: "No",
            timestamp: Int64(Date().timeIntervalSince1970 * 1_000),
            imageURL: imageURL,
            visibleToUserIDs: [authorID]
        )

        let id = try await FirestoreCapriceRepository(database: database).save(caprice)
        let document = try await database.collection("caprices")
            .document(id).getDocument(source: .server)
        let media = try await database.collection("caprices")
            .document(id).collection("media").document("image")
            .getDocument(source: .server)
        XCTAssertEqual(document.data()?["hasImage"] as? Bool, true)
        XCTAssertEqual(media.data()?["imageUrl"] as? String, imageURL)
        XCTAssertEqual(media.data()?["userId"] as? String, authorID)
    }

    @MainActor
    private func emulatorDatabase() throws -> Firestore {
        guard ProcessInfo.processInfo.environment["FIRESTORE_EMULATOR_HOST"] == "127.0.0.1:8080" else {
            throw XCTSkip("Inicia Firestore Emulator y define FIRESTORE_EMULATOR_HOST=127.0.0.1:8080.")
        }

        let options = FirebaseOptions(
            googleAppID: "1:000000000000:ios:0000000000000000",
            gcmSenderID: "000000000000"
        )
        options.projectID = "caprichometro-ci"
        options.apiKey = "AIzaSy000000000000000000000000000000000"
        let appName = "nightly-\(UUID().uuidString)"
        FirebaseApp.configure(name: appName, options: options)
        let app = try XCTUnwrap(FirebaseApp.app(name: appName))
        let database = Firestore.firestore(app: app)
        database.useEmulator(withHost: "127.0.0.1", port: 8080)
        let settings = database.settings
        settings.isSSLEnabled = false
        database.settings = settings
        return database
    }
}
