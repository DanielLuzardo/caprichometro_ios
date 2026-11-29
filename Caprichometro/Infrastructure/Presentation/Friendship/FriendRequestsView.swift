//
//  FriendRequestsView.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//


import SwiftUI

struct FriendRequestsView: View {
    @Bindable var viewModel: FriendRequestsViewModel

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Text(AppLanguage.localized(errorMessage))
                    .foregroundStyle(.red)
            }

            if viewModel.isLoading && viewModel.requests.isEmpty {
                ProgressView("Cargando solicitudes…")
            } else if viewModel.requests.isEmpty {
                Text("No tienes solicitudes pendientes.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.requests) { request in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            UserAvatarView(
                                userID: request.sender.id,
                                username: request.sender.username,
                                photoURL: request.sender.photoURL,
                                size: 44
                            )
                            Text("@\(request.sender.username)")
                                .font(.headline)
                        }

                        Text("Quiere ser tu amigo.")
                            .foregroundStyle(.secondary)

                        HStack {
                            Button("Aceptar") {
                                Task {
                                    await viewModel.respond(
                                        to: request,
                                        with: .accept
                                    )
                                }
                            }

                            Button("Rechazar", role: .destructive) {
                                Task {
                                    await viewModel.respond(
                                        to: request,
                                        with: .decline
                                    )
                                }
                            }
                        }
                        .disabled(viewModel.isProcessingFriendship)
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .navigationTitle("Solicitudes")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    viewModel.restartObserving()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(viewModel.isProcessingFriendship)
                .accessibilityLabel("Actualizar solicitudes")
            }
        }
        .refreshable {
            viewModel.restartObserving()
        }
    }
}
