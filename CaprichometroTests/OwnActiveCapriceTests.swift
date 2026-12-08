import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class OwnActiveCapriceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000)

    func testSelectsMostRecentActiveCapriceOwnedBySession() {
        let caprices = [
            caprice("older", timestamp: 800_000),
            caprice("newest", timestamp: 950_000),
            caprice("foreign", owner: "someone-else", timestamp: 990_000)
        ]
        XCTAssertEqual(
            ObserveOwnActiveCapriceUseCase.latestActive(in: caprices, for: "viewer", at: now)?.id,
            "newest"
        )
    }

    func testRejectsClosedFutureAndInvalidCaprices() {
        let caprices = [
            caprice("closed", timestamp: 700_000),
            caprice("future", timestamp: 1_000_001),
            caprice("", timestamp: 950_000),
            caprice("zero-date", timestamp: 0),
            caprice("overflow", timestamp: Int64.max)
        ]
        XCTAssertNil(ObserveOwnActiveCapriceUseCase.latestActive(
            in: caprices, for: "viewer", at: now
        ))
    }

    func testBreaksPublicationDateTiesByID() {
        let caprices = [caprice("b"), caprice("a")]
        XCTAssertEqual(
            ObserveOwnActiveCapriceUseCase.latestActive(in: caprices, for: "viewer", at: now)?.id,
            "a"
        )
    }

    func testEmptySessionDoesNotSubscribe() async throws {
        let repository = OwnCapriceTestRepository()
        let useCase = ObserveOwnActiveCapriceUseCase(repository: repository)
        var iterator = useCase.execute(userID: "").makeAsyncIterator()
        let value = try await iterator.next()
        XCTAssertNotNil(value as Any?)
        XCTAssertNil(value!)
        XCTAssertTrue(repository.requestedIDs.isEmpty)
    }

    func testEmptySnapshotClearsPreviouslyActiveCaprice() async throws {
        let repository = OwnCapriceTestRepository()
        let expected = caprice("own")
        repository.snapshots = [[expected], []]
        let useCase = ObserveOwnActiveCapriceUseCase(
            repository: repository, nowProvider: { self.now }
        )
        // Wait for each snapshot before releasing the next to avoid testing buffering order.
        var iterator = useCase.execute(userID: "viewer").makeAsyncIterator()
        let first = try await iterator.next()
        XCTAssertEqual(first??.id, "own")
        repository.sendNextSnapshot()
        let empty = try await iterator.next()
        XCTAssertNotNil(empty as Any?)
        XCTAssertNil(empty!)
        repository.finish()
    }

    func testObservationFailureIsPropagated() async {
        let repository = OwnCapriceTestRepository()
        repository.failure = OwnCapriceTestError.expected
        let useCase = ObserveOwnActiveCapriceUseCase(repository: repository)
        do {
            for try await _ in useCase.execute(userID: "viewer") {}
            XCTFail("Expected observation failure")
        } catch {
            XCTAssertTrue(error is OwnCapriceTestError)
        }
    }

    func testViewModelRestoresActiveCapriceAndProfile() async {
        let repository = OwnCapriceTestRepository()
        repository.snapshots = [[caprice("restored")]]
        repository.finishesAfterFirst = true
        let viewModel = makeViewModel(repository: repository)
        await viewModel.observe()
        XCTAssertEqual(viewModel.activeCaprice?.id, "restored")
        XCTAssertEqual(viewModel.profile?.username, "dani")
        XCTAssertEqual(repository.requestedIDs, ["viewer"])
    }

    func testFreshlyCreatedCapriceIsShownImmediatelyAndCannotBeReplacedByOlderOne() {
        let viewModel = makeViewModel(repository: OwnCapriceTestRepository())
        viewModel.recordCreatedCaprice(caprice("newest", timestamp: 990_000))
        viewModel.recordCreatedCaprice(caprice("older", timestamp: 950_000))
        viewModel.recordCreatedCaprice(caprice("foreign", owner: "other", timestamp: 999_000))
        XCTAssertEqual(viewModel.currentActiveCaprice()?.id, "newest")
    }

    func testRingExpiresAtExactDeadlineWithoutAnotherSnapshot() {
        let clock = OwnCapriceTestClock(date: now)
        let viewModel = makeViewModel(repository: OwnCapriceTestRepository(), clock: clock)
        viewModel.recordCreatedCaprice(caprice("own", timestamp: 900_000))
        clock.date = Date(timeIntervalSince1970: 1_199.999)
        XCTAssertNotNil(viewModel.currentActiveCaprice())
        clock.date = Date(timeIntervalSince1970: 1_200)
        viewModel.expireIfNeeded()
        XCTAssertNil(viewModel.activeCaprice)
    }

    func testViewModelClearsPreviousAccountWhenSessionChanges() async {
        let repository = OwnCapriceTestRepository()
        repository.finishesAfterFirst = true
        repository.snapshots = [[caprice("old-account")]]
        let session = OwnCapriceTestSession()
        let viewModel = makeViewModel(repository: repository, session: session)
        await viewModel.observe()
        session.userID = nil
        await viewModel.observe()
        XCTAssertNil(viewModel.activeCaprice)
        XCTAssertNil(viewModel.profile)
    }

    private func caprice(
        _ id: String, owner: String = "viewer", timestamp: Int64 = 950_000
    ) -> Caprice {
        Caprice(
            id: id, userID: owner, type: "Compra", question: "¿Me lo compro?",
            answer1: "Sí", answer2: "No", timestamp: timestamp
        )
    }

    private func makeViewModel(
        repository: OwnCapriceTestRepository,
        clock: OwnCapriceTestClock? = nil,
        session: OwnCapriceTestSession? = nil
    ) -> OwnActiveCapriceViewModel {
        let clock = clock ?? OwnCapriceTestClock(date: now)
        let session = session ?? OwnCapriceTestSession()
        return OwnActiveCapriceViewModel(
            observeUseCase: ObserveOwnActiveCapriceUseCase(
                repository: repository, nowProvider: { clock.date }
            ),
            getProfileUseCase: GetUserProfileUseCase(repository: OwnCapriceTestProfileRepository()),
            currentUserIDProvider: { session.userID },
            nowProvider: { clock.date }
        )
    }
}

