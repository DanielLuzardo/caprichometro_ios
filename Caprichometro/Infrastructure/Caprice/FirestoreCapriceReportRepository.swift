import FirebaseAuth
import FirebaseFirestore

@MainActor
final class FirestoreCapriceReportRepository: CapriceReportRepository {
    private static var memoryCache: [String: Set<String>] = [:]
    private static var reportedIDsLoadTasks: [String: Task<Set<String>, Error>] = [:]

    private let database: Firestore
    private let defaults: UserDefaults

    init(database: Firestore = .firestore(), defaults: UserDefaults = .standard) {
        self.database = database
        self.defaults = defaults
    }

    static func clearSessionCache() {
        reportedIDsLoadTasks.values.forEach { $0.cancel() }
        reportedIDsLoadTasks.removeAll()
        memoryCache.removeAll()
    }

    func reportCaprice(
        capriceID: String,
        capriceOwnerUserID: String,
        reporterUserID: String,
        reason: CapriceReportReason,
        details: String
    ) async throws {
        guard Auth.auth().currentUser?.uid == reporterUserID else {
            throw FirestoreCapriceReportRepositoryError.invalidSession
        }

        let reportReference = database.collection("caprices")
            .document(capriceID)
            .collection("reports")
            .document(reporterUserID)
        let userReportReference = database.collection("users")
            .document(reporterUserID)
            .collection("reportedCaprices")
            .document(capriceID)

        let batch = database.batch()
        batch.setData([
            "capriceId": capriceID,
            "reporterUserId": reporterUserID,
            "capriceOwnerUserId": capriceOwnerUserID,
            "reason": reason.rawValue,
            "details": details,
            "createdAt": FieldValue.serverTimestamp()
        ], forDocument: reportReference)
        batch.setData([
            "capriceId": capriceID,
            "capriceOwnerUserId": capriceOwnerUserID,
            "reason": reason.rawValue,
            "createdAt": FieldValue.serverTimestamp()
        ], forDocument: userReportReference)

        try await batch.commit()
        persist(cachedReportedCapriceIDs(for: reporterUserID).union([capriceID]), for: reporterUserID)
    }

    func getReportedCapriceIDs(for reporterUserID: String) async throws -> Set<String> {
        guard Auth.auth().currentUser?.uid == reporterUserID else {
            throw FirestoreCapriceReportRepositoryError.invalidSession
        }

        let loadTask: Task<Set<String>, Error>
        if let existingTask = Self.reportedIDsLoadTasks[reporterUserID] {
            loadTask = existingTask
        } else {
            loadTask = Task { @MainActor [weak self] in
                guard let self else {
                    throw FirestoreCapriceReportRepositoryError.invalidSession
                }
                let snapshot = try await self.database.collection("users")
                    .document(reporterUserID)
                    .collection("reportedCaprices")
                    .getDocuments(source: .server)
                guard Auth.auth().currentUser?.uid == reporterUserID else {
                    throw FirestoreCapriceReportRepositoryError.invalidSession
                }
                let remoteIDs = Set(snapshot.documents.map(\.documentID))
                let mergedIDs = self.cachedReportedCapriceIDs(for: reporterUserID).union(remoteIDs)
                self.persist(mergedIDs, for: reporterUserID)
                return mergedIDs
            }
            Self.reportedIDsLoadTasks[reporterUserID] = loadTask
        }
        return try await loadTask.value
    }

    func cachedReportedCapriceIDs(for reporterUserID: String) -> Set<String> {
        guard !reporterUserID.isEmpty else { return [] }
        if let cached = Self.memoryCache[reporterUserID] { return cached }
        let key = Self.cacheKey(for: reporterUserID)
        let cached = Set(defaults.stringArray(forKey: key) ?? [])
        Self.memoryCache[reporterUserID] = cached
        return cached
    }

    private func persist(_ capriceIDs: Set<String>, for reporterUserID: String) {
        Self.memoryCache[reporterUserID] = capriceIDs
        defaults.set(Array(capriceIDs), forKey: Self.cacheKey(for: reporterUserID))
    }

    private static func cacheKey(for reporterUserID: String) -> String {
        "caprichometro.reportedCaprices.\(reporterUserID)"
    }
}

enum FirestoreCapriceReportRepositoryError: Error {
    case invalidSession
}
