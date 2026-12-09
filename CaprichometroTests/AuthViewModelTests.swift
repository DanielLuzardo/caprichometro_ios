import XCTest
@testable import Caprichometro

@MainActor
final class AuthViewModelTests: XCTestCase {
    func testGoogleSignInSuccessFinishesWithoutError() async {
        let repository = TestAuthRepository()
        let viewModel = makeViewModel(repository: repository)

        await viewModel.signInWithGoogle()

        XCTAssertTrue(repository.didRequestGoogleSignIn)
        XCTAssertEqual(repository.providerSignInCallCount, 1)
        XCTAssertFalse(viewModel.isSubmitting)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testGoogleSignInFailureShowsErrorAndFinishesSubmitting() async {
        let repository = TestAuthRepository()
        repository.providerSignInError = AuthenticationError.network
        let viewModel = makeViewModel(repository: repository)

        await viewModel.signInWithGoogle()

        XCTAssertFalse(viewModel.isSubmitting)
        XCTAssertEqual(
            viewModel.errorMessage,
            "No se pudo conectar. Comprueba tu conexión a internet."
        )
    }

    func testGoogleSignInCancellationDoesNotShowError() async {
        let repository = TestAuthRepository()
        repository.providerSignInError = AuthenticationError.cancelled
        let viewModel = makeViewModel(repository: repository)

        await viewModel.signInWithGoogle()

        XCTAssertFalse(viewModel.isSubmitting)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testRegistrationRejectsInvalidEmailFormat() {
        let viewModel = makeViewModel(repository: TestAuthRepository())
        viewModel.username = "dani"
        viewModel.birthday = Date(timeIntervalSince1970: 0)
        viewModel.email = "not-an-email"
        viewModel.password = "123456"

        XCTAssertFalse(viewModel.validate(isRegistering: true))
        XCTAssertEqual(viewModel.invalidField, .email)
        XCTAssertEqual(
            viewModel.errorMessage,
            "Introduce un correo electrónico válido."
        )
    }

    func testRegistrationRejectsPasswordShorterThanSixCharacters() {
        let viewModel = makeViewModel(repository: TestAuthRepository())
        viewModel.username = "dani"
        viewModel.birthday = Date(timeIntervalSince1970: 0)
        viewModel.email = "dani@example.com"
        viewModel.password = "12345"

        XCTAssertFalse(viewModel.validate(isRegistering: true))
        XCTAssertEqual(viewModel.invalidField, .password)
        XCTAssertEqual(
            viewModel.errorMessage,
            "La contraseña debe tener al menos 6 caracteres."
        )
    }

    func testRegistrationDoesNotEnterSessionUntilProfileIsSaved() async {
        let repository = TestAuthRepository()
        let useCases = AuthUseCases(repository: repository)
        let profileRepository = TestUserProfileRepository()
        var wasLoggedInBeforeProfileSave = false
        let registerUseCase = RegisterUserUseCase(
            authUseCases: useCases,
            userProfileRepository: profileRepository
        )
        let completeSocialSignInUseCase = CompleteSocialSignInUseCase(
            authUseCases: useCases,
            userProfileRepository: profileRepository
        )
        let viewModel = AuthViewModel(
            useCases: useCases,
            registerUserUseCase: registerUseCase,
            completeSocialSignInUseCase: completeSocialSignInUseCase
        )
        profileRepository.onProfileSave = {
            wasLoggedInBeforeProfileSave = viewModel.isLoggedIn
        }
        viewModel.username = "dani"
        viewModel.birthday = Date(timeIntervalSince1970: 0)
        viewModel.email = "dani@example.com"
        viewModel.password = "123456"
        viewModel.startObservingSession()

        await viewModel.register()

        XCTAssertFalse(wasLoggedInBeforeProfileSave)
        XCTAssertTrue(viewModel.isLoggedIn)
        XCTAssertNil(viewModel.errorMessage)
    }

    private func makeViewModel(repository: TestAuthRepository) -> AuthViewModel {
        let useCases = AuthUseCases(repository: repository)
        let profileRepository = TestUserProfileRepository()
        let registerUserUseCase = RegisterUserUseCase(
            authUseCases: useCases,
            userProfileRepository: profileRepository
        )
        let completeSocialSignInUseCase = CompleteSocialSignInUseCase(
            authUseCases: useCases,
            userProfileRepository: profileRepository
        )

        return AuthViewModel(
            useCases: useCases,
            registerUserUseCase: registerUserUseCase,
            completeSocialSignInUseCase: completeSocialSignInUseCase
        )
    }
}
