//
//  CreateCapriceView.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import PhotosUI
import SwiftUI

struct CreateCapriceView: View {
    @Bindable var viewModel: CreateCapriceViewModel
    @State private var selectedPhoto: PhotosPickerItem?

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
                PhotosPicker(
                    selection: $selectedPhoto,
                    matching: .images,
                    preferredItemEncoding: .current
                ) {
                    Label(
                        photoButtonTitle,
                        systemImage: "photo.on.rectangle"
                    )
                }

                if viewModel.isPreparingImage {
                    ProgressView("Preparando foto…")
                }

                if let imageData = viewModel.selectedImageData {
                    CapriceImageView(data: imageData)
                }

                if viewModel.selectedImageData != nil || viewModel.isPreparingImage {
                    Button(role: .destructive) {
                        selectedPhoto = nil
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
        .task(id: selectedPhoto) {
            guard let selectedPhoto else { return }
            await viewModel.prepareImage {
                try await selectedPhoto.loadTransferable(type: Data.self)
            }
        }
        .onChange(of: viewModel.createdCaprice?.id) { _, id in
            if id != nil {
                selectedPhoto = nil
            }
        }
        .onChange(of: viewModel.imageErrorMessage) { _, message in
            if message != nil {
                selectedPhoto = nil
            }
        }
        .navigationTitle("Nuevo capricho")
        .navigationDestination(
            item: $viewModel.createdCaprice
        ) { caprice in
            ActivePollView(caprice: caprice)
        }
    }
}

#if DEBUG
@MainActor
private final class PreviewCapriceRepository: CapriceRepository {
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
