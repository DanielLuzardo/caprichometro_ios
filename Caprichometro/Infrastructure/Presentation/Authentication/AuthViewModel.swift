import Foundation
import Observation

@MainActor
@Observable
final class AuthViewModel {
    private static let minimumRegistrationAgeYears = 13

    enum Field: Hashable {
        case username
        case email
        case password
    }

    var username = ""
    var birthday: Date?
    var email = ""
    var password = ""
    private(set) var isSubmitting = false
    private(set) var isLoggedIn = false
    private(set) var isCheckingSession = true
    private(set) var currentSessionUserID: String?
    private(set) var errorMessage: String?
    private(set) var invalidField: Field?
    private(set) var signOutError: String?
    private var isRegisteringAccount = false
    private var isCompletingSocialSignIn = false
    private let useCases: AuthUseCases
    private let registerUserUseCase: RegisterUserUseCase
    private let completeSocialSignInUseCase: CompleteSocialSignInUseCase

    init(
        useCases: AuthUseCases,
        registerUserUseCase: RegisterUserUseCase,
        completeSocialSignInUseCase: CompleteSocialSignInUseCase
    ) {
        self.useCases = useCases
        self.registerUserUseCase = registerUserUseCase
        self.currentSessionUserID = useCases.currentUserID
        self.completeSocialSignInUseCase = completeSocialSignInUseCase
    }
    var showsSignOutError: Bool {
        get { signOutError != nil }
        set { if !newValue { signOutError = nil } }
    }

    func startObservingSession() {
        do {
            try useCases.observeSession { [weak self] isLoggedIn in
                guard let self else { return }
                self.currentSessionUserID = self.useCases.currentUserID
                self.isCheckingSession = false
                guard !self.isRegisteringAccount,
                      !self.isCompletingSocialSignIn else { return }
                self.isLoggedIn = isLoggedIn
            }
        } catch {
            isCheckingSession = false
            errorMessage = authenticationMessage(for: error)
        }
    }

    func stopObservingSession() {
        useCases.stopObservingSession()
    }

    func clearError() {
        errorMessage = nil
        invalidField = nil
    }

    func validate(isRegistering: Bool) -> Bool {
        clearError()
        if isRegistering {
            guard UsernameRules.isValid(username) else {
                errorMessage = "Usa de 3 a 20 letras, números o guiones bajos."
                invalidField = .username
                return false
            }
            guard let birthday else {
                errorMessage = "Selecciona tu fecha de nacimiento."
                invalidField = nil
                return false
            }

            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            let birthDay = calendar.startOfDay(for: birthday)

            guard birthDay <= today else {
                errorMessage = "La fecha de nacimiento no puede ser en el futuro."
                invalidField = nil
                return false
            }

            guard let earliestAllowedBirthday = calendar.date(
                byAdding: .year,
                value: -Self.minimumRegistrationAgeYears,
                to: today
            ), birthDay <= earliestAllowedBirthday else {
                errorMessage = "Debes tener al menos 13 años para registrarte"
                invalidField = nil
                return false
            }
        }
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalizedEmail.isEmpty else {
            errorMessage = "Introduce tu correo electrónico."
            invalidField = .email
            return false
        }

        let emailPattern = #"^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#

        guard normalizedEmail.range(
            of: emailPattern,
            options: .regularExpression
        ) != nil else {
            errorMessage = "Introduce un correo electrónico válido."
            invalidField = .email
            return false
        }

        guard !password.isEmpty else {
            errorMessage = "Introduce tu contraseña."
            invalidField = .password
            return false
        }

        if isRegistering && password.count < 6 {
            errorMessage = "La contraseña debe tener al menos 6 caracteres."
            invalidField = .password
            return false
        }
        errorMessage = nil
        invalidField = nil
        return true
    }

    func signIn() async {
        await authenticate(isRegistering: false)
    }

    func register() async {
        await authenticate(isRegistering: true)
    }

