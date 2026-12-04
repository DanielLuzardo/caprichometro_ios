import Foundation

// Adaptador de lectura para el feed. El repositorio Firestore sigue siendo la fuente real.
@MainActor
final class CachedUserProfileRepository: UserProfileRepository {
    private struct Entry {
        let profile: UserProfile
        let storedAt: Date
    }

    private let repository: any UserProfileRepository
    private let currentUserIDProvider: @MainActor () -> String?
    private let currentDate: @MainActor () -> Date
    private var sessionUserID: String?
    private var entries: [String: Entry] = [:]
    private var revision = 0

    init(
        repository: any UserProfileRepository,
        currentUserIDProvider: @escaping @MainActor () -> String?,
        currentDate: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.repository = repository
        self.currentUserIDProvider = currentUserIDProvider
        self.currentDate = currentDate
    }

    func clearCache() {
        entries.removeAll()
        revision += 1
    }

    func findByID(_ userID: String) async throws -> UserProfile? {
        try Task.checkCancellation()
        synchronizeSession()
        let session = sessionUserID
        if let entry = entries[userID] {
            let age = currentDate().timeIntervalSince(entry.storedAt)
            if age >= 0 && age < 60 { return entry.profile }
            entries[userID] = nil
        }
        let version = revision
        let profile = try await repository.findByID(userID)
        try Task.checkCancellation()
        guard currentUserIDProvider() == session else { throw CancellationError() }
        if version == revision, let profile { store(profile) }
        return profile
    }

    func findByUsername(_ username: String) async throws -> UserProfile? {
        // La búsqueda explícita conserva su lectura actual.
        try await repository.findByUsername(username)
    }

    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] {
        try await repository.findUsernames(matchingPrefix: prefix, limit: limit)
    }

    func isUsernameAvailable(_ username: String) async throws -> Bool {
        try await repository.isUsernameAvailable(username)
    }

    func save(_ profile: UserProfile) async throws {
        synchronizeSession()
        invalidate(profile.id)
        let session = sessionUserID
        let version = revision
        try await repository.save(profile)
        if currentUserIDProvider() == session, revision == version {
            invalidate(profile.id)
            store(profile)
        }
    }

    func updateBiography(_ biography: String, for userID: String) async throws {
        synchronizeSession()
        let cached = entries[userID]?.profile
        invalidate(userID)
        let session = sessionUserID
        let version = revision
        try await repository.updateBiography(biography, for: userID)
        if currentUserIDProvider() == session, revision == version {
            invalidate(userID)
            if let cached {
                store(UserProfile(
                    id: cached.id,
                    username: cached.username,
                    createdAt: cached.createdAt,
                    bio: biography,
                    photoURL: cached.photoURL,
                    locationCell: cached.locationCell
                ))
            }
        }
    }

    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {
        synchronizeSession()
        let cached = entries[userID]?.profile
        invalidate(userID)
        let session = sessionUserID
        let version = revision
        try await repository.updatePhotoURL(photoURL, for: userID)
        guard currentUserIDProvider() == session, revision == version else { return }
        if let cached {
            store(UserProfile(
                id: cached.id,
                username: cached.username,
                createdAt: cached.createdAt,
                bio: cached.bio,
                photoURL: photoURL,
                locationCell: cached.locationCell
            ))
        }
    }

    func updateLocationCell(_ locationCell: String, for userID: String) async throws {
        let normalizedCell = locationCell.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedCell.isEmpty else { return }
        synchronizeSession()
        let cached = entries[userID]?.profile
        if cached?.locationCell == normalizedCell { return }
        invalidate(userID)
        let session = sessionUserID
        let version = revision
        try await repository.updateLocationCell(normalizedCell, for: userID)
        guard currentUserIDProvider() == session, revision == version else { return }
        if let cached {
            store(UserProfile(
                id: cached.id,
                username: cached.username,
                createdAt: cached.createdAt,
                bio: cached.bio,
                photoURL: cached.photoURL,
                locationCell: normalizedCell
            ))
        }
    }

    func deleteProfile(for userID: String) async throws {
        synchronizeSession()
        invalidate(userID)
        try await repository.deleteProfile(for: userID)
        invalidate(userID)
    }

    private func synchronizeSession() {
        let currentUserID = currentUserIDProvider()
        guard sessionUserID != currentUserID else { return }
        sessionUserID = currentUserID
        entries = [:]
        revision += 1
    }

    private func invalidate(_ userID: String) {
        entries[userID] = nil
        revision += 1
    }

    private func store(_ profile: UserProfile) {
        entries[profile.id] = Entry(profile: profile, storedAt: currentDate())
    }
}
