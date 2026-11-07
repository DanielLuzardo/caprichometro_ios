import SwiftUI

private enum ProfileStyle {
    static let background = Color(white: 0.05)
    static let lime = Color(red: 0.83, green: 1, blue: 0.36)
    static let avatar = Color(red: 0.72, green: 0.78, blue: 0.99)
}

struct ProfileView: View {
    let viewModel: ProfileViewModel
    @State private var showsSettings = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if viewModel.isLoading && viewModel.profile == nil {
                    ProgressView("Cargando perfil…")
                        .padding(.top, 48)
                }

                if let profile = viewModel.profile {
                    VStack(spacing: 20) {
                        Text(String(profile.username.prefix(1)).uppercased())
                            .font(.system(size: 38, weight: .bold))
                            .foregroundStyle(Color(white: 0.1))
                            .frame(width: 104, height: 104)
                            .background(ProfileStyle.avatar, in: Circle())
                            .accessibilityHidden(true)

                        Text("@\(profile.username)")
                            .font(.title2.weight(.bold))
                            .textSelection(.enabled)
                    }
                    .padding(.top, 32)
                }

                if let message = viewModel.errorMessage {
                    VStack(spacing: 12) {
                        Text(message)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Reintentar") {
                            Task { await viewModel.load() }
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(.black)
                        .disabled(viewModel.isLoading)
                    }
                    .padding(.top, 24)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .background(ProfileStyle.background.ignoresSafeArea())
        .navigationTitle("Perfil")
        .tint(ProfileStyle.lime)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Ajustes del perfil")
                .disabled(viewModel.profile == nil)
            }
        }
        .sheet(isPresented: $showsSettings) {
            if let profile = viewModel.profile {
                NavigationStack {
                    Form {
                        Section("Tu cuenta") {
                            LabeledContent("Usuario", value: "@\(profile.username)")
                            LabeledContent("Miembro desde") {
                                Text(profile.createdAt, format: .dateTime.day().month(.wide).year())
                                    .multilineTextAlignment(.trailing)
                            }
                        }
                    }
                    .navigationTitle("Ajustes")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Listo") { showsSettings = false }
                        }
                    }
                    .tint(ProfileStyle.lime)
                    .preferredColorScheme(.dark)
                }
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
        }
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load()
        }
    }
}

@MainActor
private final class PreviewProfileRepository: UserProfileRepository {
    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findByUsername(_ username: String) async throws -> UserProfile? { nil }
    func save(_ profile: UserProfile) async throws {}
    func findByID(_ userID: String) async throws -> UserProfile? {
        UserProfile(
            id: userID,
            username: "dani",
            createdAt: Date(timeIntervalSince1970: 1_792_800_000)
        )
    }
}

#Preview {
    NavigationStack {
        ProfileView(
            viewModel: ProfileViewModel(
                getUserProfileUseCase: GetUserProfileUseCase(repository: PreviewProfileRepository()),
                currentUserIDProvider: { "preview-user" }
            )
        )
    }
    .preferredColorScheme(.dark)
}
