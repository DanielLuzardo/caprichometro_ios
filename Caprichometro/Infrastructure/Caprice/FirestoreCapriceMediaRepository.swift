import FirebaseFirestore
import Foundation

@MainActor
final class FirestoreCapriceMediaRepository: CapriceMediaRepository {
    private struct InFlightRequest {
        let id: UUID
        let task: Task<String?, Error>
    }

    private let database: Firestore
    private let cache = NSCache<NSString, NSString>()
    private var inFlightTasks: [String: InFlightRequest] = [:]
    private var cacheGeneration = 0

    private static let cacheByteLimit = 4 * 1024 * 1024

    init(database: Firestore) {
        self.database = database
        cache.totalCostLimit = Self.cacheByteLimit
    }

    func getCapriceImageURL(capriceID: String) async throws -> String? {
        try Task.checkCancellation()
        let requestGeneration = cacheGeneration

        let cacheKey = capriceID as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached as String
        }

        if let existingTask = inFlightTasks[capriceID] {
            let imageURL = try await existingTask.task.value
            try Task.checkCancellation()
            guard requestGeneration == cacheGeneration else {
                throw CancellationError()
            }
            return imageURL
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
        let requestID = UUID()
        inFlightTasks[capriceID] = InFlightRequest(id: requestID, task: task)

        do {
            let imageURL = try await task.value
            try Task.checkCancellation()
            guard requestGeneration == cacheGeneration else {
                throw CancellationError()
            }
            if inFlightTasks[capriceID]?.id == requestID {
                inFlightTasks.removeValue(forKey: capriceID)
            }
            if let imageURL {
                cache.setObject(
                    imageURL as NSString,
                    forKey: cacheKey,
                    cost: max(1, imageURL.utf8.count)
                )
            }
            return imageURL
        } catch {
            if inFlightTasks[capriceID]?.id == requestID {
                inFlightTasks.removeValue(forKey: capriceID)
            }
            throw error
        }
    }

    func clearCache() {
        cacheGeneration += 1
        inFlightTasks.values.forEach { $0.task.cancel() }
        inFlightTasks.removeAll()
        cache.removeAllObjects()
    }
}
