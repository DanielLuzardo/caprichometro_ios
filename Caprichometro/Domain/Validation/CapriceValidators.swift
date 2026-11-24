import Foundation

enum CapriceValidationError: Error, Equatable, Sendable {
    case questionRequired
    case questionTooShort
    case questionTooLong
    case firstAnswerRequired
    case secondAnswerRequired
    case firstAnswerTooLong
    case secondAnswerTooLong
    case duplicateAnswers
    case invalidPrice
}

// Datos del formulario normalizados; no es un documento persistido.
struct CapriceDraft: Sendable {
    static let minQuestionLength = 6
    static let maxQuestionLength = 200
    static let maxOptionLength = 60
    static let maxPrice = 1_000_000.0

    let question: String
    let answer1: String
    let answer2: String

    init(question: String, answer1: String, answer2: String) {
        self.question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        self.answer1 = answer1.trimmingCharacters(in: .whitespacesAndNewlines)
        self.answer2 = answer2.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasDuplicateAnswers: Bool {
        !answer1.isEmpty && !answer2.isEmpty
            && answer1.caseInsensitiveCompare(answer2) == .orderedSame
    }
}

final class NotBlankQuestionValidator: BaseValidator<CapriceDraft> {
    override func validate(_ input: CapriceDraft) throws {
        guard !input.question.isEmpty else { throw CapriceValidationError.questionRequired }
        try super.validate(input)
    }
}

final class MinQuestionLengthValidator: BaseValidator<CapriceDraft> {
    override func validate(_ input: CapriceDraft) throws {
        guard input.question.count >= CapriceDraft.minQuestionLength else {
            throw CapriceValidationError.questionTooShort
        }
        try super.validate(input)
    }
}

final class MaxQuestionLengthValidator: BaseValidator<CapriceDraft> {
    override func validate(_ input: CapriceDraft) throws {
        guard input.question.count <= CapriceDraft.maxQuestionLength else {
            throw CapriceValidationError.questionTooLong
        }
        try super.validate(input)
    }
}

final class NotBlankOptionsValidator: BaseValidator<CapriceDraft> {
    override func validate(_ input: CapriceDraft) throws {
        guard !input.answer1.isEmpty else { throw CapriceValidationError.firstAnswerRequired }
        guard !input.answer2.isEmpty else { throw CapriceValidationError.secondAnswerRequired }
        try super.validate(input)
    }
}

final class MaxOptionsLengthValidator: BaseValidator<CapriceDraft> {
    override func validate(_ input: CapriceDraft) throws {
        guard input.answer1.count <= CapriceDraft.maxOptionLength else {
            throw CapriceValidationError.firstAnswerTooLong
        }
        guard input.answer2.count <= CapriceDraft.maxOptionLength else {
            throw CapriceValidationError.secondAnswerTooLong
        }
        try super.validate(input)
    }
}

final class DifferentOptionsValidator: BaseValidator<CapriceDraft> {
    override func validate(_ input: CapriceDraft) throws {
        guard !input.hasDuplicateAnswers else { throw CapriceValidationError.duplicateAnswers }
        try super.validate(input)
    }
}

enum CapriceValidators {
    static func makeChain() -> any Validator<CapriceDraft> {
        let first = NotBlankQuestionValidator()
        first.setNext(MinQuestionLengthValidator())
            .setNext(MaxQuestionLengthValidator())
            .setNext(NotBlankOptionsValidator())
            .setNext(MaxOptionsLengthValidator())
            .setNext(DifferentOptionsValidator())
        return first
    }
}
