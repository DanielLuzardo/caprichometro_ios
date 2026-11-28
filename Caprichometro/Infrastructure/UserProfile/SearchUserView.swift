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
    @State private var selectedFriendID: String?
    @State private var showsInviteSheet = false

    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel

    var body: some View {
        List {
            Section {
                searchBar

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }

                if viewModel.hasSearched {
                    if let result = viewModel.result {
                        searchResult(result)
                    } else {
                        Text("No encontramos ese usuario.")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if viewModel.currentUsername != nil {
                Section {
                    Button {
                        showsInviteSheet = true
                    } label: {
                        Label("Invitar a un amigo", systemImage: "person.badge.plus")
                            .foregroundStyle(Color(red: 0.79, green: 0.96, blue: 0.40))
                    }
                }
            }

            Section {
                if let errorMessage = friendRequestsViewModel.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }

                if friendRequestsViewModel.isLoading,
                   friendRequestsViewModel.requests.isEmpty {
                    ProgressView("Cargando solicitudes…")
                } else if friendRequestsViewModel.requests.isEmpty {
                    Text("No tienes solicitudes pendientes.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(friendRequestsViewModel.requests) { request in
                        friendRequestRow(request)
                    }
                }
            } header: {
                HStack {
                    Text("Solicitudes")

                    Spacer()

                    if !friendRequestsViewModel.requests.isEmpty {
                        NavigationLink("Ver todas") {
                            FriendRequestsView(
                                viewModel: friendRequestsViewModel
                            )
                        }
                    }
                }
            }

            Section("Amigos") {
                if friendRequestsViewModel.isLoading,
                   friendRequestsViewModel.friends.isEmpty {
                    ProgressView("Cargando amigos…")
                } else if friendRequestsViewModel.friends.isEmpty {
                    Text("Tus amigos aparecerán aquí.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(friendRequestsViewModel.friends) { friend in
                        HStack(spacing: 12) {
                            Button {
                                selectedFriendID = friend.id
                            } label: {
                                HStack(spacing: 12) {
                                    Text(String(friend.username.prefix(1)).uppercased())
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(ProfileStyle.color(0x1A1A1A))
                                        .frame(width: 44, height: 44)
                                        .background(ProfileStyle.avatarColor(for: friend.username), in: Circle())
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(friend.username.prefix(1).uppercased() + friend.username.dropFirst())
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundStyle(.white)
                                        Text("@\(friend.username)")
                                            .font(.system(size: 13))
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
                                } else {
                                    Image(systemName: "ellipsis.circle")
                                }
                            }
                            .disabled(friendRequestsViewModel.isProcessingFriendship)
                            .accessibilityLabel("Opciones de @\(friend.username)")
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("Amigos")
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
        .sheet(isPresented: $showsInviteSheet) {
            if let username = viewModel.currentUsername {
                InviteFriendSheet(username: username)
            }
        }
        .task {
            await viewModel.loadCurrentUsername()
        }
        .onChange(of: friendRequestsViewModel.friends.map { $0.id }) { _, friendIDs in
            if let selectedFriendID, !friendIDs.contains(selectedFriendID) {
                self.selectedFriendID = nil
            }
        }
        .refreshable {
            friendRequestsViewModel.restartObserving()
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            Text("@")
                .foregroundStyle(.secondary)

            TextField("Agrega o busca amigos", text: $viewModel.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)
                .submitLabel(.search)
                .onSubmit {
                    Task {
                        await viewModel.search()
                    }
                }

            if viewModel.isSearching {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button {
                    Task {
                        await viewModel.search()
                    }
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title3)
                }
                .disabled(!viewModel.canSearch)
                .accessibilityLabel("Buscar usuario")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.09), in: Capsule())
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 12, trailing: 0))
    }

    @ViewBuilder
    private func searchResult(_ result: UserProfile) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("@\(result.username)")
                    .font(.headline)

                if let message = viewModel.friendRequestMessage {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(
                            viewModel.friendRequestMessageIsError
                                ? Color.red
                                : Color.green
                        )
                }
            }

            Spacer()

            if viewModel.isCurrentUserResult {
                Text("Tú")
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    Task {
                        await viewModel.sendFriendRequest()
                    }
                } label: {
                    if viewModel.isSendingFriendRequest {
                        ProgressView()
                    } else if viewModel.isFriendRequestBlocked {
                        Label("No disponible", systemImage: "hand.raised")
                    } else if viewModel.hasSentFriendRequest {
                        Label("Enviada", systemImage: "checkmark")
                    } else if viewModel.requestAlreadyExists {
                        Label("Existente", systemImage: "person.2")
                    } else {
                        Text("Añadir")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!viewModel.canSendFriendRequest)
            }
        }
        .padding(.vertical, 4)
    }

    private func friendRequestRow(
        _ request: IncomingFriendRequest
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 4) {
                    Text("@\(request.sender.username)")
                        .font(.headline)

                    Text("Quiere ser tu amigo.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Button("Aceptar") {
                    Task {
                        await friendRequestsViewModel.respond(
                            to: request,
                            with: .accept
                        )
                    }
                }
                .buttonStyle(.borderedProminent)

                Button("Rechazar", role: .destructive) {
                    Task {
                        if await friendRequestsViewModel.respond(
                            to: request,
                            with: .decline
                        ) {
                            viewModel.resetFriendRequestState(for: request.sender.id)
                        }
                    }
                }
                .buttonStyle(.bordered)
            }
            .disabled(friendRequestsViewModel.isProcessingFriendship)
        }
        .padding(.vertical, 6)
    }
}

private struct InviteFriendSheet: View {
    let username: String

    @Environment(\.dismiss) private var dismiss
    @State private var didCopyLink = false

    private var webURL: String {
        InviteDeepLink.buildWebURL(username: username)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                VStack(spacing: 12) {
                    Image(systemName: "ticket.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(Color(red: 0.79, green: 0.96, blue: 0.40))
                        .padding(16)
                        .background(Color.white.opacity(0.08), in: Circle())

                    Text("Invita a tus amigos")
                        .font(.title2.bold())

                    Text("Comparte tu enlace para que te encuentren y te envíen una solicitud.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Text("@\(username)")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.79, green: 0.96, blue: 0.40))
                }
                .padding(.top, 16)

                HStack(spacing: 10) {
                    Text(webURL)
                        .font(.footnote)
                        .foregroundStyle(Color(red: 0.79, green: 0.96, blue: 0.40))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        UIPasteboard.general.string = webURL
                        didCopyLink = true
                    } label: {
                        Image(systemName: didCopyLink ? "checkmark" : "doc.on.doc")
                    }
                    .accessibilityLabel(didCopyLink ? "Enlace copiado" : "Copiar enlace")
                }
                .padding(14)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))

                ShareLink(item: InviteDeepLink.buildShareMessage(username: username)) {
                    Label("Compartir invitación", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.79, green: 0.96, blue: 0.40))
                .foregroundStyle(.black)

                Spacer(minLength: 0)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
