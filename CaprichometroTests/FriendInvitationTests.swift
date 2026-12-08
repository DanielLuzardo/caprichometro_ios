import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class FriendInvitationTests: XCTestCase {
    func testSharedLinkContainsNormalizedUsernameAndNoToken() throws {
        let url = try FriendInvitationLink.shareURL(username: " @Alice ")
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, FriendInvitationLink.webHost)
        XCTAssertEqual(url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")),
                       "Caprichometro-Android/invite")
        XCTAssertEqual(url.absoluteString,
                       "https://adrianrobaina102.github.io/Caprichometro-Android/invite/?u=alice")
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                       [URLQueryItem(name: "u", value: "alice")])
        XCTAssertNil(url.fragment)
        XCTAssertEqual(FriendInvitationLink.username(from: url), "alice")
    }

    func testUsernameLinksAcceptNativeAndBothPlatformsWebFormats() throws {
        for text in [
            "caprichometro://invite/alice",
            "caprichometro://invite/alice?username=alice&user=alice&u=alice",
            "caprichometro://invite?u=alice",
            "caprichometro://invite?user=alice",
            "caprichometro://invite?username=%40Alice",
            "https://\(FriendInvitationLink.webHost)\(FriendInvitationLink.webPath)?u=alice",
            "https://\(FriendInvitationLink.legacyWebHost)/invite?u=alice",
            "https://caprichometro.app/invite/alice",
            "https://adrianrobaina102.github.io/Caprichometro-Android/invite/?u=alice"
        ] {
            XCTAssertEqual(FriendInvitationLink.username(from: try XCTUnwrap(URL(string: text))), "alice", text)
        }
    }

    func testOldTokensAndMalformedOrForeignLinksAreRejected() throws {
        let oldToken = String(repeating: "a", count: 64)
        for text in [
            "caprichometro://invite/\(oldToken)",
            "https://\(FriendInvitationLink.webHost)\(FriendInvitationLink.webPath)#\(oldToken)",
            "caprichometro://invite/ab",
            "caprichometro://invite/alice/extra",
            "caprichometro://other/alice",
            "https://evil.example/invite/alice",
            "https://user@\(FriendInvitationLink.webHost)\(FriendInvitationLink.webPath)?u=alice"
        ] {
            XCTAssertNil(FriendInvitationLink.username(from: try XCTUnwrap(URL(string: text))), text)
        }
    }

    func testRouterPersistsUsernameAcrossLoginAndDiscardsOldRedemptionToken() throws {
        let name = "FriendInvitationTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(String(repeating: "a", count: 64), forKey: "pendingFriendInvitationToken")
        let first = FriendInvitationRouter(defaults: defaults)
        XCTAssertNil(defaults.string(forKey: "pendingFriendInvitationToken"))
        XCTAssertTrue(first.open(try FriendInvitationLink.shareURL(username: "alice")))
        let restored = FriendInvitationRouter(defaults: defaults)
        XCTAssertEqual(restored.pendingSearchUsername, "alice")
        XCTAssertFalse(restored.open(try XCTUnwrap(URL(string: "com.googleusercontent.apps.example:/oauth"))))
        XCTAssertEqual(restored.pendingSearchUsername, "alice")
        restored.clearSearch(username: "bob")
        XCTAssertEqual(restored.pendingSearchUsername, "alice")
        restored.clearSearch(username: "alice")
        XCTAssertNil(FriendInvitationRouter(defaults: defaults).pendingSearchUsername)
    }

    func testShareReadsOwnProfileAndIncludesOneClickableURLAndRequestMessage() async {
        let profiles = FeedTestProfileRepository()
        profiles.profiles["viewer"] = profile()
        let model = makeModel(profiles: profiles)
        await model.prepareInvitation()
        XCTAssertEqual(profiles.requestedIDs, ["viewer"])
        XCTAssertEqual(model.share?.url.absoluteString,
                       "https://\(FriendInvitationLink.webHost)\(FriendInvitationLink.webPath)?u=alice")
        XCTAssertTrue(model.share?.message.contains("@alice") == true)
        XCTAssertTrue(model.share?.message.contains("solicitud") == true)
        XCTAssertTrue(model.share?.text.hasSuffix("\n\n" + (model.share?.url.absoluteString ?? "")) == true)
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(profiles.profiles["viewer"], profile())
    }

    func testSharingRequiresSessionWithoutReadingAProfile() async {
        let profiles = FeedTestProfileRepository()
        let model = makeModel(profiles: profiles, currentUser: { nil })
        await model.prepareInvitation()
        XCTAssertTrue(profiles.requestedIDs.isEmpty)
        XCTAssertNil(model.share)
        XCTAssertNotNil(model.errorMessage)
    }

    func testMissingProfileDoesNotInventAUsernameOrShareALink() async {
        let model = makeModel(profiles: FeedTestProfileRepository())
        await model.prepareInvitation()
        XCTAssertNil(model.share)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertFalse(model.isProcessing)
    }

    func testProfileReadFailureCanBeRetried() async {
        let profiles = FeedTestProfileRepository()
        profiles.error = TestFailure.expected
        let model = makeModel(profiles: profiles)
        await model.prepareInvitation()
        XCTAssertNil(model.share)
        XCTAssertNotNil(model.errorMessage)
        profiles.error = nil
        profiles.profiles["viewer"] = profile()
        await model.prepareInvitation()
        XCTAssertNotNil(model.share)
        XCTAssertNil(model.errorMessage)
    }

    func testAccountChangeDoesNotPublishPreviousAccountsInvitation() async {
        let profiles = FeedTestProfileRepository()
        var pending: CheckedContinuation<UserProfile?, Error>?
        profiles.handler = { _ in
            try await withCheckedThrowingContinuation { pending = $0 }
        }
        var userID: String? = "viewer"
        let model = makeModel(profiles: profiles, currentUser: { userID })
        let task = Task { await model.prepareInvitation() }
        while pending == nil { await Task.yield() }
        userID = "other-account"
        pending?.resume(returning: profile())
        await task.value
        XCTAssertNil(model.share)
        XCTAssertNil(model.errorMessage)
    }

    private func makeModel(
        profiles: FeedTestProfileRepository,
        currentUser: @escaping () -> String? = { "viewer" }
    ) -> FriendInvitationViewModel {
        FriendInvitationViewModel(
            getProfileUseCase: GetUserProfileUseCase(repository: profiles),
            currentUserIDProvider: currentUser
        )
    }

    private func profile() -> UserProfile {
        UserProfile(id: "viewer", username: "alice", createdAt: Date(timeIntervalSince1970: 1))
    }
}
