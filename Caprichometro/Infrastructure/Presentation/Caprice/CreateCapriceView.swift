//
//  CreateCapriceView.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import PhotosUI
import SwiftUI
import UIKit

private struct CategoryButtonFramesPreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

struct CreateCapriceView: View {
    @Bindable var viewModel: CreateCapriceViewModel
    let onReturnHome: (() -> Void)?
    let onOpenOwnProfile: (() -> Void)?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isPhotoSourcePresented = false
    @State private var pendingPhotoSource: PhotoSource?
    @State private var isAudiencePickerPresented = false
    @State private var selectsAllFriends = true
    @State private var customSelectedFriendIDs = Set<String>()
    @State private var inputFieldFrames: [FormField: CGRect] = [:]
    @State private var fullyVisibleTypes = Set<String>()
    @FocusState private var focusedField: FormField?

    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel: FriendRequestsViewModel?

    private enum PhotoSource { case camera, gallery }
    private enum FormField: Hashable { case question, price, answer1, answer2 }

    private enum Palette {
        static let background = Color(white: 15.0 / 255)
        static let surface = Color(white: 28.0 / 255)
        static let border = Color(white: 68.0 / 255)
        static let muted = Color(white: 170.0 / 255)
        static let lime = Color(red: 212.0 / 255, green: 1, blue: 0)
        static let disabled = Color(red: 44.0 / 255, green: 44.0 / 255, blue: 46.0 / 255)
    }

