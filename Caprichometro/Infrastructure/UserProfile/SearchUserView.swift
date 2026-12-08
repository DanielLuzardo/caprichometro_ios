//
//  SearchUserView.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import SwiftUI
import UIKit

struct SearchUserView: View {
    @Bindable var viewModel: SearchUserViewModel
    var onOpenOwnProfile: (() -> Void)? = nil
    @State private var selectedFriendID: String?
    @State private var invitationViewModel = UserProfileComposition.makeFriendInvitationViewModel()

    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                introduction
                searchSection
                requestsSection
                friendsSection
                invitationCard
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(ProfileStyle.background.ignoresSafeArea())
        .navigationTitle("Tu gente")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
        .navigationDestination(item: $selectedFriendID) { userID in
            FriendProfileView(
                userID: userID,
                onFriendRemoved: { viewModel.resetFriendRequestState(for: userID) },
                onUserBlocked: { viewModel.markUserBlocked(userID) }
            )
            .id(userID)
        }
        .onChange(of: friendRequestsViewModel.friends.map(\.id)) { _, friendIDs in
            if let selectedFriendID, !friendIDs.contains(selectedFriendID) {
                self.selectedFriendID = nil
            }
        }
        .refreshable {
            friendRequestsViewModel.restartObserving()
        }
        .sheet(item: $invitationViewModel.share) { invitation in
            InviteFriendSheet(invitation: invitation) {
                if let onOpenOwnProfile {
                    onOpenOwnProfile()
                } else {
                    dismiss()
                }
            }
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Mejor con los tuyos")
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(.white)

            Text("Solo los amigos que aceptes podrán ver tus dudas.")
                .font(.subheadline)
                .foregroundStyle(ProfileStyle.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            searchBar

            if let errorMessage = viewModel.errorMessage {
                messageCard(errorMessage, isError: true)
            }

            if viewModel.isLoadingSuggestions {
                HStack(spacing: 9) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(ProfileStyle.lime)
                    Text("Buscando usuarios…")
                        .font(.caption)
                        .foregroundStyle(ProfileStyle.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            } else if let suggestionsErrorMessage = viewModel.suggestionsErrorMessage {
                messageCard(suggestionsErrorMessage, isError: true)
            } else if !viewModel.usernameSuggestions.isEmpty {
                usernameSuggestions
            } else if viewModel.hasLoadedSuggestions {
                emptyCard(
                    icon: "person.crop.circle.badge.questionmark",
                    title: "Sin coincidencias",
                    message: "No hay usuarios que empiecen por @\(UsernameRules.normalize(viewModel.username))."
                )
            }

            if viewModel.hasSearched {
                if let result = viewModel.result {
                    searchResult(result)
                } else {
                    emptyCard(
                        icon: "person.crop.circle.badge.questionmark",
                        title: "No encontramos ese usuario",
                        message: "Comprueba el @nombre y vuelve a intentarlo."
                    )
                }
            }
        }
        .task(id: viewModel.username) {
            await viewModel.loadUsernameSuggestions(for: viewModel.username)
        }
    }

    private var requestsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Solicitudes", count: friendRequestsViewModel.requests.count)

            if let errorMessage = friendRequestsViewModel.errorMessage {
                messageCard(errorMessage, isError: true)
            }

            if friendRequestsViewModel.isLoading,
               friendRequestsViewModel.requests.isEmpty {
                loadingCard("Cargando solicitudes…")
            } else if friendRequestsViewModel.requests.isEmpty {
                emptyCard(
                    icon: "person.2",
                    title: "Todo al día",
                    message: "Cuando alguien te envíe una solicitud, aparecerá aquí."
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(friendRequestsViewModel.requests) { request in
                        friendRequestRow(request)
                    }
                }
            }
        }
    }

    private var friendsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Mis amigos", count: friendRequestsViewModel.friends.count)

            if friendRequestsViewModel.isLoading,
               friendRequestsViewModel.friends.isEmpty {
                loadingCard("Cargando amigos…")
            } else if friendRequestsViewModel.friends.isEmpty {
                emptyCard(
                    icon: "person.3",
                    title: "Tu círculo empieza aquí",
                    message: "Busca un usuario arriba para enviarle una solicitud."
                )
            } else {
                VStack(spacing: 2) {
                    ForEach(friendRequestsViewModel.friends) { friend in
                        friendRow(friend)
                    }
                }
                .padding(.horizontal, 14)
                .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(ProfileStyle.divider, lineWidth: 1)
                }
            }
        }
    }

    private var invitationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await invitationViewModel.prepareInvitation() }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(ProfileStyle.lime)
                        .frame(width: 46, height: 46)
                        .background(ProfileStyle.lime.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Invita a un amigo")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        Text("Comparte tu enlace para que te encuentre.")
                            .font(.caption)
                            .foregroundStyle(ProfileStyle.secondary)
                            .multilineTextAlignment(.leading)
                    }

                    Spacer(minLength: 4)

                    if invitationViewModel.isProcessing {
                        ProgressView()
                            .tint(ProfileStyle.lime)
                    } else {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(ProfileStyle.lime)
                    }
                }
                .padding(15)
                .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(ProfileStyle.divider, lineWidth: 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .disabled(invitationViewModel.isProcessing)
            .accessibilityHint("Abre la hoja para compartir tu enlace de invitación")

            if let errorMessage = invitationViewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(ProfileStyle.secondary)

            Text("@")
                .foregroundStyle(ProfileStyle.secondary)

            TextField("Buscar por nombre de usuario", text: $viewModel.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)
                .submitLabel(.search)
                .onSubmit {
                    search()
                }

            if viewModel.isSearching {
                ProgressView()
                    .controlSize(.small)
                    .tint(ProfileStyle.lime)
            } else {
                Button(action: search) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 34, height: 34)
                        .background(ProfileStyle.lime, in: Circle())
                }
                .disabled(!viewModel.canSearch)
                .opacity(viewModel.canSearch ? 1 : 0.45)
                .accessibilityLabel("Buscar usuario")
            }
        }
        .padding(.leading, 15)
        .padding(.trailing, 9)
        .frame(minHeight: 54)
        .background(ProfileStyle.surface, in: Capsule())
        .overlay {
            Capsule().strokeBorder(ProfileStyle.divider, lineWidth: 1)
        }
    }

    private var usernameSuggestions: some View {
        let suggestions = viewModel.usernameSuggestions

        return VStack(spacing: 0) {
            ForEach(suggestions, id: \.self) { username in
                Button {
                    Task { await viewModel.selectUsernameSuggestion(username) }
                } label: {
                    HStack(spacing: 11) {
                        avatar(username: username, size: 38)

                        Text("@\(username)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)

                        Spacer()

                        Image(systemName: "arrow.up.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ProfileStyle.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Buscar a @\(username)")
            }
        }
        .padding(.vertical, 4)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(ProfileStyle.divider, lineWidth: 1)
        }
    }

    private func search() {
        Task { await viewModel.search() }
    }

    private func sectionHeading(_ title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(.white)

            Text("\(count)")
                .font(.caption.bold())
                .monospacedDigit()
                .foregroundStyle(ProfileStyle.lime)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(ProfileStyle.lime.opacity(0.12), in: Capsule())

            Spacer()
        }
        .accessibilityElement(children: .combine)
    }

    private func searchResult(_ result: UserProfile) -> some View {
        HStack(spacing: 12) {
            UserAvatarView(userID: result.id, username: result.username, photoURL: result.photoURL, size: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text("@\(result.username)")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)

                if let message = viewModel.friendRequestMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(viewModel.friendRequestMessageIsError ? .red : ProfileStyle.lime)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(viewModel.isCurrentUserResult ? "Este es tu perfil" : "Usuario encontrado")
                        .font(.caption)
                        .foregroundStyle(ProfileStyle.secondary)
                }
            }

            Spacer(minLength: 4)

            if viewModel.isCurrentUserResult {
                Text("Tú")
                    .font(.caption.bold())
                    .foregroundStyle(ProfileStyle.secondary)
            } else if viewModel.isSendingFriendRequest {
                ProgressView()
                    .tint(ProfileStyle.lime)
                    .frame(width: 36, height: 36)
            } else if let status = relationshipStatus(for: result) {
                statusPill(status.title, icon: status.icon)
            } else {
                Button {
                    Task { await viewModel.sendFriendRequest() }
                } label: {
                    Text("Añadir")
                        .font(.caption.bold())
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(ProfileStyle.lime, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canSendFriendRequest)
            }
        }
        .padding(14)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(ProfileStyle.divider, lineWidth: 1)
        }
    }

    private func relationshipStatus(
        for user: UserProfile
    ) -> (title: String, icon: String)? {
        if viewModel.isFriendRequestBlocked
            || friendRequestsViewModel.blockedUserIDs.contains(user.id) {
            return ("Bloqueado", "hand.raised")
        }
        if friendRequestsViewModel.friends.contains(where: { $0.id == user.id }) {
            return ("Amigos", "person.2.fill")
        }
        if friendRequestsViewModel.requests.contains(where: { $0.sender.id == user.id }) {
            return ("Recibida", "arrow.down.left")
        }
        if viewModel.hasSentFriendRequest
            || friendRequestsViewModel.sentFriendRequestUserIDs.contains(user.id) {
            return ("Enviada", "checkmark")
        }
        if viewModel.requestAlreadyExists {
            return ("Existente", "person.2")
        }
        return nil
    }

    private func friendRequestRow(_ request: IncomingFriendRequest) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 11) {
                UserAvatarView(userID: request.sender.id, username: request.sender.username, photoURL: request.sender.photoURL, size: 46)

                VStack(alignment: .leading, spacing: 3) {
                    Text("@\(request.sender.username)")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text("Quiere conectar contigo")
                        .font(.caption)
                        .foregroundStyle(ProfileStyle.secondary)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: 9) {
                Button {
                    Task {
                        await friendRequestsViewModel.respond(to: request, with: .accept)
                    }
                } label: {
                    Label("Aceptar", systemImage: "checkmark")
                        .font(.caption.bold())
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(ProfileStyle.lime, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        if await friendRequestsViewModel.respond(to: request, with: .decline) {
                            viewModel.resetFriendRequestState(for: request.sender.id)
                        }
                    }
                } label: {
                    Text("Rechazar")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(ProfileStyle.divider, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .disabled(friendRequestsViewModel.isProcessingFriendship)
        }
        .padding(14)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(ProfileStyle.divider, lineWidth: 1)
        }
    }

    private func friendRow(_ friend: UserProfile) -> some View {
        HStack(spacing: 11) {
            Button {
                selectedFriendID = friend.id
            } label: {
                HStack(spacing: 11) {
                    UserAvatarView(userID: friend.id, username: friend.username, photoURL: friend.photoURL, size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(friend.username.prefix(1).uppercased() + friend.username.dropFirst())
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        Text("@\(friend.username)")
                            .font(.caption)
                            .foregroundStyle(ProfileStyle.secondary)
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ver perfil de @\(friend.username)")

            Menu {
                Button("Ver perfil", systemImage: "person.crop.circle") {
                    selectedFriendID = friend.id
                }
                Button("Eliminar amigo", systemImage: "person.badge.minus", role: .destructive) {
                    Task {
                        if await friendRequestsViewModel.removeFriend(friend) {
                            viewModel.resetFriendRequestState(for: friend.id)
                        }
                    }
                }
                Button("Bloquear", systemImage: "hand.raised", role: .destructive) {
                    Task {
                        if await friendRequestsViewModel.blockUser(friend) {
                            viewModel.markUserBlocked(friend.id)
                        }
                    }
                }
            } label: {
                if friendRequestsViewModel.removingFriendID == friend.id
                    || friendRequestsViewModel.blockingUserID == friend.id {
                    ProgressView()
                        .frame(width: 36, height: 36)
                } else {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(ProfileStyle.secondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
            }
            .disabled(friendRequestsViewModel.isProcessingFriendship)
            .accessibilityLabel("Opciones de @\(friend.username)")
        }
        .padding(.vertical, 10)
    }

    private func emptyCard(icon: String, title: String, message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(ProfileStyle.lime)
                .frame(width: 40, height: 40)
                .background(ProfileStyle.lime.opacity(0.1), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(ProfileStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(ProfileStyle.divider, lineWidth: 1)
        }
    }

    private func avatar(username: String, size: CGFloat) -> some View {
        Text(String(username.prefix(1)).uppercased())
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(ProfileStyle.color(0x1A1A1A))
            .frame(width: size, height: size)
            .background(ProfileStyle.avatarColor(for: username), in: Circle())
            .accessibilityHidden(true)
    }

    private func loadingCard(_ title: String) -> some View {
        HStack(spacing: 10) {
            ProgressView().tint(ProfileStyle.lime)
            Text(title)
                .font(.caption)
                .foregroundStyle(ProfileStyle.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func messageCard(_ message: String, isError: Bool) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(isError ? .red : ProfileStyle.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func statusPill(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.caption.bold())
            .foregroundStyle(ProfileStyle.secondary)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(ProfileStyle.divider, in: Capsule())
    }
}

private struct InviteFriendSheet: View {
    let invitation: FriendInvitationShare
    let onOpenOwnProfile: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var didCopyLink = false
    @State private var showsShareSheet = false

    private let surface = Color(red: 28 / 255, green: 30 / 255, blue: 24 / 255)

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(spacing: 14) {
                    Text("PASE DE CÍRCULO PRIVADO")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(ProfileStyle.lime)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(ProfileStyle.lime.opacity(0.14), in: Capsule())

                    Button {
                        dismiss()
                        onOpenOwnProfile()
                    } label: {
                        UserAvatarView(
                            userID: invitation.userID,
                            username: invitation.username,
                            photoURL: invitation.photoURL,
                            size: 48
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Abrir mi perfil")

                    Text("@\(invitation.username)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)

                    Text("Abre el enlace para encontrarme y enviarme una solicitud de amistad.")
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.secondary)
                        .multilineTextAlignment(.center)

                    Button(action: copyLink) {
                        HStack(spacing: 8) {
                            Text(invitation.url.absoluteString)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: didCopyLink ? "checkmark" : "doc.on.doc")
                                .accessibilityHidden(true)
                        }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ProfileStyle.lime)
                        .padding(14)
                        .frame(minHeight: 48)
                        .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(didCopyLink ? "Enlace copiado" : "Copiar enlace de invitación")
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(surface, in: RoundedRectangle(cornerRadius: 22))
                .overlay {
                    RoundedRectangle(cornerRadius: 22)
                        .strokeBorder(ProfileStyle.lime.opacity(0.35), lineWidth: 1)
                }

                Button {
                    showsShareSheet = true
                } label: {
                    Label("Compartir invitación", systemImage: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.black)
                .background(ProfileStyle.lime, in: RoundedRectangle(cornerRadius: 16))
                .padding(.top, 8)

                Button(action: copyLink) {
                    Label(didCopyLink ? "Enlace copiado" : "Copiar enlace", systemImage: didCopyLink ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 32)
        }
        .background(Color(red: 20 / 255, green: 20 / 255, blue: 22 / 255))
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showsShareSheet) {
            FriendInvitationShareSheet(share: invitation)
        }
    }

    private func copyLink() {
        UIPasteboard.general.string = invitation.url.absoluteString
        didCopyLink = true
    }
}
