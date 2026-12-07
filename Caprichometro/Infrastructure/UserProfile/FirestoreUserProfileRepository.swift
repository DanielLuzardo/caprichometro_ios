import Foundation
import FirebaseFirestore
import FirebaseAuth

@MainActor
final class FirestoreUserProfileRepository: UserProfileRepository {
    private let database: Firestore

    init(database: Firestore? = nil) {
        self.database = database ?? Firestore.firestore()
    }

    private static let transactionErrorDomain =
        "Caprichometro.UserProfileRepository"

    private static let usernameTakenCode = 1

    func isUsernameAvailable(_ username: String) async throws -> Bool {
        let snapshot = try await database
            .collection("usernames")
            .document(username)
            .getDocument()

        return !snapshot.exists
    }

    func save(_ profile: UserProfile) async throws {
        let profileReference = database
            .collection("users")
            .document(profile.id)

        let usernameReference = database
            .collection("usernames")
            .document(profile.username)

        var newProfileData: [String: Any] = [
            "username": profile.username,
            "createdAt": profile.createdAt
        ]
        if !profile.bio.isEmpty { newProfileData["bio"] = profile.bio }
        if !profile.photoURL.isEmpty { newProfileData["photoUrl"] = profile.photoURL }
        if let locationCell = profile.locationCell {
            newProfileData["locationCell"] = locationCell
        }
        let profileData = newProfileData

        do {
            _ = try await database.runTransaction {
                transaction, errorPointer -> Any? in

                let usernameSnapshot: DocumentSnapshot

                do {
                    usernameSnapshot = try transaction.getDocument(
                        usernameReference
                    )
                } catch let readError as NSError {
                    errorPointer?.pointee = readError
                    return nil
                }

                if usernameSnapshot.exists {
                    let existingUserID =
                        usernameSnapshot.data()?["uid"] as? String

                    guard existingUserID == profile.id else {
                        errorPointer?.pointee = NSError(
                            domain: Self.transactionErrorDomain,
                            code: Self.usernameTakenCode,
                            userInfo: [
                                NSLocalizedDescriptionKey:
                                    "Ese nombre de usuario ya está ocupado."
                            ]
                        )
                        return nil
                    }
                }

                transaction.setData(
                    profileData,
                    forDocument: profileReference,
                    merge: true
                )

                transaction.setData(
                    ["uid": profile.id],
                    forDocument: usernameReference
                )

                return nil
            }
        } catch {
            let transactionError = error as NSError

            if transactionError.domain == Self.transactionErrorDomain,
               transactionError.code == Self.usernameTakenCode {
                throw UserProfileRepositoryError.usernameAlreadyTaken
            }

            throw error
        }
    }
    func findByUsername(_ username: String) async throws -> UserProfile? {
        let normalizedUsername = UsernameRules.normalize(username)

        guard UsernameRules.isValid(normalizedUsername) else {
            return nil
        }

        let usernameSnapshot = try await database
            .collection("usernames")
            .document(normalizedUsername)
            .getDocument()

        guard usernameSnapshot.exists else {
            return nil
        }

        guard let userID = usernameSnapshot.data()?["uid"] as? String else {
            throw UserProfileRepositoryError.invalidUserProfileData
        }

        let profileSnapshot = try await database
            .collection("users")
            .document(userID)
            .getDocument()

        guard
            let profileData = profileSnapshot.data(),
            let storedUsername = profileData["username"] as? String,
            let createdAt = profileData["createdAt"] as? Timestamp
        else {
            throw UserProfileRepositoryError.invalidUserProfileData
        }

        return UserProfile(
            id: userID,
            username: storedUsername,
            createdAt: createdAt.dateValue(),
            bio: profileData["bio"] as? String ?? "",
            photoURL: profileData["photoUrl"] as? String ?? "",
            locationCell: profileData["locationCell"] as? String
        )
    }

    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] {
        let normalizedPrefix = UsernameRules.normalize(prefix)
        guard UsernameRules.isValid(normalizedPrefix), limit > 0 else { return [] }

        let snapshot = try await database
            .collection("usernames")
            .order(by: FieldPath.documentID())
            .start(at: [normalizedPrefix])
            .end(at: [normalizedPrefix + "\u{f8ff}"])
            .limit(to: limit)
            .getDocuments()

        return snapshot.documents.compactMap { document in
            guard let userID = document.data()["uid"] as? String,
                  !userID.isEmpty else {
                return nil
            }

            return document.documentID
        }
    }

    func updateBiography(_ biography: String, for userID: String) async throws {
        guard Auth.auth().currentUser?.uid == userID else {
            throw AuthenticationError.invalidCredentials
        }
        // updateData no recrea un perfil eliminado ni modifica username/createdAt.
        try await database.collection("users").document(userID)
            .updateData(["bio": biography])
    }

    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {
        guard Auth.auth().currentUser?.uid == userID else {
            throw AuthenticationError.invalidCredentials
        }
        try await database.collection("users").document(userID)
            .updateData(["photoUrl": photoURL])
    }

    func updateLocationCell(_ locationCell: String, for userID: String) async throws {
        guard Auth.auth().currentUser?.uid == userID else {
            throw AuthenticationError.invalidCredentials
        }
        let normalizedCell = locationCell.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedCell.isEmpty else { return }
        try await database.collection("users").document(userID)
            .updateData(["locationCell": normalizedCell])
    }

    func deleteProfile(for userID: String) async throws {
        guard Auth.auth().currentUser?.uid == userID else {
            throw AuthenticationError.invalidCredentials
        }
        let usernames = try await database.collection("usernames")
            .whereField("uid", isEqualTo: userID).getDocuments(source: .server)
        guard Auth.auth().currentUser?.uid == userID else {
            throw AuthenticationError.invalidCredentials
        }
        let profileReference = database.collection("users").document(userID)
        let usernameReferences = usernames.documents.map(\.reference)
        _ = try await database.runTransaction { transaction, errorPointer -> Any? in
            do {
                // Leer antes de escribir y comprobar el propietario de cada reserva.
                let snapshots = try usernameReferences.map { try transaction.getDocument($0) }
                for snapshot in snapshots where snapshot.data()?["uid"] as? String == userID {
                    transaction.deleteDocument(snapshot.reference)
                }
                transaction.deleteDocument(profileReference)
                return nil
            } catch let error as NSError {
                errorPointer?.pointee = error
                return nil
            }
        }
    }

    func findByID(_ userID: String) async throws -> UserProfile? {
        let snapshot = try await database
            .collection("users")
            .document(userID)
            .getDocument()

        guard let data = snapshot.data() else {
            return nil
        }

        guard
            let username = data["username"] as? String,
            let createdAt = data["createdAt"] as? Timestamp
        else {
            throw UserProfileRepositoryError.invalidUserProfileData
        }

        return UserProfile(
            id: snapshot.documentID,
            username: username,
            createdAt: createdAt.dateValue(),
            bio: data["bio"] as? String ?? "",
            photoURL: data["photoUrl"] as? String ?? "",
            locationCell: data["locationCell"] as? String
        )
    }
}


