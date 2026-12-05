import PhotosUI
import SwiftUI
import UIKit

struct ProfileView: View {
    let viewModel: ProfileViewModel
    let settingsViewModel: ProfileSettingsViewModel?
    let searchViewModel: SearchUserViewModel?
    let onSignOut: (() -> Void)?
    let onOpenFriendOptions: (() -> Void)?
    let isFriendActionDisabled: Bool

    @State private var selectedSection = ProfileSection.memories
    @State private var showsBiographyEditor = false
    @State private var editingUserID: String?
    @State private var showsSettings = false
    @State private var showsFriends = false
    @State private var pendingSettingsAction: SettingsAction?
    @State private var resultsRetryRequested = false
    @State private var showsProfilePhotoOptions = false
    @State private var selectedProfilePhoto: PhotosPickerItem?
    @State private var isGalleryPresented = false
    @State private var isCameraPresented = false
    @State private var isRequestingCameraAccess = false
    @State private var capturedProfilePhoto: CapturedProfilePhoto?
    @State private var cameraError: CapriceCameraPicker.AccessError?
    @State private var photoPreparationErrorMessage: String?
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(FriendRequestsViewModel.self) private var friendships: FriendRequestsViewModel?

    private enum ProfileSection { case memories, statistics }

    private struct CapturedProfilePhoto {
        let id = UUID()
        let image: UIImage
    }

    private struct ResultsLoadID: Equatable {
        let profileID: String?
        let closedIDs: [String]
        let isLoadingMemories: Bool
    }

    private func resultsLoadID(at date: Date) -> ResultsLoadID {
        let now = Int64(date.timeIntervalSince1970 * 1_000)
        return ResultsLoadID(
            profileID: viewModel.profile?.id,
            closedIDs: viewModel.caprices.filter { $0.expirationTimestamp <= now }.map(\.id),
            isLoadingMemories: viewModel.isLoadingMemories
        )
    }

    private enum SettingsAction {
        case editProfile
        case friends
        case signOut
    }

