//
//  CapriceFeedView.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//


import Foundation
import SwiftUI

struct CapriceFeedView: View {
    let viewModel: CapriceFeedViewModel
    @Environment(FriendRequestsViewModel.self) private var friendships
    @State private var selectedFriendID: String?
    @State private var selectedPoll: PollRoute?

    private struct PollRoute: Hashable {
        let caprice: Caprice
        let authorUsername: String
        let authorPhotoURL: String
    }


    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(errorMessage)
                        .foregroundStyle(.red)

                    Button("Reintentar") {
                        Task {
                            await viewModel.load()
                        }
                    }
                    .disabled(viewModel.isLoading)
                }
            }

            if viewModel.isLoading && viewModel.items.isEmpty {
                ProgressView("Cargando caprichos…")
            } else if viewModel.items.isEmpty
                        && viewModel.errorMessage == nil {
                ContentUnavailableView(
                    "Todavía no hay caprichos",
                    systemImage: "bubble.left.and.bubble.right",
                    description: Text(
                        "Aquí aparecerán los caprichos de tus amigos."
                    )
                )
            }

            ForEach(viewModel.items) { item in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button {
                            selectedFriendID = item.author.id
                        } label: {
                            HStack(spacing: 8) {
                                UserAvatarView(
                                    userID: item.author.id,
                                    username: item.author.username,
                                    photoURL: item.author.photoURL,
                                    size: 36
                                )
                                Text("@\(item.author.username)")
                                    .font(.headline)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ver perfil de @\(item.author.username)")

                        Button {
                            openPoll(item)
                        } label: {
                            Text(item.caprice.type)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        openPoll(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(item.caprice.question)
                                .font(.title3)
                                .fontWeight(.semibold)

                            if !item.caprice.imageURL.isEmpty {
                                CapriceImageView(imageURL: item.caprice.imageURL)
                            }

                            Text("A · \(item.caprice.answer1)")
                            Text("B · \(item.caprice.answer2)")

                            let publicationDate = Date(
                                timeIntervalSince1970:
                                    Double(item.caprice.timestamp) / 1_000
                            )
                            let expirationDate = Date(
                                timeIntervalSince1970:
                                    Double(item.caprice.expirationTimestamp) / 1_000
                            )

                            TimelineView(
                                .periodic(from: publicationDate, by: 60)
                            ) { context in
                                HStack {
                                    Text(
                                        timeAgo(
                                            from: publicationDate,
                                            to: context.date
                                        )
                                    )

                                    Spacer()

                                    Text(
                                        pollStatus(
                                            closingAt: expirationDate,
                                            now: context.date
                                        )
                                    )
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Abrir capricho")
                }
                .foregroundStyle(.primary)
                .padding(.vertical, 8)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Inicio")
        .navigationDestination(item: $selectedFriendID) { userID in
            FriendProfileView(userID: userID)
                .id(userID)
        }
        .navigationDestination(item: $selectedPoll) { route in
            ActivePollView(
                caprice: route.caprice,
                authorUsername: route.authorUsername,
                authorPhotoURL: route.authorPhotoURL
            )
        }
        .onChange(of: friendships.friends.map { $0.id }) { _, friendIDs in
            if let selectedFriendID, !friendIDs.contains(selectedFriendID) {
                self.selectedFriendID = nil
            }
        }
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load()
        }
    }
    private func openPoll(_ item: CapriceFeedItem) {
        selectedPoll = PollRoute(
            caprice: item.caprice,
            authorUsername: item.author.username,
            authorPhotoURL: item.author.photoURL
        )
    }

    private func pollStatus(closingAt date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds > 0 {
            let minutes = Int((seconds / 60).rounded(.up))
            return minutes == 1 ? "Queda 1 min" : "Quedan \(minutes) min"
        }

        let age = timeAgo(from: date, to: now)
        return age == "Ahora" ? "Cerró ahora" : "Cerró hace \(age)"
    }

    private func timeAgo(from date: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))

        if seconds < 60 {
            return "Ahora"
        }

        if seconds < 3_600 {
            return "\(seconds / 60) min"
        }

        if seconds < 86_400 {
            let hours = seconds / 3_600
            return hours == 1 ? "1 hora" : "\(hours) horas"
        }

        let days = seconds / 86_400
        return days == 1 ? "1 día" : "\(days) días"
    }
}
