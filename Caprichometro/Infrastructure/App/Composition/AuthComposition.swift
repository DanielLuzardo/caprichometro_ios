@MainActor
enum AuthComposition {
    static func makeViewModel() -> AuthViewModel {
        let authRepository = FirebaseAuthRepository()
        let authUseCases = AuthUseCases(repository: authRepository)
        let profileRepository = FirestoreUserProfileRepository()
        let completeSocialSignInUseCase = CompleteSocialSignInUseCase(
            authUseCases: authUseCases,
            userProfileRepository: profileRepository
        )

        let registerUserUseCase = RegisterUserUseCase(
            authUseCases: authUseCases,
            userProfileRepository: profileRepository
        )

        return AuthViewModel(
            useCases: authUseCases,
            registerUserUseCase: registerUserUseCase,
            completeSocialSignInUseCase: completeSocialSignInUseCase
        )
    }

    static func makePreviewViewModel() -> AuthViewModel {
        let authUseCases = AuthUseCases(repository: PreviewAuthRepository())
        let profileRepository = PreviewUserProfileRepository()
        let completeSocialSignInUseCase = CompleteSocialSignInUseCase(
            authUseCases: authUseCases,
            userProfileRepository: profileRepository
        )

        let registerUserUseCase = RegisterUserUseCase(
            authUseCases: authUseCases,
            userProfileRepository: profileRepository
        )

        return AuthViewModel(
            useCases: authUseCases,
            registerUserUseCase: registerUserUseCase,
            completeSocialSignInUseCase: completeSocialSignInUseCase
        )
    }
}

@MainActor
private final class PreviewAuthRepository: AuthRepository {
    private var onChange: (@MainActor (Bool) -> Void)?
    var currentUserID: String? { "preview-user-id" }
    func ensureRecentLoginForDeletion(userID: String) async throws {}
    func deleteAccount(userID: String) async throws { onChange?(false) }

    func signIn(email: String, password: String) async throws {
        onChange?(true)
    }

    func register(email: String, password: String) async throws -> String {
        onChange?(true)
        return "preview-user-id"
    }

    func signIn(provider: SocialProvider) async throws -> AuthenticatedUser {
        onChange?(true)
        return AuthenticatedUser(
            id: "preview-user-id",
            email: "preview@example.com",
            displayName: "Preview User"
        )
    }

    func signOut() throws {
        onChange?(false)
    }

    func observeSession(
        _ onChange: @escaping @MainActor (Bool) -> Void
    ) throws {
        self.onChange = onChange
        onChange(false)
    }

    func stopObservingSession() {
        onChange = nil
    }
}

@MainActor
private final class PreviewUserProfileRepository: UserProfileRepository {
    func updateBiography(_ biography: String, for userID: String) async throws {}
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {}
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {}
    func deleteProfile(for userID: String) async throws {}
    func save(_ profile: UserProfile) async throws {}
    func isUsernameAvailable(_ username: String) async throws -> Bool {
        true
    }
    func findByUsername(_ username: String) async throws -> UserProfile? {
        nil
    }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] { [] }
    func findByID(_ userID: String) async throws -> UserProfile? {
        nil
    }
}
