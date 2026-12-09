import Foundation
import SwiftUI

private enum CommentStyle {
    static let lime = Color(red: 212.0 / 255, green: 1, blue: 0)
    static let background = Color(red: 0.055, green: 0.055, blue: 0.06)
}

struct FeedCommentPreviewButton: View {
    let action: () -> Void
    @State private var viewModel: CapriceCommentsViewModel
    private let capriceID: String

    init(capriceID: String, action: @escaping () -> Void) {
        self.capriceID = capriceID
        self.action = action
#if DEBUG
        if AccessibilityAuditScenario.requested != nil {
            _viewModel = State(initialValue: makeAccessibilityAuditCommentsViewModel(capriceID: capriceID))
        } else {
            _viewModel = State(initialValue: CapriceComposition.makeCommentsViewModel(capriceID: capriceID))
        }
#else
        _viewModel = State(initialValue: CapriceComposition.makeCommentsViewModel(capriceID: capriceID))
#endif
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)

                if let comment = viewModel.comments.first {
                    HStack(alignment: .top, spacing: 9) {
                        commentAvatar(comment, size: 25)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("@\(comment.username)")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                            Text(comment.text)
                                .font(.caption)
                                .foregroundStyle(Color.white.opacity(0.72))
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Image(systemName: "bubble.left")
                            .foregroundStyle(Color.white.opacity(0.68))
                            .accessibilityHidden(true)
                    }
                }

                Text("Ver comentarios")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CommentStyle.lime)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ver comentarios")
        .task(id: capriceID) {
            await viewModel.observe(limit: 1)
        }
    }
}

struct FeedCommentsPreviewSheet: View {
    let caprice: Caprice
    let authorUsername: String
    @State private var viewModel: CapriceCommentsViewModel
    @State private var draftComment = ""
    @State private var selectedCommenter: CapriceComment?
    @FocusState private var isCommentFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(item: CapriceFeedItem) {
        self.init(caprice: item.caprice, authorUsername: item.author.username)
    }

    init(caprice: Caprice, authorUsername: String) {
        self.caprice = caprice
        self.authorUsername = authorUsername
#if DEBUG
        if AccessibilityAuditScenario.requested != nil {
            _viewModel = State(initialValue: makeAccessibilityAuditCommentsViewModel(capriceID: caprice.id))
        } else {
            _viewModel = State(initialValue: CapriceComposition.makeCommentsViewModel(capriceID: caprice.id))
        }
#else
        _viewModel = State(initialValue: CapriceComposition.makeCommentsViewModel(capriceID: caprice.id))
#endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.28))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 14)

            HStack {
                Text("Comentarios")
                    .font(.headline.bold())
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar comentarios")
            }
            .padding(.bottom, 12)

            HStack(spacing: 10) {
                if caprice.hasImage {
                    CapriceImageView(
                        capriceID: caprice.id,
                        imageURL: caprice.imageURL,
                        contentMode: .fill
                    )
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                } else {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .foregroundStyle(CommentStyle.lime)
                        .frame(width: 46, height: 46)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(authorUsername == "Tú" ? "Tu capricho" : "@\(authorUsername)")
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text(caprice.question)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(11)
            .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))

            if let errorMessage = viewModel.loadErrorMessage {
                HStack {
                    Text(AppLanguage.localized(errorMessage))
                        .font(.caption)
                        .foregroundStyle(.red)
                    Spacer()
                    Button("Reintentar") {
                        Task { await viewModel.observe(limit: nil) }
                    }
                    .font(.caption.bold())
                }
                .padding(.vertical, 8)
            }

            if let errorMessage = viewModel.sendErrorMessage {
                Text(AppLanguage.localized(errorMessage))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.vertical, 8)
            }

