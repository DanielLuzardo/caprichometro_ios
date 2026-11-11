//
//  CreateCapriceView.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import PhotosUI
import SwiftUI
import UIKit

struct CreateCapriceView: View {
    @Bindable var viewModel: CreateCapriceViewModel
    let onReturnHome: (() -> Void)?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isPhotoSourcePresented = false
    @State private var pendingPhotoSource: PhotoSource?
    @FocusState private var focusedField: FormField?

    private enum PhotoSource { case camera, gallery }
    private enum FormField: Hashable { case question, answer1, answer2 }

    private enum Palette {
        static let background = Color(white: 15.0 / 255)
        static let surface = Color(white: 28.0 / 255)
        static let border = Color(white: 68.0 / 255)
        static let muted = Color(white: 170.0 / 255)
        static let lime = Color(red: 212.0 / 255, green: 1, blue: 0)
        static let disabled = Color(red: 44.0 / 255, green: 44.0 / 255, blue: 46.0 / 255)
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

    init(viewModel: CreateCapriceViewModel, onReturnHome: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onReturnHome = onReturnHome
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                typeSelector

                inputField(
                    "Tu duda o capricho",
                    placeholder: "Ej. ¿Me compro estas zapatillas?",
                    text: $viewModel.question,
                    field: .question
                )

                VStack(alignment: .leading, spacing: 16) {
                    inputField(
                        "Opción A (Respuesta 1)",
                        placeholder: "Ej. Sí, te quedan genial",
                        text: $viewModel.answer1,
                        field: .answer1
                    )
                    inputField(
                        "Opción B (Respuesta 2)",
                        placeholder: "Ej. No, ahorra un poco",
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

                VStack(spacing: 12) {
                    informationCard(
                        icon: "clock",
                        title: "Duración límite: 5 minutos",
                        message: "Tras 5 min, la votación se cierra y se da el veredicto."
                    )
                    informationCard(
                        icon: "person.2.fill",
                        title: "Visible solo para tus amigos",
                        message: "Tus amigos recibirán la votación en tiempo real."
                    )
                }

                if let successMessage = viewModel.successMessage {
                    Text(successMessage)
                        .font(.footnote)
                        .foregroundStyle(.green)
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.background.ignoresSafeArea())
        .foregroundStyle(.white)
        .tint(Palette.lime)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            publishButton
                .padding(16)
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
        .toolbarBackground(Palette.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationDestination(
            item: $viewModel.createdCaprice
        ) { caprice in
            ActivePollView(caprice: caprice, onReturnHome: {
                viewModel.createdCaprice = nil
                onReturnHome?()
            })
        }
    }


    private var typeSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("¿De qué se trata?")
            HStack(spacing: 10) {
                typeButton("🛍️ Compra", value: "Compra")
                typeButton("🎉 Plan", value: "Plan")
            }
        }
    }

    private func typeButton(_ title: String, value: String) -> some View {
        let isSelected = viewModel.type == value
        return Button {
            viewModel.type = value
        } label: {
            Text(title)
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(isSelected ? .black : .white)
                .background(
                    isSelected ? Palette.lime : Palette.surface,
                    in: RoundedRectangle(cornerRadius: 12)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.bold())
    }

    private func inputField(
        _ title: String,
        placeholder: String,
        text: Binding<String>,
        field: FormField
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(title)
            TextField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(Palette.muted),
                axis: .vertical
            )
            .font(.body)
            .lineLimit(1...4)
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
            .accessibilityLabel(title)

            if field == .question {
                Text("La pregunta debe tener al menos 6 caracteres.")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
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
                Text(message)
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
                Text(title)
                    .font(.footnote.bold())
                Text(message)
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
                await viewModel.save()
            }
        } label: {
            HStack(spacing: 8) {
                if viewModel.isSaving {
                    ProgressView()
                        .tint(Palette.muted)
                    Text("Publicando…")
                } else {
                    Text("Lanzar a mis amigos")
                    Image(systemName: "arrow.right")
                        .accessibilityHidden(true)
                }
            }
            .font(.body.bold())
            .foregroundStyle(viewModel.canSave ? .black : Palette.muted)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                viewModel.canSave ? Palette.lime : Palette.disabled,
                in: RoundedRectangle(cornerRadius: 14)
            )
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.canSave)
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
                Text(title)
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

    func schedulePollExpiration(for caprice: Caprice) async throws {}
}

#Preview("Crear capricho") {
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

    NavigationStack {
        CreateCapriceView(viewModel: viewModel)
    }
}
#endif
