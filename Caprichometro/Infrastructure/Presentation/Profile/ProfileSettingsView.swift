import SwiftUI
import UIKit

struct ProfileSettingsView: View {
    let viewModel: ProfileSettingsViewModel
    let friendsCount: Int
    let onEditProfile: () -> Void
    let canEditProfile: Bool
    let onOpenFriends: () -> Void
    let onSignOut: () -> Void
    let onUnblock: (String) -> Void

    @Environment(\.openURL) private var openURL
    @State private var showsPrivacy = false
    @State private var showsLanguage = false
    @AppStorage(AppLanguage.storageKey) private var appLanguage = AppLanguage.system.rawValue
    @State private var loadRetryVersion = 0
    @State private var userToUnblock: UserProfile?
    @State private var showsNotificationSettingsError = false
    @State private var showsDeleteConfirmation = false
    @State private var deletionPassword = ""
    @State private var deletionRequested = false

    private var isDeleting: Bool { deletionRequested || viewModel.isDeletingAccount }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if showsPrivacy {
                    privacyContent
                } else if showsLanguage {
                    languageContent
                } else {
                    settingsContent
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .disabled(isDeleting)
        .background(ProfileStyle.sheet)
        .preferredColorScheme(.dark)
        .presentationBackground(ProfileStyle.sheet)
        .presentationCornerRadius(28)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isDeleting)
        .task(id: loadRetryVersion) { await viewModel.load() }
        .task(id: userToUnblock?.id) {
            guard let user = userToUnblock else { return }
            if await viewModel.unblock(user) { onUnblock(user.id) }
            if !Task.isCancelled { userToUnblock = nil }
        }
        .task(id: deletionRequested) {
            guard deletionRequested else { return }
            let password = viewModel.requiresPasswordForDeletion ? deletionPassword : nil
            deletionPassword = ""
            await viewModel.deleteAccount(password: password)
            if !Task.isCancelled { deletionRequested = false }
        }
        .onDisappear {
            deletionPassword = ""
            viewModel.reset()
        }
        .alert("¿Eliminar cuenta?", isPresented: $showsDeleteConfirmation) {
            if viewModel.requiresPasswordForDeletion {
                SecureField("Contraseña actual", text: $deletionPassword)
                    .textContentType(.password)
            }
            Button("Eliminar", role: .destructive) {
                deletionRequested = true
            }
            .disabled(viewModel.requiresPasswordForDeletion && deletionPassword.isEmpty)
            Button("Cancelar", role: .cancel) { deletionPassword = "" }
        } message: {
            if viewModel.requiresPasswordForDeletion {
                Text("Se eliminarán tu cuenta, tu perfil, tu nombre de usuario, tus amistades, tus caprichos con sus votos y los bloqueos que has creado. Esta acción no se puede deshacer. Confirma tu contraseña para continuar.")
            } else {
                Text("Se eliminarán tu cuenta, tu perfil, tu nombre de usuario, tus amistades, tus caprichos con sus votos y los bloqueos que has creado. Esta acción no se puede deshacer. Confirma tu identidad con Google para continuar.")
            }
        }
        .alert("Ajustes de notificaciones", isPresented: $showsNotificationSettingsError) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("No se pudieron abrir. Puedes revisarlos en Ajustes > Notificaciones > Caprichómetro.")
        }
    }

    private var settingsContent: some View {
        VStack(spacing: 0) {
            settingsRow("Editar perfil", icon: "person.crop.circle", action: onEditProfile)
                .disabled(!canEditProfile)
            divider
            settingsRow(
                friendsCount > 0 ? "Amigos (\(friendsCount))" : "Amigos",
                icon: "person.2",
                action: onOpenFriends
            )
            divider
            settingsRow("Notificaciones", icon: "bell", action: openNotificationSettings)
            divider
            settingsRow(
                viewModel.blockedUsers.isEmpty
                    ? "Privacidad"
                    : "Privacidad (\(viewModel.blockedUsers.count) bloqueados)",
                icon: "lock"
            ) {
                showsPrivacy = true
            }
            divider
            settingsRow("Idioma", icon: "globe") {
                showsLanguage = true
            }
            divider
            settingsRow("Cerrar sesión", icon: "rectangle.portrait.and.arrow.right", isDestructive: true, action: onSignOut)
        }
    }

    private var languageContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Button {
                    showsLanguage = false
                } label: {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 20))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Volver a ajustes")
                Text("Idioma")
                    .font(.system(size: 18, weight: .bold))
            }
            .foregroundStyle(.white)

            VStack(spacing: 0) {
                ForEach(AppLanguage.allCases) { language in
                    Button {
                        appLanguage = language.rawValue
                    } label: {
                        HStack {
                            Text(LocalizedStringKey(language.title))
                                .font(.system(size: 16, weight: .medium))
                            Spacer()
                            if appLanguage == language.rawValue {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(ProfileStyle.lime)
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.vertical, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if language != AppLanguage.allCases.last {
                        divider
                    }
                }
            }
        }
    }

    private var privacyContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Button {
                    showsPrivacy = false
                } label: {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 20))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Volver a ajustes")
                Text("Privacidad y bloqueos")
                    .font(.system(size: 18, weight: .bold))
            }
            .foregroundStyle(.white)

            Text("USUARIOS BLOQUEADOS · \(viewModel.blockedUsers.count)")
                .font(.system(size: 11, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(ProfileStyle.secondary)

            if viewModel.isLoading {
                ProgressView("Cargando bloqueados…")
                    .font(.system(size: 13))
                    .frame(maxWidth: .infinity)
            }

            if let message = viewModel.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(AppLanguage.localized(message))
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.secondary)
                    Button("Reintentar") {
                        loadRetryVersion += 1
                    }
                    .tint(ProfileStyle.lime)
                    .disabled(viewModel.isLoading || viewModel.unblockingUserID != nil)
                }
            }

            if viewModel.blockedUsers.isEmpty && !viewModel.isLoading && viewModel.errorMessage == nil {
                Text("No tienes ningún usuario bloqueado.")
                    .font(.system(size: 13))
                    .foregroundStyle(ProfileStyle.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(18)
                    .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 14))
            }

            VStack(spacing: 12) {
                ForEach(viewModel.blockedUsers) { user in
                    blockedUserRow(user)
                }
            }

            divider.padding(.top, 8)
            Button {
                deletionPassword = ""
                showsDeleteConfirmation = true
            } label: {
                HStack(spacing: 8) {
                    if isDeleting {
                        ProgressView().tint(ProfileStyle.color(0xE5484D))
                    } else {
                        Image(systemName: "trash")
                            .font(.system(size: 18))
                    }
                    Text(isDeleting ? "Eliminando cuenta…" : "Eliminar cuenta permanentemente")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(ProfileStyle.color(0xE5484D))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(ProfileStyle.color(0x2A1416), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.unblockingUserID != nil || userToUnblock != nil)

            if let message = viewModel.accountDeletionErrorMessage {
                Text(AppLanguage.localized(message))
                    .font(.system(size: 13))
                    .foregroundStyle(ProfileStyle.color(0xE5484D))
            }
        }
    }

    private func blockedUserRow(_ user: UserProfile) -> some View {
        HStack(spacing: 12) {
            UserAvatarView(
                userID: user.id,
                username: user.username,
                photoURL: user.photoURL,
                size: 36
            )
            Text("@\(user.username)")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button {
                userToUnblock = user
            } label: {
                HStack(spacing: 6) {
                    if viewModel.unblockingUserID == user.id {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "lock.open")
                            .foregroundStyle(ProfileStyle.lime)
                    }
                    Text("Desbloquear")
                        .foregroundStyle(.white)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .overlay(Capsule().stroke(ProfileStyle.secondary.opacity(0.6), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .disabled(viewModel.isLoading || viewModel.unblockingUserID != nil || userToUnblock != nil)
            .accessibilityLabel("Desbloquear a @\(user.username)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 14))
    }

    private var divider: some View {
        Rectangle().fill(ProfileStyle.divider).frame(height: 0.8)
    }

    private func settingsRow(
        _ title: LocalizedStringKey,
        icon: String,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isDestructive ? ProfileStyle.color(0xE5484D) : .white)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else {
            showsNotificationSettingsError = true
            return
        }
        openURL(url) { opened in
            if !opened { showsNotificationSettingsError = true }
        }
    }
}