private enum OwnCapriceTestError: Error { case expected }

@MainActor
private final class OwnCapriceTestClock {
    var date: Date
    init(date: Date) { self.date = date }
}

@MainActor
private final class OwnCapriceTestSession {
    var userID: String? = "viewer"
}

@MainActor
private final class OwnCapriceTestRepository: OwnCapriceObservationRepository {
    var snapshots: [[Caprice]] = []
    var failure: Error?
    var finishesAfterFirst = false
    private(set) var requestedIDs: [String] = []
    private var continuation: AsyncThrowingStream<[Caprice], Error>.Continuation?

    func observeCaprices(userID: String) -> AsyncThrowingStream<[Caprice], Error> {
        requestedIDs.append(userID)
        return AsyncThrowingStream { continuation in
            self.continuation = continuation
            if let failure {
                continuation.finish(throwing: failure)
            } else {
                sendNextSnapshot()
                if finishesAfterFirst { continuation.finish() }
            }
        }
    }

    func sendNextSnapshot() {
        guard !snapshots.isEmpty else { return }
        continuation?.yield(snapshots.removeFirst())
    }

    func finish() { continuation?.finish() }
}

@MainActor
private final class OwnCapriceTestProfileRepository: UserProfileRepository {
    func findByID(_ userID: String) async throws -> UserProfile? {
        UserProfile(id: userID, username: "dani", createdAt: Date(timeIntervalSince1970: 1))
    }
    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] { [] }
    func findByUsername(_ username: String) async throws -> UserProfile? { nil }
    func save(_ profile: UserProfile) async throws {}
    func deleteProfile(for userID: String) async throws {}
    func updateBiography(_ biography: String, for userID: String) async throws {}
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {}
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {}
}
