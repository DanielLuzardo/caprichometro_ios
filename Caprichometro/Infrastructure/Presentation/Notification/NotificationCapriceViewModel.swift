import Foundation
import Observation

@MainActor
@Observable
final class NotificationCapriceViewModel {
    private(set) var details: CapriceDetails?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let useCase: GetNotificationCapriceUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadVersion = 0

    init(
        useCase: GetNotificationCapriceUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.useCase = useCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    func load(route: CapriceNotificationRoute) async {
        loadVersion += 1
        let version = loadVersion
        details = nil
        errorMessage = nil
        isLoading = true
        defer { if loadVersion == version { isLoading = false } }

        guard let userID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión para abrir el capricho."
            return
        }
        if let recipient = route.recipientUserID, recipient != userID {
            errorMessage = "Este aviso pertenece a otra cuenta. Inicia sesión con la cuenta que lo recibió."
            return
        }

        do {
            let details = try await useCase.execute(
                capriceID: route.capriceID,
                userID: userID
            )
            try Task.checkCancellation()
            guard loadVersion == version, currentUserIDProvider() == userID else {
                return
            }
            self.details = details
        } catch is CancellationError {
            // Cerrar el detalle o abrir otro aviso cancela la carga anterior.
        } catch {
            guard !Task.isCancelled, loadVersion == version,
                  currentUserIDProvider() == userID else { return }

            switch error {
            case CapriceDetailsError.notFound:
                errorMessage = "Este capricho ya no existe."
            case CapriceDetailsError.invalidData:
                errorMessage = "No se pueden leer los datos de este capricho."
            case CapriceDetailsError.unavailable:
                errorMessage = "Este capricho ya no está disponible para tu cuenta."
            default:
                errorMessage = "No se pudo cargar el capricho. Vuelve a intentarlo."
            }

            let error = error as NSError
            print("[NotificationCaprice] \(error.domain) (\(error.code)): \(error.localizedDescription)")
        }
    }
}
