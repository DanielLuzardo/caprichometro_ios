import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class CapriceBuilderTests: XCTestCase {
    func testBuilderNormalizesTextAndPreservesAllMetadata() throws {
        let caprice = try Caprice.Builder()
            .setID("caprice-1")
            .setUserID("author")
            .setType("Plan")
            .setQuestion(" ¿Vamos al cine? \n")
            .setOptions(" Sí ", " No ")
            .setImageURL("data:image/webp;base64,test")
            .setTimestamp(1_700_000_000_000)
            .build()

        XCTAssertEqual(caprice.id, "caprice-1")
        XCTAssertEqual(caprice.userID, "author")
        XCTAssertEqual(caprice.type, "Plan")
        XCTAssertEqual(caprice.question, "¿Vamos al cine?")
        XCTAssertEqual(caprice.answer1, "Sí")
        XCTAssertEqual(caprice.answer2, "No")
        XCTAssertEqual(caprice.imageURL, "data:image/webp;base64,test")
        XCTAssertEqual(caprice.timestamp, 1_700_000_000_000)
        XCTAssertEqual(caprice.expirationTimestamp, 1_700_000_300_000)
    }

    func testBuilderRejectsInvalidDraftInsteadOfConstructingCaprice() {
        let inputs: [(String, String, String, CapriceValidationError)] = [
            ("", "Sí", "No", .questionRequired),
            ("12345", "Sí", "No", .questionTooShort),
            ("123456", " ", "No", .firstAnswerRequired),
            ("123456", "Sí", "", .secondAnswerRequired),
            ("123456", " Sí ", "sí", .duplicateAnswers)
        ]
        for (question, first, second, expected) in inputs {
            XCTAssertThrowsError(try Caprice.Builder().setQuestion(question).setOptions(first, second).build()) {
                XCTAssertEqual($0 as? CapriceValidationError, expected)
            }
        }
    }

    func testDefaultMetadataKeepsFirestoreGeneratedIDAndOptionalImage() throws {
        let startedAt = Int64(Date().timeIntervalSince1970 * 1_000)
        let caprice = try Caprice.Builder().setUserID("author").setQuestion("123456").setOptions("Sí", "No").build()
        let finishedAt = Int64(Date().timeIntervalSince1970 * 1_000)
        XCTAssertEqual(caprice.id, "")
        XCTAssertEqual(caprice.type, "Compra")
        XCTAssertEqual(caprice.imageURL, "")
        XCTAssertGreaterThanOrEqual(caprice.timestamp, startedAt)
        XCTAssertLessThanOrEqual(caprice.timestamp, finishedAt)
    }

    func testAddingSavedDocumentIDKeepsTimestampAndPreviouslyBuiltValue() throws {
        let builder = Caprice.Builder().setUserID("author").setQuestion("123456")
            .setOptions("Sí", "No").setTimestamp(1_700_000_000_000)
        let initial = try builder.build()
        let saved = try builder.setID("firebase-id").build()
        XCTAssertEqual(initial.id, "")
        XCTAssertEqual(saved.id, "firebase-id")
        XCTAssertEqual(saved.timestamp, initial.timestamp)
        XCTAssertEqual(saved.expirationTimestamp, initial.expirationTimestamp)
        XCTAssertEqual(saved.question, initial.question)
    }

    func testBuilderRejectsOutOfRangePriceAndAcceptsBounds() throws {
        for invalidPrice in [-0.01, 1_000_000.01, .infinity, .nan] {
            XCTAssertThrowsError(
                try Caprice.Builder()
                    .setUserID("author")
                    .setQuestion("123456")
                    .setOptions("Sí", "No")
                    .setPrice(invalidPrice)
                    .build()
            ) {
                XCTAssertEqual($0 as? CapriceValidationError, .invalidPrice)
            }
        }

        let zeroCaprice = try Caprice.Builder()
            .setUserID("author").setQuestion("123456").setOptions("Sí", "No").setPrice(0).build()
        XCTAssertEqual(zeroCaprice.price, 0)

        let maxCaprice = try Caprice.Builder()
            .setUserID("author").setQuestion("123456").setOptions("Sí", "No").setPrice(1_000_000).build()
        XCTAssertEqual(maxCaprice.price, 1_000_000)
    }

    func testHasImageReflectsMediaFlagOrLegacyImageURL() {
        let subcollectionOnly = Caprice(
            id: "c1", userID: "u1", type: "Compra", question: "123456",
            answer1: "Sí", answer2: "No", timestamp: 1_000, imageURL: "", hasImage: true
        )
        XCTAssertTrue(subcollectionOnly.hasImage)

        let legacyOnly = Caprice(
            id: "c2", userID: "u1", type: "Compra", question: "123456",
            answer1: "Sí", answer2: "No", timestamp: 1_000, imageURL: "data:image/webp;base64,abc"
        )
        XCTAssertTrue(legacyOnly.hasImage)

        let noImage = Caprice(
            id: "c3", userID: "u1", type: "Compra", question: "123456",
            answer1: "Sí", answer2: "No", timestamp: 1_000
        )
        XCTAssertFalse(noImage.hasImage)
    }
}
