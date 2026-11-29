import FirebaseFirestore
import Foundation

@MainActor
final class FirestoreCapriceMediaRepository: CapriceMediaRepository {
    private let database: Firestore
    private let cache = NSCache<NSString, NSString>()
    private var inFlightTasks: [String: Task<String?, Error>] = [:]

    private static let cacheByteLimit = 4 * 1024 * 1024

    init(database: Firestore) {
        self.database = database
        cache.totalCostLimit = Self.cacheByteLimit
    }

    func getCapriceImageURL(capriceID: String) async throws -> String? {
        try Task.checkCancellation()

        let cacheKey = capriceID as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached as String
        }

        if let existingTask = inFlightTasks[capriceID] {
            return try await existingTask.value
        }

        let documentReference = database
            .collection("caprices")
            .document(capriceID)
            .collection("media")
            .document("image")

        let task = Task<String?, Error> { @MainActor in
            let snapshot = try await documentReference.getDocument()
            try Task.checkCancellation()
            guard snapshot.exists,
                  let imageURL = snapshot.data()?["imageUrl"] as? String,
                  !imageURL.isEmpty else {
                return nil
            }
            return imageURL
        }
        inFlightTasks[capriceID] = task

        do {
            let imageURL = try await task.value
            inFlightTasks.removeValue(forKey: capriceID)
            if let imageURL {
                cache.setObject(
                    imageURL as NSString,
                    forKey: cacheKey,
                    cost: max(1, imageURL.utf8.count)
                )
            }
            return imageURL
        } catch {
            inFlightTasks.removeValue(forKey: capriceID)
            throw error
        }
    }

    func clearCache() {
        inFlightTasks.values.forEach { $0.cancel() }
        inFlightTasks.removeAll()
        cache.removeAllObjects()
    }
}