    private struct PublishButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .opacity(isEnabled && configuration.isPressed ? 0.86 : 1)
        }
    }

    @State private var isGalleryPresented = false
    @State private var isCameraPresented = false
    @State private var isRequestingCameraAccess = false
    @State private var cameraError: CapriceCameraPicker.AccessError?
    @State private var capturedPhoto: CapturedPhoto?
    @Environment(\.openURL) private var openURL

    private struct CapturedPhoto {
        let id = UUID()
        let image: UIImage
    }

    private var availableFriends: [UserProfile] {
        friendRequestsViewModel?.friends ?? []
    }

    private var availableFriendIDs: [String] {
        availableFriends.map(\.id)
    }

    private var isLoadingFriends: Bool {
        friendRequestsViewModel?.isLoading == true
    }

    private var hasAudienceLoadError: Bool {
        availableFriends.isEmpty && friendRequestsViewModel?.errorMessage != nil
    }

    private var canPublish: Bool {
        viewModel.canSave
            && !isLoadingFriends
            && !hasAudienceLoadError
            && (!viewModel.isNearbyDiscoveryEnabled || viewModel.nearbyCell != nil)
    }

    private var selectedFriendIDs: Set<String> {
        selectsAllFriends ? Set(availableFriendIDs) : customSelectedFriendIDs
    }

    private var audienceTitle: String {
        if isLoadingFriends { return "Cargando amigos…" }
        if hasAudienceLoadError { return "No se pudieron cargar los amigos" }
        guard !availableFriends.isEmpty else { return selectsAllFriends ? "Todos tus amigos" : "Solo tú" }
        if selectsAllFriends { return "Todos tus amigos" }
        return String.localizedStringWithFormat(AppLanguage.localized("audience.selected.friends"), selectedFriendIDs.count, availableFriends.count)
    }

    private var audienceDescription: String {
        if isLoadingFriends { return "Espera a que termine la carga para elegir la audiencia." }
        if hasAudienceLoadError { return "Reintenta la carga antes de publicar." }
        if viewModel.isNearbyDiscoveryEnabled {
            return "Será pública: los usuarios que exploren General por tu zona podrán verla y votar. También aparecerá en el feed de tus amigos."
        }
        if selectsAllFriends { return "Tus amigos actuales y los que aceptes después podrán verla y votar." }
        if selectedFriendIDs.isEmpty { return "Ningún amigo podrá verla." }
        return "Solo las personas que elijas podrán verla y votar."
    }

    private var publishTitle: String {
        if isLoadingFriends { return "Cargando amigos…" }
        if hasAudienceLoadError { return "Reintenta la carga de amigos" }
        if viewModel.isNearbyDiscoveryEnabled { return "Publicar en General" }
        let count = selectedFriendIDs.count
        if count == 0 {
            return selectsAllFriends ? "Publicar para mis amigos" : "Publicar solo para mí"
        }
        if count == 1 { return "Lanzar a 1 amigo" }
        return String.localizedStringWithFormat(AppLanguage.localized("audience.publish.friends"), count)
    }

    init(
        viewModel: CreateCapriceViewModel,
        onReturnHome: (() -> Void)? = nil,
        onOpenOwnProfile: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onReturnHome = onReturnHome
        self.onOpenOwnProfile = onOpenOwnProfile
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                typeSelector

                inputField(
                    "Tu duda o capricho",
                    placeholder: viewModel.questionPlaceholder,
                    text: $viewModel.question,
                    field: .question
                )

                inputField(
                    "Precio opcional",
                    placeholder: "Ej. 49,99 €",
                    text: $viewModel.priceText,
                    field: .price,
                    keyboardType: .decimalPad
                )

                VStack(alignment: .leading, spacing: 16) {
                    inputField(
                        "Opción A (Respuesta 1)",
                        placeholder: viewModel.answer1Placeholder,
                        text: $viewModel.answer1,
                        field: .answer1
                    )
                    inputField(
                        "Opción B (Respuesta 2)",
                        placeholder: viewModel.answer2Placeholder,
                        text: $viewModel.answer2,
                        field: .answer2
                    )

                    if viewModel.hasDuplicateAnswers {
                        Text("Las dos opciones de respuesta deben ser diferentes.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                photoSection

                audienceSelector
                nearbyAudienceSelector

                VStack(spacing: 12) {
                    informationCard(
                        icon: "clock",
                        title: "Duración límite: 5 minutos",
                        message: "Tras 5 min, la votación se cierra y se da el veredicto."
                    )
                    informationCard(
                        icon: "person.2.fill",
                        title: isLoadingFriends
                            ? "Cargando amigos…"
                            : hasAudienceLoadError
                                ? "Audiencia no disponible"
                                : selectedFriendIDs.isEmpty && !selectsAllFriends
                                    ? "Capricho privado"
                                    : "Audiencia seleccionada",
                        message: audienceDescription
                    )
                }

                if let successMessage = viewModel.successMessage {
                    Text(successMessage)
                        .font(.footnote)
                        .foregroundStyle(.green)
                }

                if let errorMessage = viewModel.errorMessage {
                    HStack(alignment: .top, spacing: 10) {
                        Text(AppLanguage.localized(errorMessage))
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button("Reintentar") {
                            Task {
                                await viewModel.save(visibleToUserIDs: selectsAllFriends ? nil : Array(selectedFriendIDs))
                            }
                        }
                        .font(.footnote.bold())
                        .foregroundStyle(Palette.lime)
                        .disabled(!viewModel.canSave || viewModel.isSaving)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
        }
        .coordinateSpace(name: "caprice-form")
        .simultaneousGesture(
            SpatialTapGesture(coordinateSpace: .named("caprice-form"))
                .onEnded { value in
                    guard focusedField != nil,
                          !inputFieldFrames.values.contains(where: { $0.contains(value.location) })
                    else { return }
                    focusedField = nil
                }
        )
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.background.ignoresSafeArea())
        .foregroundStyle(.white)
        .tint(Palette.lime)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            publishButton
                .padding(16)
                .padding(.bottom, 45)
                .background(Palette.background)
        }
        .disabled(viewModel.isSaving)
        .sheet(isPresented: $isPhotoSourcePresented, onDismiss: openSelectedPhotoSource) {
            photoSourceSheet
        }
        .photosPicker(
            isPresented: $isGalleryPresented,
            selection: $selectedPhoto,
            matching: .images,
            preferredItemEncoding: .current
        )
        .fullScreenCover(isPresented: $isCameraPresented) {
            CapriceCameraPicker(
                onCapture: { image in
                    selectedPhoto = nil
                    capturedPhoto = CapturedPhoto(image: image)
                    isCameraPresented = false
                },
                onCancel: {
                    isCameraPresented = false
                }
            )
            .ignoresSafeArea()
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
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
            Button("Aceptar", role: .cancel) {}
        } message: { error in
            Text(error.localizedDescription)
        }
        .task(id: capturedPhoto?.id) {
            guard let capturedPhoto else { return }
            await viewModel.prepareImage {
                try await CapriceImageProcessor.cameraImageData(from: capturedPhoto.image)
            }
            if !Task.isCancelled, self.capturedPhoto?.id == capturedPhoto.id {
                self.capturedPhoto = nil
            }
        }
        .task(id: selectedPhoto) {
            guard let selectedPhoto else { return }
            capturedPhoto = nil
            await viewModel.prepareImage {
                try await selectedPhoto.loadTransferable(type: Data.self)
            }
        }
        .onChange(of: viewModel.createdCaprice?.id) { _, id in
            if id != nil {
                selectedPhoto = nil
                capturedPhoto = nil
                selectsAllFriends = true
                customSelectedFriendIDs.removeAll()
            }
        }
        .onChange(of: availableFriendIDs) { _, friendIDs in
            customSelectedFriendIDs.formIntersection(Set(friendIDs))
            if customSelectedFriendIDs.count == friendIDs.count {
                selectsAllFriends = true
                customSelectedFriendIDs.removeAll()
            }
        }
        .onChange(of: viewModel.imageErrorMessage) { _, message in
            if message != nil {
                selectedPhoto = nil
                capturedPhoto = nil
            }
        }
        .navigationTitle("Antes de lanzarlo")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.preparePrivateLocationIfAuthorized()
        }
        .toolbarBackground(Palette.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationDestination(
            item: $viewModel.createdCaprice
        ) { caprice in
            ActivePollView(caprice: caprice, onReturnHome: {
                viewModel.createdCaprice = nil
                onReturnHome?()
            }, onOpenOwnProfile: onOpenOwnProfile)
        }
    }


    private var typeSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("¿De qué se trata?")
            GeometryReader { viewport in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        typeButton("Compra", value: "Compra")
                        typeButton("Plan", value: "Plan")
                        typeButton("Ropa", value: "Ropa")
                        typeButton("Tecnología", value: "Tecnología")
                        typeButton("Comida", value: "Comida")
                        typeButton("Viajes", value: "Viajes")
                        typeButton("Otro", value: "Otro")
                    }
                }
                .coordinateSpace(name: "caprice-category-scroll")
                .onPreferenceChange(CategoryButtonFramesPreferenceKey.self) { frames in
                    fullyVisibleTypes = Set(frames.compactMap { type, frame in
                        frame.minX >= 0 && frame.maxX <= viewport.size.width ? type : nil
                    })
                }
            }
            .frame(height: 44)
        }
    }

    private func typeButton(_ title: String, value: String) -> some View {
        let isSelected = viewModel.type == value
        return Button {
            viewModel.selectType(value)
        } label: {
            Text(AppLanguage.localized(title))
                .font(.subheadline.bold())
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .foregroundStyle(isSelected ? .black : .white)
                .background(
                    isSelected ? Palette.lime : Palette.surface,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHidden(!fullyVisibleTypes.contains(value))
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: CategoryButtonFramesPreferenceKey.self,
                    value: [value: proxy.frame(in: .named("caprice-category-scroll"))]
                )
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(AppLanguage.localized(title))
            .font(.subheadline.bold())
    }

    private var audienceSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("¿Quién puede verlo?")

            Button {
                isAudiencePickerPresented = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "person.2.fill")
                        .font(.title3)
                        .foregroundStyle(Palette.lime)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(AppLanguage.localized(audienceTitle))
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        Text(AppLanguage.localized(audienceDescription))
                            .font(.caption)
                            .foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Palette.muted)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Palette.border, lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $isAudiencePickerPresented) {
                audiencePickerSheet
            }
        }
    }

    private var audiencePickerSheet: some View {
        NavigationStack {
            List {
                Section {
                    Button(selectsAllFriends ? "Ninguno" : "Todos") {
                        setAllFriendsSelected(!selectsAllFriends)
                    }
                    .foregroundStyle(Palette.lime)
                }

                if isLoadingFriends {
                    Section("Amigos") {
                        ProgressView("Cargando amigos…")
                            .tint(Palette.lime)
                            .listRowBackground(Palette.surface)
                    }
                } else if hasAudienceLoadError {
                    Section("Amigos") {
                        Text("No se pudo cargar tu lista de amigos. Reintenta antes de publicar.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.muted)
                            .listRowBackground(Palette.surface)
                        Button("Reintentar") {
                            friendRequestsViewModel?.restartObserving()
                        }
                        .foregroundStyle(Palette.lime)
                        .listRowBackground(Palette.surface)
                    }
                } else if availableFriends.isEmpty {
                    Section {
                        Text("Aún no tienes amigos aceptados. Por ahora, solo tú podrás ver este capricho.")
                            .font(.subheadline)
                            .foregroundStyle(Palette.muted)
                            .padding(.vertical, 8)
                    } header: {
                        Text("Amigos")
                    }
                } else {
                    Section("Amigos") {
                        ForEach(availableFriends, id: \.id) { friend in
                            let isSelected = selectedFriendIDs.contains(friend.id)
                            Button {
                                toggleFriend(friend.id)
                            } label: {
                                HStack(spacing: 12) {
                                    UserAvatarView(
                                        userID: friend.id,
                                        username: friend.username,
                                        photoURL: "",
                                        size: 40
                                    )
                                    Text("@\(friend.username)")
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? Palette.lime : Palette.muted)
                                }
                                .contentShape(Rectangle())
                            }
                            .listRowBackground(Palette.surface)
                            .accessibilityLabel("@\(friend.username)")
                            .accessibilityValue(isSelected ? "Seleccionado" : "No seleccionado")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle("Elegir amigos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Listo") { isAudiencePickerPresented = false }
                        .foregroundStyle(Palette.lime)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
        .preferredColorScheme(.dark)
    }

    private var nearbyAudienceSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task {
                    await viewModel.setNearbyDiscoveryEnabled(!viewModel.isNearbyDiscoveryEnabled)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: viewModel.isNearbyDiscoveryEnabled ? "location.fill" : "location")
                        .font(.title3)
                        .foregroundStyle(Palette.lime)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mostrar también en General")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        Text(viewModel.isNearbyDiscoveryEnabled
                             ? "Visible para otros usuarios que exploren caprichos cercanos."
                             : "Haz que otros usuarios puedan descubrir este capricho.")
                            .font(.caption)
                            .foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if viewModel.isPreparingNearbyLocation {
                        ProgressView().tint(Palette.lime)
                    } else {
                        Image(systemName: viewModel.isNearbyDiscoveryEnabled
                              ? "checkmark.circle.fill"
                              : "circle")
                            .foregroundStyle(viewModel.isNearbyDiscoveryEnabled ? Palette.lime : Palette.muted)
                    }
                }
                .padding(14)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(
                            viewModel.isNearbyDiscoveryEnabled ? Palette.lime : Palette.border,
                            lineWidth: 1
                        )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isSaving || viewModel.isPreparingNearbyLocation)
            .accessibilityLabel("Mostrar también en General")
            .accessibilityValue(viewModel.isNearbyDiscoveryEnabled ? "Activado" : "Desactivado")

            if let message = viewModel.nearbyLocationErrorMessage {
                HStack(alignment: .top, spacing: 8) {
                    Text(AppLanguage.localized(message))
                        .font(.caption)
                        .foregroundStyle(.red)
                    Spacer(minLength: 0)
                    Button("Ajustes") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.caption.bold())
                    .foregroundStyle(Palette.lime)
                }
            }
        }
    }

    private func setAllFriendsSelected(_ selected: Bool) {
        selectsAllFriends = selected
        customSelectedFriendIDs.removeAll()
    }

    private func toggleFriend(_ friendID: String) {
        var updatedIDs = selectedFriendIDs
        if updatedIDs.contains(friendID) {
            updatedIDs.remove(friendID)
        } else {
            updatedIDs.insert(friendID)
        }

        let allFriendIDs = Set(availableFriendIDs)
        selectsAllFriends = updatedIDs == allFriendIDs
        customSelectedFriendIDs = selectsAllFriends ? [] : updatedIDs
    }

    private func inputField(
        _ title: String,
        placeholder: String,
        text: Binding<String>,
        field: FormField,
        keyboardType: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(title)
            TextField(
                "",
                text: text,
                prompt: Text(AppLanguage.localized(placeholder)).foregroundStyle(Palette.muted),
                axis: .vertical
            )
            .font(.body)
            .lineLimit(1...4)
            .keyboardType(keyboardType)
            .focused($focusedField, equals: field)
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(minHeight: 56)
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        focusedField == field ? Palette.lime : Palette.border,
                        lineWidth: 1
                    )
            }
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .named("caprice-form"))
            } action: { frame in
                inputFieldFrames[field] = frame
            }
            .accessibilityLabel(title)

            if field == .question {
                let count = viewModel.question.trimmingCharacters(in: .whitespacesAndNewlines).count
                HStack {
                    if let message = viewModel.questionValidationMessage {
                        Text(AppLanguage.localized(message))
                            .foregroundStyle(.red)
                    } else {
                        Text("Entre \(CapriceDraft.minQuestionLength) y \(CapriceDraft.maxQuestionLength) caracteres.")
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 8)
                    Text("\(count)/\(CapriceDraft.maxQuestionLength)")
                        .monospacedDigit()
                        .foregroundStyle(count > CapriceDraft.maxQuestionLength ? .red : Palette.muted)
                }
                .font(.caption)
            }

            if field == .answer1 || field == .answer2 {
                let rawValue = field == .answer1 ? viewModel.answer1 : viewModel.answer2
                let count = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).count
                let message = field == .answer1
                    ? viewModel.answer1ValidationMessage
                    : viewModel.answer2ValidationMessage
                if message != nil || count > CapriceDraft.maxOptionLength - 10 {
                    HStack {
                        if let message {
                            Text(AppLanguage.localized(message))
                                .foregroundStyle(.red)
                        }
                        Spacer(minLength: 8)
                        Text("\(count)/\(CapriceDraft.maxOptionLength)")
                            .monospacedDigit()
                            .foregroundStyle(count > CapriceDraft.maxOptionLength ? .red : Palette.muted)
                    }
                    .font(.caption)
                }
            }

            if field == .price, let message = viewModel.priceValidationMessage {
                Text(AppLanguage.localized(message))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Foto opcional")

            if viewModel.isPreparingImage {
                VStack(spacing: 10) {
                    ProgressView("Preparando foto…")
                        .tint(Palette.lime)
                    Button("Cancelar") {
                        removePhoto()
                    }
                    .font(.footnote.bold())
                }
                .frame(maxWidth: .infinity, minHeight: 110)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
            } else if let imageData = viewModel.selectedImageData {
                CapriceImageView(data: imageData, contentMode: .fill)
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(Palette.lime.opacity(0.6), lineWidth: 1.5)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        HStack(spacing: 6) {
                            Button {
                                showPhotoSources()
                            } label: {
                                Text("Cambiar")
                                    .font(.caption.bold())
                                    .foregroundStyle(Palette.lime)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 44)
                                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                            }
                            Button {
                                removePhoto()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(.black.opacity(0.75), in: Circle())
                            }
                            .accessibilityLabel("Quitar foto")
                        }
                        .buttonStyle(.plain)
                        .padding(8)
                    }
            } else {
                Button {
                    showPhotoSources()
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Palette.lime)
                        Text("Hacer foto o elegir de la galería")
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 110)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Palette.border, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRequestingCameraAccess)
                .accessibilityLabel("Añadir foto. Hacer foto o elegir de la galería")
            }

            if let message = viewModel.imageErrorMessage {
                Text(AppLanguage.localized(message))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func informationCard(icon: String, title: String, message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Palette.lime)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(AppLanguage.localized(title))
                    .font(.footnote.bold())
                Text(AppLanguage.localized(message))
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private var publishButton: some View {
        Button {
            focusedField = nil
            Task {
                await viewModel.save(visibleToUserIDs: selectsAllFriends ? nil : Array(selectedFriendIDs))
            }
        } label: {
            HStack(spacing: 8) {
                if viewModel.isSaving {
                    ProgressView()
                        .tint(Palette.muted)
                    Text("Publicando…")
                } else if isLoadingFriends {
                    ProgressView()
                        .tint(Palette.muted)
                    Text(AppLanguage.localized(publishTitle))
                } else {
                    Text(AppLanguage.localized(publishTitle))
                }
            }
            .font(.body.bold())
            .foregroundStyle(canPublish ? .black : Palette.muted)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                canPublish ? Palette.lime : Palette.disabled,
                in: RoundedRectangle(cornerRadius: 14)
            )
        }
        .buttonStyle(PublishButtonStyle())
        .disabled(!canPublish)
    }

    private var photoSourceSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Foto de tu capricho")
                .font(.headline)
                .padding(.bottom, 16)

            photoSourceButton("Hacer foto con la cámara", icon: "camera.fill") {
                pendingPhotoSource = .camera
                isPhotoSourcePresented = false
            }
            photoSourceButton("Elegir de la galería", icon: "photo.fill") {
                pendingPhotoSource = .gallery
                isPhotoSourcePresented = false
            }

            if viewModel.selectedImageData != nil {
                Divider().overlay(Palette.border).padding(.vertical, 6)
                photoSourceButton("Quitar foto", icon: "trash", isDestructive: true) {
                    removePhoto()
                    isPhotoSourcePresented = false
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(.white)
        .presentationDetents([.height(viewModel.selectedImageData == nil ? 230 : 295), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(red: 30.0 / 255, green: 30.0 / 255, blue: 34.0 / 255))
        .preferredColorScheme(.dark)
    }

    private func photoSourceButton(
        _ title: String,
        icon: String,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(isDestructive ? .red : Palette.lime)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(AppLanguage.localized(title))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(isDestructive ? .red : .white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func showPhotoSources() {
        focusedField = nil
        pendingPhotoSource = nil
        isPhotoSourcePresented = true
    }

    private func openSelectedPhotoSource() {
        guard let source = pendingPhotoSource else { return }
        pendingPhotoSource = nil
        guard !viewModel.isSaving, !viewModel.isPreparingImage else { return }

        switch source {
        case .camera:
            Task { await openCamera() }
        case .gallery:
            selectedPhoto = nil
            isGalleryPresented = true
        }
    }

    private func removePhoto() {
        selectedPhoto = nil
        capturedPhoto = nil
        viewModel.removeImage()
    }

    private func openCamera() async {
        guard !isRequestingCameraAccess,
              !viewModel.isSaving,
              !viewModel.isPreparingImage else { return }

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
}

#if DEBUG
@MainActor
private final class PreviewCapriceRepository: CapriceRepository {
    func deleteCaprices(for userID: String) async throws {}
    func save(_ caprice: Caprice) async throws -> String {
        "preview-caprice-id"
    }
    func getCaprices(
        userID: String,
        limit: Int
    ) async throws -> [Caprice] {
        return []
    }
}

@MainActor
private final class PreviewCapriceNotificationRepository: CapriceNotificationRepository {
    func requestAuthorization() async throws -> Bool {
        false
    }

    func showCapriceCreated(for caprice: Caprice) async throws {}

    func showComment(_ comment: CapriceComment, recipientUserID: String) async throws {}

    func schedulePollExpiration(for caprice: Caprice) async throws {}
}

@MainActor
func makeCreateCapricePreview() -> some View {
    let repository = PreviewCapriceRepository()
    let useCase = SaveCapriceUseCase(repository: repository)
    let imageStorageRepository = Base64ImageStorageRepository()
    let uploadImageUseCase = UploadCapriceImageUseCase(repository: imageStorageRepository)
    let notificationRepository = PreviewCapriceNotificationRepository()
    let scheduleNotificationsUseCase = ScheduleCapriceNotificationsUseCase(
        repository: notificationRepository
    )

    let viewModel = CreateCapriceViewModel(
        saveCapriceUseCase: useCase,
        uploadCapriceImageUseCase: uploadImageUseCase,
        scheduleNotificationsUseCase: scheduleNotificationsUseCase,
        currentUserIDProvider: { "preview-user-id" }
    )

    return NavigationStack {
        CreateCapriceView(viewModel: viewModel)
    }
}

#Preview("Crear capricho") {
    makeCreateCapricePreview()
}
#endif