    init(
        viewModel: ProfileViewModel,
        settingsViewModel: ProfileSettingsViewModel? = nil,
        searchViewModel: SearchUserViewModel? = nil,
        onSignOut: (() -> Void)? = nil,
        onOpenFriendOptions: (() -> Void)? = nil,
        isFriendActionDisabled: Bool = false
    ) {
        self.viewModel = viewModel
        self.settingsViewModel = settingsViewModel
        self.searchViewModel = searchViewModel
        self.onSignOut = onSignOut
        self.onOpenFriendOptions = onOpenFriendOptions
        self.isFriendActionDisabled = isFriendActionDisabled
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ZStack {
                    HStack {
                        if !viewModel.isOwnProfile || selectedSection == .statistics {
                            Button {
                                if viewModel.isOwnProfile {
                                    selectedSection = .memories
                                } else {
                                    dismiss()
                                }
                            } label: {
                                Image(systemName: "arrow.left")
                                    .font(.system(size: 24))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(viewModel.isOwnProfile ? "Volver a recuerdos" : "Volver")
                            .accessibilityAddTraits(.isButton)
                            .accessibleHitTarget()
                        }

                        Spacer()
                        if viewModel.isOwnProfile {
                            Button {
                                showsSettings = true
                            } label: {
                                Image(systemName: selectedSection == .statistics ? "ellipsis" : "gearshape.fill")
                                    .font(.system(size: 23))
                                    .rotationEffect(selectedSection == .statistics ? .degrees(90) : .zero)
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Ajustes del perfil")
                            .accessibilityAddTraits(.isButton)
                            .accessibleHitTarget()
                            .disabled(settingsViewModel == nil)
                        } else if let onOpenFriendOptions {
                            Button(action: onOpenFriendOptions) {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 23))
                                    .rotationEffect(.degrees(90))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Opciones de amistad")
                            .accessibilityAddTraits(.isButton)
                            .accessibleHitTarget()
                            .disabled(isFriendActionDisabled)
                        } else {
                            Color.clear.frame(width: 44, height: 44)
                        }
                    }

                    if !viewModel.isOwnProfile, let profile = viewModel.profile {
                        Text("@\(profile.username)")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(minHeight: 44)
                .padding(.top, 12)

                if viewModel.isLoading && viewModel.profile == nil {
                    ProgressView("Cargando perfil…")
                        .padding(.vertical, 48)
                }

                if let profile = viewModel.profile {
                    profileHeader(profile)
                }

                if let message = viewModel.errorMessage {
                    VStack(spacing: 12) {
                        Text(AppLanguage.localized(message))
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

                if viewModel.profile != nil {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        VStack(spacing: 16) {
                            profileTabs
                            if selectedSection == .memories {
                                memoriesSection(at: context.date)
                            } else {
                                ProfileStatisticsView(viewModel: viewModel) {
                                    resultsRetryRequested = true
                                }
                            }
                        }
                        .task(id: resultsLoadID(at: context.date)) {
                            await viewModel.loadStatistics(at: context.date)
                        }
                        .task(id: resultsRetryRequested) {
                            guard resultsRetryRequested else { return }
                            defer { resultsRetryRequested = false }
                            await viewModel.loadStatistics(at: Date(), forceRefresh: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .background(ProfileStyle.background.ignoresSafeArea())
        .navigationTitle("")
        .toolbar(.hidden, for: .navigationBar)
        .tint(ProfileStyle.lime)
        .sheet(isPresented: $showsSettings, onDismiss: completeSettingsAction) {
            if viewModel.isOwnProfile, let settingsViewModel {
                ProfileSettingsView(
                    viewModel: settingsViewModel,
                    friendsCount: friendships?.friends.count ?? 0,
                    onEditProfile: {
                        pendingSettingsAction = .editProfile
                        showsSettings = false
                    },
                    canEditProfile: viewModel.profile != nil,
                    onOpenFriends: {
                        pendingSettingsAction = .friends
                        showsSettings = false
                    },
                    onSignOut: {
                        pendingSettingsAction = .signOut
                        showsSettings = false
                    },
                    onUnblock: { userID in
                        searchViewModel?.resetFriendRequestState(for: userID)
                    }
                )
            }
        }
        .photosPicker(
            isPresented: $isGalleryPresented,
            selection: $selectedProfilePhoto,
            matching: .images,
            preferredItemEncoding: .current
        )
        .fullScreenCover(isPresented: $isCameraPresented) {
            CapriceCameraPicker(
                onCapture: { image in
                    selectedProfilePhoto = nil
                    capturedProfilePhoto = CapturedProfilePhoto(image: image)
                    isCameraPresented = false
                },
                onCancel: { isCameraPresented = false }
            )
            .ignoresSafeArea()
        }
        .confirmationDialog("Foto de perfil", isPresented: $showsProfilePhotoOptions, titleVisibility: .visible) {
            Button("Elegir de la galería") {
                selectedProfilePhoto = nil
                isGalleryPresented = true
            }
            Button("Hacer una foto") {
                Task { await openProfileCamera() }
            }
            if let profile = viewModel.profile, !profile.photoURL.isEmpty {
                Button("Eliminar foto", role: .destructive) {
                    Task { await viewModel.saveProfilePhoto(nil) }
                }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .alert(
            "Cámara",
            isPresented: Binding(
                get: { cameraError != nil },
                set: { if !$0 { cameraError = nil } }
            ),
            presenting: cameraError
        ) { error in
            if error == .permissionDenied {
                Button("Abrir Ajustes") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Button("Aceptar", role: .cancel) {}
        } message: { error in
            Text(error.localizedDescription)
        }
        .task(id: capturedProfilePhoto?.id) {
            guard let capturedProfilePhoto else { return }
            await prepareAndSaveProfilePhoto {
                let originalData = try await CapriceImageProcessor.cameraImageData(from: capturedProfilePhoto.image)
                return try await CapriceImageProcessor.compressToWebP(originalData, maxPixelSize: 300)
            }
            if !Task.isCancelled, self.capturedProfilePhoto?.id == capturedProfilePhoto.id {
                self.capturedProfilePhoto = nil
            }
        }
        .task(id: selectedProfilePhoto) {
            guard let selectedProfilePhoto else { return }
            capturedProfilePhoto = nil
            await prepareAndSaveProfilePhoto {
                guard let originalData = try await selectedProfilePhoto.loadTransferable(type: Data.self) else {
                    throw CapriceImageError.invalidImage
                }
                return try await CapriceImageProcessor.compressToWebP(originalData, maxPixelSize: 300)
            }
            if !Task.isCancelled { self.selectedProfilePhoto = nil }
        }
        .fullScreenCover(isPresented: $showsBiographyEditor) {
            ProfileBiographyEditor(
                biography: viewModel.profile?.bio ?? "",
                isSaving: viewModel.isSavingBiography,
                errorMessage: viewModel.biographyErrorMessage
            ) { updatedBiography in
                guard viewModel.isOwnProfile,
                      let editingUserID,
                      viewModel.profile?.id == editingUserID else { return false }
                return await viewModel.saveBiography(updatedBiography)
            }
        }
        .onChange(of: viewModel.profile?.id) { _, _ in
            selectedSection = .memories
            showsBiographyEditor = false
            editingUserID = nil
        }
        .navigationDestination(isPresented: $showsFriends) {
            if let searchViewModel {
                SearchUserView(viewModel: searchViewModel)
                    .toolbar(.visible, for: .navigationBar)
            }
        }
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load()
        }
    }

    private func completeSettingsAction() {
        let action = pendingSettingsAction
        pendingSettingsAction = nil
        switch action {
        case .editProfile:
            editBiography()
        case .friends:
            showsFriends = searchViewModel != nil
        case .signOut:
            onSignOut?()
        case nil:
            break
        }
    }

    private func editBiography() {
        guard viewModel.isOwnProfile, let profile = viewModel.profile else { return }
        editingUserID = profile.id
        viewModel.clearBiographyError()
        showsBiographyEditor = true
    }

    private func profileAvatar(_ profile: UserProfile) -> some View {
        Group {
            if viewModel.isOwnProfile {
                Button {
                    viewModel.clearProfilePhotoError()
                    photoPreparationErrorMessage = nil
                    showsProfilePhotoOptions = true
                } label: {
                    UserAvatarView(userID: profile.id, username: profile.username, photoURL: profile.photoURL, size: 104)
                        .overlay(alignment: .bottomTrailing) {
                            Group {
                                if viewModel.isSavingProfilePhoto || isRequestingCameraAccess {
                                    ProgressView().tint(.black).frame(width: 28, height: 28)
                                        .background(ProfileStyle.lime, in: Circle())
                                } else {
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.black)
                                        .frame(width: 28, height: 28)
                                        .background(ProfileStyle.lime, in: Circle())
                                }
                            }
                            .overlay(Circle().stroke(ProfileStyle.background, lineWidth: 2.5))
                            .offset(x: -2, y: -2)
                        }
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isSavingProfilePhoto || isRequestingCameraAccess)
                .accessibilityLabel(profile.photoURL.isEmpty ? "Añadir foto de perfil" : "Cambiar foto de perfil")
            } else {
                UserAvatarView(userID: profile.id, username: profile.username, photoURL: profile.photoURL, size: 104)
            }
        }
    }

    private func openProfileCamera() async {
        guard !isRequestingCameraAccess, !viewModel.isSavingProfilePhoto else { return }
        isRequestingCameraAccess = true
        defer { isRequestingCameraAccess = false }
        do {
            try await CapriceCameraPicker.requestAccess()
            guard !Task.isCancelled else { return }
            isCameraPresented = true
        } catch let error as CapriceCameraPicker.AccessError {
            cameraError = error
        } catch {
            cameraError = .unavailable
        }
    }

    private func prepareAndSaveProfilePhoto(_ prepare: () async throws -> Data) async {
        photoPreparationErrorMessage = nil
        do {
            let imageData = try await prepare()
            guard !Task.isCancelled else { return }
            _ = await viewModel.saveProfilePhoto(imageData)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            photoPreparationErrorMessage = "No se pudo preparar la foto. Prueba con otra imagen."
        }
    }

    private func profileHeader(_ profile: UserProfile) -> some View {
        VStack(spacing: 0) {
            profileAvatar(profile)

            if let message = viewModel.profilePhotoErrorMessage ?? photoPreparationErrorMessage {
                Text(AppLanguage.localized(message))
                    .font(.system(size: 13))
                    .foregroundStyle(ProfileStyle.color(0xE5484D))
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }

            Text(profile.username.prefix(1).uppercased() + profile.username.dropFirst())
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .padding(.top, 12)

            Text("@\(profile.username)")
                .font(.system(size: 13))
                .foregroundStyle(ProfileStyle.secondary)
                .textSelection(.enabled)
                .padding(.top, 6)

            if !profile.bio.isEmpty {
                Text(profile.bio)
                    .font(.system(size: 13))
                    .foregroundStyle(ProfileStyle.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .padding(.top, 6)
            }

            TimelineView(.periodic(from: .now, by: 60)) { context in
                let hasMemories = !viewModel.caprices.isEmpty
                    || (!viewModel.isLoadingMemories && viewModel.memoriesErrorMessage == nil)
                HStack {
                    let count = viewModel.isOwnProfile
                        ? viewModel.totalCapriceCount
                        : (hasMemories ? viewModel.caprices.count : nil)
                    summaryValue(count.map { String($0) } ?? "—", label: "dudas")
                    summaryValue(
                        viewModel.decisionStatistics.map { "\($0.resolvedCount)" } ?? "—",
                        label: "resueltas"
                    )
                    summaryValue(
                        viewModel.decisionStatistics.flatMap { $0.resolvedCount > 0 ? "\($0.percentage)%" : nil } ?? "—",
                        label: "hice caso"
                    )
                }
                .padding(.horizontal, 12)
                .padding(.top, 22)
                .accessibilityHint("Resumen de los recuerdos cargados")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 18)
    }

    private func summaryValue(_ value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(ProfileStyle.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var profileTabs: some View {
        VStack(spacing: 0) {
            Rectangle().fill(ProfileStyle.divider).frame(height: 1)
            HStack(spacing: 0) {
                profileTab(.memories, icon: "square.grid.2x2", title: "Recuerdos")
                profileTab(.statistics, icon: "chart.bar.fill", title: "Estadísticas")
            }
            .padding(.top, 12)
            Rectangle().fill(ProfileStyle.divider).frame(height: 1)
        }
    }

    private func profileTab(_ section: ProfileSection, icon: String, title: String) -> some View {
        Button {
            selectedSection = section
        } label: {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundStyle(selectedSection == section ? ProfileStyle.lime : ProfileStyle.secondary)
                Rectangle()
                    .fill(selectedSection == section ? ProfileStyle.lime : .clear)
                    .frame(width: 64, height: 2.5)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selectedSection == section ? .isSelected : [])
        .accessibleHitTarget()
    }

    private func memoriesSection(at date: Date) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.isLoadingMemories && !viewModel.caprices.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            }

            if let message = viewModel.memoriesErrorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(AppLanguage.localized(message))
                        .foregroundStyle(.secondary)
                    Button("Reintentar recuerdos") {
                        Task { await viewModel.load() }
                    }
                    .disabled(viewModel.isLoadingMemories)
                }
            }

            if viewModel.isLoadingMemories && viewModel.caprices.isEmpty {
                ProgressView("Cargando recuerdos…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else if viewModel.caprices.isEmpty && viewModel.memoriesErrorMessage == nil {
                VStack(spacing: 8) {
                    Text(viewModel.isOwnProfile ? "Aún no tienes caprichos publicados." : "Este usuario aún no tiene caprichos.")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(viewModel.isOwnProfile ? "Toca la cámara inferior para publicar tu primera duda." : "Sus dudas aparecerán aquí cuando las comparta.")
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: .infinity)
                .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 16))
                .padding(.vertical, 32)
            }

            if !viewModel.caprices.isEmpty {
                if viewModel.isLoadingStatistics {
                    ProgressView("Cargando resultados…")
                        .font(.system(size: 13))
                        .tint(ProfileStyle.lime)
                        .frame(maxWidth: .infinity)
                }
                if let message = viewModel.statisticsErrorMessage {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(AppLanguage.localized(message))
                            .foregroundStyle(ProfileStyle.secondary)
                        Button("Reintentar resultados") { resultsRetryRequested = true }
                            .foregroundStyle(ProfileStyle.lime)
                            .disabled(viewModel.isLoadingStatistics || resultsRetryRequested)
                    }
                    .font(.system(size: 13))
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                    spacing: 10
                ) {
                    ForEach(viewModel.caprices) { caprice in
                        let isActive = Date(timeIntervalSince1970: Double(caprice.expirationTimestamp) / 1_000) > date
                        let voteCount = viewModel.decisionStatistics?.voteCounts[caprice.id] ?? 0
                        NavigationLink {
                            ActivePollView(
                                caprice: caprice,
                                authorUsername: viewModel.isOwnProfile ? nil : viewModel.profile?.username,
                                onCapriceUpdated: viewModel.updateCapriceLocally,
                                onCapriceDeleted: { capriceID in
                                    viewModel.removeCapriceLocally(capriceID, ownerID: caprice.userID)
                                }
                            )
                            .id(caprice.id)
                        } label: {
                            ProfileMemoryCard(
                                caprice: caprice,
                                isActive: isActive,
                                isDecisionPending: viewModel.isOwnProfile
                                    && !isActive
                                    && caprice.finalDecision == nil
                                    && voteCount > 0,
                                verdict: viewModel.decisionStatistics?.verdicts[caprice.id]?.outcome
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let message = viewModel.loadMoreMemoriesErrorMessage {
                    Text(AppLanguage.localized(message))
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if viewModel.hasMoreMemories || viewModel.loadMoreMemoriesErrorMessage != nil {
                    Button {
                        Task { await viewModel.loadMoreMemories() }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isLoadingMoreMemories {
                                ProgressView().tint(.black)
                            }
                            Text(viewModel.isLoadingMoreMemories ? "Cargando…" : "Cargar más recuerdos")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(ProfileStyle.lime, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isLoadingMoreMemories || viewModel.isLoadingMemories)
                    .accessibilityHint("Carga los siguientes 18 recuerdos del perfil")
                }
            }
        }
    }
}

@MainActor
private final class PreviewProfileRepository: UserProfileRepository {
    func updateBiography(_ biography: String, for userID: String) async throws {}
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {}
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {}
    func deleteProfile(for userID: String) async throws {}
    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findByUsername(_ username: String) async throws -> UserProfile? { nil }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] { [] }
    func save(_ profile: UserProfile) async throws {}
    func findByID(_ userID: String) async throws -> UserProfile? {
        UserProfile(
            id: userID,
            username: "dani",
            createdAt: Date(timeIntervalSince1970: 1_792_800_000)
        )
    }
}

@MainActor
private final class PreviewMemoryRepository: CapriceRepository {
    func deleteCaprices(for userID: String) async throws {}
    func save(_ caprice: Caprice) async throws -> String { "preview-saved" }
    func countCaprices(for userID: String) async throws -> Int {
        try await getCaprices(userID: userID, limit: Int.max).count
    }
    func getCaprices(userID: String, limit: Int) async throws -> [Caprice] {
        let now = Int64(Date().timeIntervalSince1970 * 1_000)
        return Array([
            ("Compra", "¿Me compro estos zapatos?"),
            ("Plan", "¿Vamos al cine esta noche?"),
            ("Ropa", "¿Me pongo esta chaqueta?"),
            ("Compra", "¿Pido una pizza para cenar?")
        ].enumerated().map { index, item in
            Caprice(
                id: "preview-memory-\(index)",
                userID: userID,
                type: item.0,
                question: item.1,
                answer1: "Sí",
                answer2: "No",
                timestamp: now - Int64(index) * 600_000
            )
        }.prefix(limit))
    }
}

@MainActor
private final class PreviewProfileVoteRepository: VoteRepository {
    func observeVotes(capriceID: String) -> AsyncThrowingStream<[Vote], Error> { AsyncThrowingStream { $0.finish() } }
    func castVote(_ vote: Vote) async throws -> Vote { vote }
    func updateVote(_ vote: Vote) async throws -> Vote { vote }
    func getUserVote(capriceID: String, voterID: String) async throws -> Vote? { nil }
    func getVotes(capriceID: String) async throws -> [Vote] { [] }
}

@MainActor
func makeProfileMemoriesPreview() -> some View {
    NavigationStack {
        ProfileView(
            viewModel: ProfileViewModel(
                getUserProfileUseCase: GetUserProfileUseCase(repository: PreviewProfileRepository()),
                getCapricesUseCase: GetCapricesUseCase(repository: PreviewMemoryRepository()),
                updateBiographyUseCase: UpdateUserBiographyUseCase(repository: PreviewProfileRepository()),
                updateUserPhotoUseCase: UpdateUserPhotoUseCase(repository: PreviewProfileRepository()),
                getStatisticsUseCase: GetProfileStatisticsUseCase(voteRepository: PreviewProfileVoteRepository()),
                currentUserIDProvider: { "preview-user" }
            )
        )
    }
    .preferredColorScheme(.dark)
    .environment(UserAvatarStore(isEnabled: false))
}

#Preview("Perfil con recuerdos") {
    makeProfileMemoriesPreview()
}
