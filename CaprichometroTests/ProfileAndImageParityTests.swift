import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class ProfileAndImageParityTests: XCTestCase {
    func testProfileCategoryStatisticsCountEverySupportedCategory() {
        let statistics = ProfileCategoryStatistics(caprices: [
            caprice(type: "Compra"),
            caprice(type: "Plan"),
            caprice(type: "Ropa"),
            caprice(type: "Tecnología"),
            caprice(type: "Comida"),
            caprice(type: "Viaje"),
            caprice(type: "Otro")
        ])

        XCTAssertEqual(statistics.count(for: .purchases), 1)
        XCTAssertEqual(statistics.count(for: .plans), 1)
        XCTAssertEqual(statistics.count(for: .clothing), 1)
        XCTAssertEqual(statistics.count(for: .technology), 1)
        XCTAssertEqual(statistics.count(for: .food), 1)
        XCTAssertEqual(statistics.count(for: .travel), 1)
        XCTAssertEqual(statistics.count(for: .other), 1)
    }

    func testProfileCategoryStatisticsNormalizeAccentsAndUnknownTypes() {
        let statistics = ProfileCategoryStatistics(caprices: [
            caprice(type: "TECNOLOGIA"),
            caprice(type: "algo nuevo")
        ])

        XCTAssertEqual(statistics.count(for: .technology), 1)
        XCTAssertEqual(statistics.count(for: .other), 1)
    }

    func testDecisionStatisticsUsesWholeIntegerPercentage() {
        let statistics = ProfileDecisionStatistics(resolvedCount: 3, followedDecisionCount: 2)
        XCTAssertEqual(statistics.percentage, 66)
    }

    func testDecisionStatisticsReturnsZeroWhenThereAreNoResolvedCaprices() {
        XCTAssertEqual(ProfileDecisionStatistics(resolvedCount: 0, followedDecisionCount: 0).percentage, 0)
    }

    func testUpdateUserPhotoEncodesWebPDataAndPersistsIt() async throws {
        let repository = PhotoProfileRepository()
        let data = Data([0, 1, 2, 255])

        let result = try await UpdateUserPhotoUseCase(repository: repository)
            .execute(userID: "owner", imageData: data)

        XCTAssertEqual(result, "data:image/webp;base64,\(data.base64EncodedString())")
        XCTAssertEqual(repository.updatedPhotoURL, result)
        XCTAssertEqual(repository.updatedPhotoUserID, "owner")
    }

    func testUpdateUserPhotoWithNilDataClearsTheStoredPhoto() async throws {
        let repository = PhotoProfileRepository()

        let result = try await UpdateUserPhotoUseCase(repository: repository)
            .execute(userID: "owner", imageData: nil)

        XCTAssertEqual(result, "")
        XCTAssertEqual(repository.updatedPhotoURL, "")
    }

    func testGetProfileStatisticsCountsVotesAndIgnoresOtherCaprices() async throws {
        let repository = TestVoteRepository()
        repository.votes = [
            VotingFixture.vote(option: 1),
            VotingFixture.vote(option: 1, voterID: "friend-2"),
            VotingFixture.vote(option: 2, voterID: "friend-3"),
            VotingFixture.vote(option: 2, voterID: "friend-4", capriceID: "another-caprice")
        ]

        let result = try await GetProfileStatisticsUseCase(voteRepository: repository)
            .execute(caprice: VotingFixture.caprice())

        XCTAssertEqual(result.voteCount, 3)
        XCTAssertEqual(result.verdict.summary.option1Count, 2)
        XCTAssertEqual(result.verdict.summary.option2Count, 1)
    }

    func testGetProfileStatisticsPropagatesVoteReadFailure() async {
        let repository = FailingProfileStatsVoteRepository()

        do {
            _ = try await GetProfileStatisticsUseCase(voteRepository: repository)
                .execute(caprice: VotingFixture.caprice())
            XCTFail("Expected vote read failure")
        } catch VotingTestError.expected {
            // The use case preserves repository failures for the caller.
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testAppLanguageExposesSystemSpanishAndEnglishChoices() {
        XCTAssertEqual(AppLanguage.allCases.map(\.rawValue), ["system", "es", "en"])
        XCTAssertEqual(AppLanguage.system.title, "Seguir idioma del sistema")
        XCTAssertEqual(AppLanguage.spanish.title, "Español")
        XCTAssertEqual(AppLanguage.english.title, "English")
    }

    func testAppLanguageUsesExpectedLocaleIdentifiers() {
        XCTAssertEqual(AppLanguage.spanish.locale.identifier, "es")
        XCTAssertEqual(AppLanguage.english.locale.identifier, "en")
    }

    func testImageProcessorRejectsInvalidInputWhenCompressing() async {
        do {
            _ = try await CapriceImageProcessor.compressToWebP(Data("not an image".utf8))
            XCTFail("Expected invalid image error")
        } catch CapriceImageError.invalidImage {
            // Invalid bytes must be rejected before attempting to upload.
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testImageProcessorRejectsInvalidInputWhenDecoding() async {
        do {
            _ = try await CapriceImageProcessor.decodeImage(Data("not an image".utf8))
            XCTFail("Expected invalid image error")
        } catch CapriceImageError.invalidImage {
            // Invalid bytes must be rejected before rendering.
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private func caprice(type: String) -> Caprice {
        Caprice(id: UUID().uuidString, userID: "owner", type: type,
                question: "Question", answer1: "Yes", answer2: "No", timestamp: 1)
    }
}

@MainActor
private final class PhotoProfileRepository: UserProfileRepository {
    private(set) var updatedPhotoURL: String?
    private(set) var updatedPhotoUserID: String?

    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findByUsername(_ username: String) async throws -> UserProfile? { nil }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] { [] }
    func save(_ profile: UserProfile) async throws {}
    func findByID(_ userID: String) async throws -> UserProfile? { nil }
    func deleteProfile(for userID: String) async throws {}
    func updateBiography(_ biography: String, for userID: String) async throws {}
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {
        updatedPhotoURL = photoURL
        updatedPhotoUserID = userID
    }
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {}
}

@MainActor
private final class FailingProfileStatsVoteRepository: VoteRepository {
    func castVote(_ vote: Vote) async throws -> Vote { vote }
    func updateVote(_ vote: Vote) async throws -> Vote { vote }
    func getUserVote(capriceID: String, voterID: String) async throws -> Vote? { nil }
    func getVotes(capriceID: String) async throws -> [Vote] { throw VotingTestError.expected }
    func observeVotes(capriceID: String) -> AsyncThrowingStream<[Vote], Error> {
        AsyncThrowingStream { $0.finish() }
    }
}
