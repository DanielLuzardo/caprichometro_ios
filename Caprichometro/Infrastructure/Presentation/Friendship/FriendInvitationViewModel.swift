import Foundation
import Observation

struct FriendInvitationShare: Identifiable {
    let id = UUID()
    let url: URL
    let message: String
    let userID: String
    let username: String
    let photoURL: String

    var text: String { message + "\n\n" + url.absoluteString }
}

@MainActor
@Observable
final class FriendInvitationViewModel {
    private(set) var isProcessing = false
    private(set) var errorMessage: String?
    var share: FriendInvitationShare?

    private let getProfileUseCase: GetUserProfileUseCase
    private let currentUserIDProvider: () -> String?

    init(
        getProfileUseCase: GetUserProfileUseCase,
        currentUserIDProvider: @escaping () -> String?
    ) {
        self.getProfileUseCase = getProfileUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    func prepareInvitation() async {
        guard !isProcessing else { return }
        errorMessage = nil
        share = nil
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            errorMessage = "Inicia sesión para invitar a un amigo."
            return
        }
        isProcessing = true
        defer { isProcessing = false }
        do {
            let profile = try await getProfileUseCase.execute(userID: userID)
            try Task.checkCancellation()
            guard currentUserIDProvider() == userID else { return }
            let username = UsernameRules.normalize(profile.username)
            share = FriendInvitationShare(
                url: try FriendInvitationLink.shareURL(username: username),
                message: "Soy @\(username) en Caprichómetro. Abre el enlace para encontrarme y enviarme una solicitud de amistad.",
                userID: profile.id,
                username: username,
                photoURL: profile.photoURL
            )
        } catch is CancellationError {
        } catch {
            guard currentUserIDProvider() == userID else { return }
            errorMessage = "No se pudo preparar la invitación. Comprueba tu perfil y vuelve a intentarlo."
        }
    }
}
