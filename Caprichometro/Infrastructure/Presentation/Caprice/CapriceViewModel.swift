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
    
    private(set) var isSaving = false
    private(set) var successMessage: String?
    private(set) var errorMessage: String?

    private let saveCapriceUseCase: SaveCapriceUseCase
    private let scheduleNotificationsUseCase: ScheduleCapriceNotificationsUseCase
    private let currentUserIDProvider: @MainActor () -> String?

    init(
        saveCapriceUseCase: SaveCapriceUseCase,
        scheduleNotificationsUseCase: ScheduleCapriceNotificationsUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.saveCapriceUseCase = saveCapriceUseCase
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
            let caprice = try await saveCapriceUseCase.execute(
                type: type,
                question: trimmed(question),
                answer1: trimmed(answer1),
                answer2: trimmed(answer2),
                userID: userID
            )

            createdCaprice = caprice
            successMessage = "Capricho guardado en la nube."
            question = ""
            answer1 = "Sí, me lo compro"
            answer2 = "No, mejor ahorro"
            type = "Compra"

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
