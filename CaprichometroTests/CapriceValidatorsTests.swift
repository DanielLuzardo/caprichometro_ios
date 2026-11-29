import XCTest
@testable import Caprichometro

@MainActor
final class CapriceValidatorsTests: XCTestCase {
    func testSixCharacterQuestionAndDistinctOptionsAreValidAfterTrimming() throws {
        let draft = CapriceDraft(question: " 123456 \n", answer1: " Sí ", answer2: " No ")
        XCTAssertNoThrow(try CapriceValidators.makeChain().validate(draft))
        XCTAssertEqual(draft.question, "123456")
        XCTAssertEqual(draft.answer1, "Sí")
        XCTAssertEqual(draft.answer2, "No")
    }

    func testBlankQuestionReportsFirstFailure() {
        assertRejected(question: " \n ", answer1: "", answer2: "", expected: .questionRequired)
    }

    func testFiveCharacterQuestionIsRejected() {
        assertRejected(question: " 12345 ", expected: .questionTooShort)
    }

    func testQuestionAtMaxLengthIsAcceptedAndOverMaxIsRejected() throws {
        let maxQuestion = String(repeating: "a", count: CapriceDraft.maxQuestionLength)
        XCTAssertNoThrow(
            try CapriceValidators.makeChain().validate(
                CapriceDraft(question: " \(maxQuestion) ", answer1: "Sí", answer2: "No")
            )
        )
        assertRejected(
            question: String(repeating: "a", count: CapriceDraft.maxQuestionLength + 1),
            expected: .questionTooLong
        )
    }

    func testOptionsAtMaxLengthAreAcceptedAndOverMaxAreRejected() throws {
        let maxOption = String(repeating: "x", count: CapriceDraft.maxOptionLength)
        XCTAssertNoThrow(
            try CapriceValidators.makeChain().validate(
                CapriceDraft(question: "123456", answer1: maxOption, answer2: String(repeating: "y", count: CapriceDraft.maxOptionLength))
            )
        )
        assertRejected(
            answer1: String(repeating: "x", count: CapriceDraft.maxOptionLength + 1),
            expected: .firstAnswerTooLong
        )
        assertRejected(
            answer2: String(repeating: "y", count: CapriceDraft.maxOptionLength + 1),
            expected: .secondAnswerTooLong
        )
    }

    func testBlankFirstOptionIsRejectedBeforeSecondOption() {
        assertRejected(answer1: " ", answer2: "", expected: .firstAnswerRequired)
    }

    func testBlankSecondOptionIsRejected() {
        assertRejected(answer2: " \n", expected: .secondAnswerRequired)
    }

    func testEqualOptionsAreRejectedIgnoringCaseAndOuterWhitespace() {
        for options in [(" Sí ", "sí"), ("AHORRAR", " ahorrar ")] {
            assertRejected(answer1: options.0, answer2: options.1, expected: .duplicateAnswers)
        }
    }

    func testEmptyOptionsDoNotProduceDuplicateOptionsWarning() {
        XCTAssertFalse(CapriceDraft(question: "123456", answer1: " ", answer2: "").hasDuplicateAnswers)
        XCTAssertFalse(CapriceDraft(question: "123456", answer1: "Sí", answer2: "").hasDuplicateAnswers)
    }

    func testChainStopsAtFailureAndPassesValidInputToNextValidator() throws {
        let first = NotBlankQuestionValidator()
        let next = CountingCapriceValidator()
        first.setNext(next)
        XCTAssertThrowsError(try first.validate(CapriceDraft(question: "", answer1: "Sí", answer2: "No")))
        XCTAssertEqual(next.callCount, 0)

        try first.validate(CapriceDraft(question: "123456", answer1: "Sí", answer2: "No"))
        XCTAssertEqual(next.callCount, 1)
    }

    private func assertRejected(
        question: String = "123456", answer1: String = "Sí", answer2: String = "No",
        expected: CapriceValidationError, file: StaticString = #filePath, line: UInt = #line
    ) {
        let draft = CapriceDraft(question: question, answer1: answer1, answer2: answer2)
        XCTAssertThrowsError(try CapriceValidators.makeChain().validate(draft), file: file, line: line) {
            XCTAssertEqual($0 as? CapriceValidationError, expected, file: file, line: line)
        }
    }
}

private final class CountingCapriceValidator: BaseValidator<CapriceDraft> {
    private(set) var callCount = 0
    override func validate(_ input: CapriceDraft) throws {
        callCount += 1
        try super.validate(input)
    }
}
