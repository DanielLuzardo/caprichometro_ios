//
//  CapriceViewModel.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class CreateCapriceViewModel {
    var type = "Compra"
    var question = ""
    var answer1 = "Sí, me lo compro"
    var answer2 = "No, mejor ahorro"

    var createdCaprice: Caprice?
    
    private(set) var selectedImageData: Data?
    private(set) var isPreparingImage = false
    private(set) var imageErrorMessage: String?
    private(set) var isSaving = false

    @ObservationIgnored private var imageSelectionVersion = 0
    private(set) var successMessage: String?
    private(set) var errorMessage: String?

    private let saveCapriceUseCase: SaveCapriceUseCase
    private let uploadCapriceImageUseCase: UploadCapriceImageUseCase
    private let scheduleNotificationsUseCase: ScheduleCapriceNotificationsUseCase
    private let currentUserIDProvider: @MainActor () -> String?

    init(
        saveCapriceUseCase: SaveCapriceUseCase,
        uploadCapriceImageUseCase: UploadCapriceImageUseCase,
        scheduleNotificationsUseCase: ScheduleCapriceNotificationsUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.saveCapriceUseCase = saveCapriceUseCase
        self.uploadCapriceImageUseCase = uploadCapriceImageUseCase
        self.scheduleNotificationsUseCase = scheduleNotificationsUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var hasDuplicateAnswers: Bool {
        let firstAnswer = trimmed(answer1)
        let secondAnswer = trimmed(answer2)

        return !firstAnswer.isEmpty
            && !secondAnswer.isEmpty
            && firstAnswer.caseInsensitiveCompare(secondAnswer) == .orderedSame
    }
    var canSave: Bool {
        trimmed(question).count >= 6
            && !trimmed(answer1).isEmpty
            && !trimmed(answer2).isEmpty
            && !hasDuplicateAnswers
            && !isSaving
            && !isPreparingImage
    }

    func prepareImage(
        using loadData: @MainActor () async throws -> Data?
    ) async {
        guard !isSaving else { return }

        imageSelectionVersion += 1
        let version = imageSelectionVersion
        isPreparingImage = true
        imageErrorMessage = nil
        selectedImageData = nil

        defer {
            if version == imageSelectionVersion {
                isPreparingImage = false
            }
        }

        do {
            guard let data = try await loadData() else {
                throw CapriceImageError.invalidImage
            }

            try Task.checkCancellation()
            let compressedData = try await CapriceImageProcessor.compressToWebP(data)
            try Task.checkCancellation()
            guard version == imageSelectionVersion else { return }
            selectedImageData = compressedData
        } catch {
            guard version == imageSelectionVersion, !Task.isCancelled else { return }
            imageErrorMessage = error.localizedDescription
        }
    }

    func removeImage() {
        guard !isSaving else { return }
        imageSelectionVersion += 1
        selectedImageData = nil
        imageErrorMessage = nil
        isPreparingImage = false
    }

    func save() async {
        guard canSave else { return }

        successMessage = nil
        errorMessage = nil

        guard let userID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión antes de guardar un capricho."
            return
        }

        isSaving = true
        defer { isSaving = false }

        do {
            let imageURL: String
            if let selectedImageData {
                imageURL = try await uploadCapriceImageUseCase.execute(selectedImageData)
            } else {
                imageURL = ""
            }

            let caprice = try await saveCapriceUseCase.execute(
                type: type,
                question: trimmed(question),
                answer1: trimmed(answer1),
                answer2: trimmed(answer2),
                userID: userID,
                imageURL: imageURL
            )

            createdCaprice = caprice
            successMessage = "Capricho guardado en la nube."
            question = ""
            answer1 = "Sí, me lo compro"
            answer2 = "No, mejor ahorro"
            type = "Compra"
            imageSelectionVersion += 1
            selectedImageData = nil
            imageErrorMessage = nil

            do {
                try await scheduleNotificationsUseCase.execute(for: caprice)
            } catch {
                let nsError = error as NSError
                print("[CapriceNotifications] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            }
        } catch {
            errorMessage = "No se pudo guardar el capricho: \(error.localizedDescription)"
        }
    }
}