            if let errorMessage = viewModel.deleteErrorMessage {
                Text(AppLanguage.localized(errorMessage))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.vertical, 8)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if viewModel.comments.isEmpty, viewModel.loadErrorMessage == nil {
                        Text("Todavía no hay comentarios.")
                            .font(.subheadline)
                            .foregroundStyle(Color.white.opacity(0.6))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                    ForEach(Array(viewModel.comments.reversed())) { comment in
                        commentRow(comment)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 18)
        .background(CommentStyle.background)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 10) {
                TextField("Añade un comentario…", text: $draftComment, axis: .vertical)
                    .lineLimit(1...3)
                    .focused($isCommentFocused)
                    .font(.subheadline)
                    .tint(CommentStyle.lime)
                    .padding(.horizontal, 15)
                    .frame(minHeight: 44)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    .onChange(of: draftComment) { _, value in
                        if value.count > PostCapriceCommentUseCase.maximumLength {
                            draftComment = String(value.prefix(PostCapriceCommentUseCase.maximumLength))
                        }
                    }

                Button {
                    let text = draftComment
                    Task {
                        if await viewModel.send(text) {
                            draftComment = ""
                            isCommentFocused = false
                        }
                    }
                } label: {
                    if viewModel.isSending {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 16, weight: .semibold))
                    }
                }
                .foregroundStyle(.black)
                .frame(width: 44, height: 44)
                .background(CommentStyle.lime, in: Circle())
                .disabled(draftComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isSending)
                .accessibilityLabel("Enviar comentario")
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(CommentStyle.background)
        }
        .preferredColorScheme(.dark)
        .task(id: caprice.id) {
            await viewModel.observe(limit: nil)
        }
        .sheet(item: $selectedCommenter) { comment in
            CommenterProfileSheet(comment: comment)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(ProfileStyle.background)
        }
    }

    private func commentRow(_ comment: CapriceComment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                selectedCommenter = comment
            } label: {
                commentAvatar(comment, size: 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Abrir perfil de @\(comment.username)")
            .accessibilityHint("Muestra el perfil de quien escribió el comentario")

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("@\(comment.username)")
                        .font(.caption.bold())
                    Text(RelativeDateTimeFormatter().localizedString(for: comment.createdAt, relativeTo: .now))
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.52))
                }
                Text(comment.text)
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if viewModel.canDelete(comment) {
                Button(role: .destructive) {
                    Task { await viewModel.delete(comment) }
                } label: {
                    if viewModel.deletingCommentIDs.contains(comment.id) {
                        ProgressView().tint(.red)
                    } else {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .disabled(viewModel.deletingCommentIDs.contains(comment.id))
                .accessibilityLabel("Eliminar comentario")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 13)
    }
}

private func commentAvatar(_ comment: CapriceComment, size: CGFloat) -> some View {
    UserAvatarView(
        userID: comment.userID,
        username: comment.username,
        photoURL: "",
        size: size
    )
}

private struct CommenterProfileSheet: View {
    let comment: CapriceComment

    @Environment(FriendRequestsViewModel.self) private var friendships: FriendRequestsViewModel?
    @State private var profile: UserProfile?
    @State private var isLoading = true

    private var isFriend: Bool {
        friendships?.friends.contains { $0.id == comment.userID } == true
    }

    private var fallbackProfile: UserProfile {
        UserProfile(
            id: comment.userID,
            username: comment.username,
            createdAt: .distantPast
        )
    }

    var body: some View {
        Group {
            if isFriend {
                FriendProfileView(userID: comment.userID)
                    .id(comment.userID)
            } else if let profile {
                GeneralAuthorProfileSheet(profile: profile)
                    .id(profile.id)
            } else if isLoading {
                ProgressView("Cargando perfil…")
                    .tint(ProfileStyle.lime)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ProfileStyle.background.ignoresSafeArea())
            } else {
                GeneralAuthorProfileSheet(profile: fallbackProfile)
                    .id(fallbackProfile.id)
            }
        }
        .task(id: comment.userID) {
            guard !isFriend else { return }
            isLoading = true
            defer { isLoading = false }

            do {
                profile = try await GetUserProfileUseCase(
                    repository: UserProfileComposition.cachedProfileRepository
                ).execute(userID: comment.userID)
            } catch {
                profile = nil
            }
        }
    }
}
