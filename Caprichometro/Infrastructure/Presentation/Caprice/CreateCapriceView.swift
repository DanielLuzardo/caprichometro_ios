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
        let photoButtonTitle = viewModel.selectedImageData == nil ? "Elegir foto" : "Cambiar foto"

        Form {
            Section("Tipo") {
                Picker("Tipo de capricho", selection: $viewModel.type) {
                    Text("Compra").tag("Compra")
                    Text("Plan").tag("Plan")
                }
                .pickerStyle(.segmented)
            }

            Section("Pregunta") {
                TextField(
                    "¿Me compro estos zapatos?",
                    text: $viewModel.question
                )

                Text("La pregunta debe tener al menos 6 caracteres.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Opciones") {
                TextField("Primera opción", text: $viewModel.answer1)
                TextField("Segunda opción", text: $viewModel.answer2)

                if viewModel.hasDuplicateAnswers {
                    Text("Las dos opciones de respuesta deben ser diferentes.")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            Section("Foto opcional") {
                Menu {
                    Button {
                        Task {
                            await openCamera()
                        }
                    } label: {
                        Label("Hacer foto", systemImage: "camera")
                    }

                    Button {
                        selectedPhoto = nil
                        isGalleryPresented = true
                    } label: {
                        Label("Elegir de la galería", systemImage: "photo.on.rectangle")
                    }
                } label: {
                    Label(photoButtonTitle, systemImage: "camera.on.rectangle")
                }
                .disabled(isRequestingCameraAccess || viewModel.isPreparingImage)

                if viewModel.isPreparingImage {
                    ProgressView("Preparando foto…")
                }

                if let imageData = viewModel.selectedImageData {
                    CapriceImageView(data: imageData)
                }

                if viewModel.selectedImageData != nil || viewModel.isPreparingImage {
                    Button(role: .destructive) {
                        selectedPhoto = nil
                        capturedPhoto = nil
                        viewModel.removeImage()
                    } label: {
                        Label("Quitar foto", systemImage: "xmark.circle")
                    }
                }

                if let message = viewModel.imageErrorMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Button {
                Task {
                    await viewModel.save()
                }
            } label: {
                if viewModel.isSaving {
                    ProgressView()
                } else {
                    Text("Guardar capricho")
                }
            }
            .disabled(!viewModel.canSave)

            if let successMessage = viewModel.successMessage {
                Text(successMessage)
                    .foregroundStyle(.green)
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
            }
        }
        .disabled(viewModel.isSaving)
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
        .navigationTitle("Nuevo capricho")
        .navigationDestination(
            item: $viewModel.createdCaprice
        ) { caprice in
            ActivePollView(caprice: caprice, onReturnHome: {
                viewModel.createdCaprice = nil
                onReturnHome?()
            })
        }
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
