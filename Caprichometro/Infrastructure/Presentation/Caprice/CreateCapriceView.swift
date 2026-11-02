//
//  CreateCapriceView.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import SwiftUI

struct CreateCapriceView: View {
    @Bindable var viewModel: CreateCapriceViewModel

    var body: some View {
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
    let notificationRepository = PreviewCapriceNotificationRepository()
    let scheduleNotificationsUseCase = ScheduleCapriceNotificationsUseCase(
        repository: notificationRepository
    )

    let viewModel = CreateCapriceViewModel(
        saveCapriceUseCase: useCase,
        scheduleNotificationsUseCase: scheduleNotificationsUseCase,
        currentUserIDProvider: { "preview-user-id" }
    )

    NavigationStack {
        CreateCapriceView(viewModel: viewModel)
    }
}
#endif
