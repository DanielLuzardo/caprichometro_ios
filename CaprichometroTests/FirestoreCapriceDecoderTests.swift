import FirebaseFirestore
import Foundation
import XCTest
@testable import Caprichometro

final class FirestoreCapriceDecoderTests: XCTestCase {
    func testSharedCapriceFixturesDecodeWithContractValues() throws {
        let privateData = try fixture("caprice_private.json")
        let privateCaprice = try XCTUnwrap(
            FirestoreCapriceDecoder.decodePermissive(
                id: privateData["_documentId"] as? String ?? "",
                data: privateData
            )
        )
        XCTAssertEqual(privateCaprice.id, "cap_contract_private")
        XCTAssertEqual(privateCaprice.userID, "uid_author_1")
        XCTAssertEqual(privateCaprice.question, "¿Me compro estas zapatillas?")
        XCTAssertEqual(privateCaprice.price, 89.95)
        XCTAssertEqual(privateCaprice.timestamp, 1_732_640_000_000)
        XCTAssertEqual(privateCaprice.visibleToUserIDs, ["uid_author_1", "uid_friend_2"])
        XCTAssertEqual(privateCaprice.finalDecision, 1)

        let nearbyData = try fixture("caprice_nearby.json")
        let nearbyCaprice = try XCTUnwrap(
            FirestoreCapriceDecoder.decodePermissive(
                id: nearbyData["_documentId"] as? String ?? "",
                data: nearbyData
            )
        )
        XCTAssertEqual(nearbyCaprice.type, "Plan")
        XCTAssertEqual(nearbyCaprice.nearbyCell, "v1_2608_3525")
        XCTAssertNil(nearbyCaprice.price)

        let legacyImageData = try fixture("caprice_legacy_image.json")
        let legacyImageCaprice = try XCTUnwrap(
            FirestoreCapriceDecoder.decodePermissive(
                id: legacyImageData["_documentId"] as? String ?? "",
                data: legacyImageData
            )
        )
        XCTAssertTrue(legacyImageCaprice.hasImage)
        XCTAssertTrue(legacyImageCaprice.imageURL.hasPrefix("data:image/webp;base64,"))
    }

    func testTimestampAcceptsFirestoreNumberTimestampAndNumericString() throws {
        let numeric = try XCTUnwrap(
            FirestoreCapriceDecoder.decode(
                id: "numeric",
                data: capriceData(timestamp: NSNumber(value: 1_732_640_000_000))
            )
        )
        XCTAssertEqual(numeric.timestamp, 1_732_640_000_000)

        let firestoreTimestamp = Timestamp(
            seconds: 1_732_640_000,
            nanoseconds: 125_000_000
        )
        let timestamp = try XCTUnwrap(
            FirestoreCapriceDecoder.decode(
                id: "timestamp",
                data: capriceData(timestamp: firestoreTimestamp)
            )
        )
        XCTAssertEqual(timestamp.timestamp, 1_732_640_000_125)

        let numericString = try XCTUnwrap(
            FirestoreCapriceDecoder.decode(
                id: "legacy-string",
                data: capriceData(timestamp: "1732640000000")
            )
        )
        XCTAssertEqual(numericString.timestamp, 1_732_640_000_000)
    }

    func testInvalidLegacyTimestampFallsBackToZeroInFeedReads() throws {
        let caprice = try XCTUnwrap(
            FirestoreCapriceDecoder.decodePermissive(
                id: "invalid-time",
                data: capriceData(timestamp: "not-a-timestamp")
            )
        )

        XCTAssertEqual(caprice.timestamp, 0)
    }

    func testMalformedQuestionOrOptionsAreSkippedInsteadOfDefaulted() {
        for field in ["question", "answer1", "answer2"] {
            var data = capriceData(timestamp: 1_732_640_000_000)
            data[field] = "   "

            XCTAssertNil(
                FirestoreCapriceDecoder.decodePermissive(id: "malformed", data: data),
                "A caprice with an empty \(field) must be skipped."
            )
        }
    }

    func testInvalidOptionalPriceAndFinalDecisionAreIgnored() throws {
        var data = capriceData(timestamp: 1_732_640_000_000)
        data["price"] = -1
        data["finalDecision"] = 3

        let caprice = try XCTUnwrap(
            FirestoreCapriceDecoder.decodePermissive(id: "invalid-optionals", data: data)
        )

        XCTAssertNil(caprice.price)
        XCTAssertNil(caprice.finalDecision)
    }

    private func capriceData(timestamp: Any) -> [String: Any] {
        [
            "userId": "uid_author_1",
            "type": "Compra",
            "question": "¿Me compro esto?",
            "answer1": "Sí",
            "answer2": "No",
            "timestamp": timestamp
        ]
    }

    private func fixture(_ name: String) throws -> [String: Any] {
        var directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        for _ in 0..<4 {
            let candidate = directory
                .appendingPathComponent("shared-docs/contracts", isDirectory: true)
                .appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: candidate.path) {
                let data = try Data(contentsOf: candidate)
                return try XCTUnwrap(
                    JSONSerialization.jsonObject(with: data) as? [String: Any]
                )
            }
            directory.deleteLastPathComponent()
        }

        throw NSError(
            domain: "FirestoreCapriceDecoderTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Could not locate shared-docs/contracts/\(name)"]
        )
    }
}
