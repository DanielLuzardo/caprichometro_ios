protocol Validator<Input>: AnyObject {
    associatedtype Input

    @discardableResult
    func setNext(_ next: any Validator<Input>) -> any Validator<Input>
    func validate(_ input: Input) throws
}

class BaseValidator<Input>: Validator {
    private var nextValidator: (any Validator<Input>)?

    @discardableResult
    func setNext(_ next: any Validator<Input>) -> any Validator<Input> {
        nextValidator = next
        return next
    }

    func validate(_ input: Input) throws {
        try nextValidator?.validate(input)
    }
}
