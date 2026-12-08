import Foundation
import FirebaseFirestore
import Observation

@MainActor
@Observable
final class UserAvatarStore {
    private(set) var photoURLs: [String: String] = [:]
    private let isEnabled: Bool

    @ObservationIgnored
    private var listeners: [String: ListenerRegistration] = [:]

    @ObservationIgnored
    private var continuations: [
        String: [UUID: AsyncStream<Void>.Continuation]
    ] = [:]

    @ObservationIgnored
    private lazy var database = Firestore.firestore()

    init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    func photoURL(for userID: String) -> String? {
        photoURLs[userID]
    }

    func clearSession() {
        listeners.values.forEach { $0.remove() }
        listeners.removeAll()

        let activeContinuations = continuations.values.flatMap { $0.values }
        continuations.removeAll()
        photoURLs.removeAll()
        activeContinuations.forEach { $0.finish() }
    }

    func updates(for userID: String) -> AsyncStream<Void> {
        guard isEnabled else {
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            continuation.finish()
            return stream
        }

        let (stream, continuation) = AsyncStream<Void>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        let subscriptionID = UUID()
        continuations[userID, default: [:]][subscriptionID] = continuation

        continuation.onTermination = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.removeSubscriber(userID: userID, id: subscriptionID)
            }
        }

        startListening(for: userID)
        return stream
    }

    private func startListening(for userID: String) {
        guard listeners[userID] == nil else { return }

        listeners[userID] = database
            .collection("users")
            .document(userID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard error == nil, let snapshot else { return }
                let photoURL = snapshot.data()?["photoUrl"] as? String ?? ""

                Task { @MainActor [weak self] in
                    self?.receive(photoURL, for: userID)
                }
            }
    }

    private func receive(_ photoURL: String, for userID: String) {
        guard continuations[userID] != nil,
              photoURLs[userID] != photoURL else {
            return
        }

        photoURLs[userID] = photoURL
        continuations[userID]?.values.forEach { $0.yield(()) }
    }

    private func removeSubscriber(userID: String, id: UUID) {
        guard var userContinuations = continuations[userID] else { return }
        userContinuations.removeValue(forKey: id)

        if userContinuations.isEmpty {
            continuations.removeValue(forKey: userID)
            listeners.removeValue(forKey: userID)?.remove()
            photoURLs.removeValue(forKey: userID)
        } else {
            continuations[userID] = userContinuations
        }
    }
}