    private func authenticate(isRegistering: Bool) async {
        guard !isSubmitting, validate(isRegistering: isRegistering) else { return }
        let submittedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let submittedPassword = password
        isSubmitting = true
        if isRegistering {
            isRegisteringAccount = true
        }
        defer {
            isSubmitting = false
            if isRegistering {
                isRegisteringAccount = false
            }
        }

        do {
            if isRegistering {
                try await registerUserUseCase.execute(
                    username: username,
                    email: submittedEmail,
                    password: submittedPassword
                )
                currentSessionUserID = useCases.currentUserID
                isLoggedIn = true
            } else {
                try await useCases.signIn(
                    email: submittedEmail,
                    password: submittedPassword
                )
                currentSessionUserID = useCases.currentUserID
                isLoggedIn = currentSessionUserID != nil
            }
            password = ""
        } catch {
            if isRegistering {
                isLoggedIn = useCases.currentUserID != nil
            }
            errorMessage = authenticationMessage(for: error)
        }
    }

    func signInWithGoogle() async {
        await signIn(provider: .google)
    }

    private func signIn(provider: SocialProvider) async {
        guard !isSubmitting else { return }
        clearError()
        isSubmitting = true
        isCompletingSocialSignIn = true
        defer {
            isSubmitting = false
            isCompletingSocialSignIn = false
        }
        do {
            try await completeSocialSignInUseCase.execute(provider: provider)
            currentSessionUserID = useCases.currentUserID
            password = ""
            isLoggedIn = currentSessionUserID != nil
        } catch AuthenticationError.cancelled {
            // Cancelar el selector no es un fallo de autenticación.
        } catch {
            isLoggedIn = false
            errorMessage = authenticationMessage(for: error)
        }
    }

    func signOut() {
        do {
            try useCases.signOut()
            currentSessionUserID = useCases.currentUserID
            isLoggedIn = currentSessionUserID != nil
            username = ""
            birthday = nil
            email = ""
            password = ""
            clearError()
            signOutError = nil
        } catch {
            signOutError = "No se pudo cerrar la sesión. Inténtalo de nuevo."
        }
    }

    private func authenticationMessage(for error: Error) -> String {
        if let error = error as? RegisterUserError {
            switch error {
            case .invalidUsername:
                return "Usa de 3 a 20 letras, números o guiones bajos."
            case .accountCleanupFailed:
                return "No se pudo completar ni limpiar el registro. Comprueba tu conexión y, si persiste, contacta con soporte."
            }
        }

        if let error = error as? UserProfileRepositoryError {
            switch error {
            case .usernameAlreadyTaken:
                return "Ese nombre de usuario ya está ocupado."
            case .invalidUserProfileData:
                return "No se pudieron leer los datos del perfil. Inténtalo de nuevo."
            }
        }
        switch (error as? AuthenticationError) ?? .unknown {
        case .invalidEmail:
            return "Introduce un correo electrónico válido."
        case .invalidCredentials:
            return "El correo o la contraseña no son correctos."
        case .emailAlreadyInUse:
            return "Ese correo ya tiene una cuenta. Inicia sesión."
        case .weakPassword:
            return "La contraseña no cumple los requisitos. Utiliza al menos 6 caracteres."
        case .network:
            return "No se pudo conectar. Comprueba tu conexión a internet."
        case .tooManyRequests:
            return "Demasiados intentos. Espera un momento y vuelve a intentarlo."
        case .userDisabled:
            return "Esta cuenta está deshabilitada."
        case .operationNotAllowed:
            return "Este método de acceso no está habilitado en Firebase."
        case .notConfigured:
            return "Firebase no está inicializado."
        case .cancelled:
            return ""
        case .providerNotConfigured:
            return "Google no está configurado. Revisa el archivo de Firebase y el esquema URL de la app."
        case .presentationUnavailable:
            return "No se pudo abrir el acceso. Vuelve a intentarlo desde la pantalla principal."
        case .accountExists:
            return "Ya existe una cuenta con este correo. Inicia sesión con el método que utilizaste al registrarte."
        case .requiresRecentLogin:
            return "Vuelve a iniciar sesión para completar esta operación."
        case .unknown:
            return "No se pudo completar la operación. Inténtalo de nuevo."
            
        }
        
    }
}
