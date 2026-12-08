import XCTest
@testable import Caprichometro

@MainActor
final class SaveCapriceUseCaseTests: XCTestCase {
    func testSaveCapriceStoresQuestionAndOptionsAndReturnsDocumentID() async throws {
        let repository = TestCapriceRepository()
        repository.documentID = "firebase-doc-id-123"

        let useCase = SaveCapriceUseCase(repository: repository)
        let startedAt = Int64(Date().timeIntervalSince1970 * 1_000)

        let returnedCaprice = try await useCase.execute(
            type: "Compra",
            question: "¿Me compro estos zapatos?",
            answer1: "Sí, me los compro",
            answer2: "No, mejor ahorro",
            userID: "user-123"
        )

        let finishedAt = Int64(Date().timeIntervalSince1970 * 1_000)

        XCTAssertEqual(returnedCaprice.id, "firebase-doc-id-123")
        XCTAssertEqual(repository.savedCaprices.count, 1)

        let savedCaprice = try XCTUnwrap(repository.savedCaprices.first)

        XCTAssertEqual(savedCaprice.userID, "user-123")
        XCTAssertEqual(savedCaprice.type, "Compra")
        XCTAssertEqual(savedCaprice.question, "¿Me compro estos zapatos?")
        XCTAssertEqual(savedCaprice.answer1, "Sí, me los compro")
        XCTAssertEqual(savedCaprice.answer2, "No, mejor ahorro")
        XCTAssertGreaterThanOrEqual(savedCaprice.timestamp, startedAt)
        XCTAssertLessThanOrEqual(savedCaprice.timestamp, finishedAt)
    }

    func testInvalidDraftIsRejectedBeforeRepositoryWrite() async {
        let inputs: [(String, String, String, CapriceValidationError)] = [
            ("", "Sí", "No", .questionRequired),
            ("12345", "Sí", "No", .questionTooShort),
            ("123456", "", "No", .firstAnswerRequired),
            ("123456", "Sí", " ", .secondAnswerRequired),
            ("123456", " Sí ", "sí", .duplicateAnswers)
        ]
        for (question, first, second, expected) in inputs {
            let repository = TestCapriceRepository()
            repository.saveError = TestFailure.expected
            do {
                _ = try await SaveCapriceUseCase(repository: repository).execute(
                    type: "Compra", question: question, answer1: first, answer2: second, userID: "author"
                )
                XCTFail("Expected validation failure")
            } catch { XCTAssertEqual(error as? CapriceValidationError, expected) }
            XCTAssertTrue(repository.savedCaprices.isEmpty)
        }
    }

    func testBuilderValuesReachRepositoryAndReturnedCapriceKeepsPhotoAndTimestamp() async throws {
        let repository = TestCapriceRepository()
        repository.documentID = "firebase-id"
        let returned = try await SaveCapriceUseCase(repository: repository).execute(
            type: "Plan", question: " ¿Vamos al cine? ", answer1: " Sí ", answer2: " No ",
            userID: "author", imageURL: "data:image/webp;base64,test"
        )
        let stored = try XCTUnwrap(repository.savedCaprices.first)
        XCTAssertEqual(stored.id, "")
        XCTAssertEqual(returned.id, "firebase-id")
        XCTAssertEqual(stored.question, "¿Vamos al cine?")
        XCTAssertEqual(stored.answer1, "Sí")
        XCTAssertEqual(stored.answer2, "No")
        XCTAssertEqual(returned.imageURL, stored.imageURL)
        XCTAssertEqual(returned.imageURL, "data:image/webp;base64,test")
        XCTAssertEqual(returned.timestamp, stored.timestamp)
        XCTAssertEqual(returned.expirationTimestamp, stored.expirationTimestamp)
    }

    func testInvalidPriceIsRejectedBeforeRepositoryWrite() async {
        let repository = TestCapriceRepository()
        do {
            _ = try await SaveCapriceUseCase(repository: repository).execute(
                type: "Compra", question: "123456", answer1: "Sí", answer2: "No",
                userID: "author", price: 1_000_001
            )
            XCTFail("Expected validation failure")
        } catch {
            XCTAssertEqual(error as? CapriceValidationError, .invalidPrice)
        }
        XCTAssertTrue(repository.savedCaprices.isEmpty)
    }

    func testRepositoryFailureIsPropagatedAfterSuccessfulValidation() async {
        let repository = TestCapriceRepository()
        repository.saveError = TestFailure.expected
        do {
            _ = try await SaveCapriceUseCase(repository: repository).execute(
                type: "Compra", question: "123456", answer1: "Sí", answer2: "No", userID: "author"
            )
            XCTFail("Expected repository failure")
        } catch { XCTAssertTrue(error is TestFailure) }
    }

}
