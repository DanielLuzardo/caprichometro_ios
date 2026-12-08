//
//  CapriceViewModel.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import FirebaseFirestore
import Foundation
import Observation

@MainActor
@Observable
final class CreateCapriceViewModel {
    var type = "Compra"
    var question = ""
    var answer1 = "Sí, cómpratelo"
    var answer2 = "No, no te lo compres"
    var priceText = ""

    var createdCaprice: Caprice?
    
    private(set) var selectedImageData: Data?
    private(set) var isPreparingImage = false
    private(set) var imageErrorMessage: String?
    private(set) var isSaving = false
    private(set) var isNearbyDiscoveryEnabled = false
    private(set) var isPreparingNearbyLocation = false
    private(set) var nearbyLocationErrorMessage: String?
    private(set) var nearbyCell: String?
    private(set) var locationCell: String?

    @ObservationIgnored private var imageSelectionVersion = 0
    private(set) var successMessage: String?
    private(set) var errorMessage: String?

    private let validator = CapriceValidators.makeChain()
    private let saveCapriceUseCase: SaveCapriceUseCase
    private let uploadCapriceImageUseCase: UploadCapriceImageUseCase
    private let scheduleNotificationsUseCase: ScheduleCapriceNotificationsUseCase
    private let locationRepository: (any DeviceLocationRepository)?
    private let currentUserIDProvider: @MainActor () -> String?

    private struct DefaultAnswers {
        let questionPlaceholder: String
        let answer1Placeholder: String
        let answer2Placeholder: String
        let first: String
        let second: String
    }

    init(
        saveCapriceUseCase: SaveCapriceUseCase,
        uploadCapriceImageUseCase: UploadCapriceImageUseCase,
        scheduleNotificationsUseCase: ScheduleCapriceNotificationsUseCase,
        locationRepository: (any DeviceLocationRepository)? = nil,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.saveCapriceUseCase = saveCapriceUseCase
        self.uploadCapriceImageUseCase = uploadCapriceImageUseCase
        self.scheduleNotificationsUseCase = scheduleNotificationsUseCase
        self.locationRepository = locationRepository
        self.currentUserIDProvider = currentUserIDProvider
    }

    private var draft: CapriceDraft {
        CapriceDraft(question: question, answer1: answer1, answer2: answer2)
    }

    var hasDuplicateAnswers: Bool { draft.hasDuplicateAnswers }
    var questionPlaceholder: String { Self.defaultAnswers(for: type).questionPlaceholder }
    var answer1Placeholder: String { Self.defaultAnswers(for: type).answer1Placeholder }
    var answer2Placeholder: String { Self.defaultAnswers(for: type).answer2Placeholder }

    func selectType(_ selectedType: String) {
        guard selectedType != type else { return }

        let currentDefaults = Self.defaultAnswers(for: type)
        let answersAreDefault = answer1 == currentDefaults.first && answer2 == currentDefaults.second
        type = selectedType

        guard answersAreDefault else { return }
        let selectedDefaults = Self.defaultAnswers(for: selectedType)
        answer1 = selectedDefaults.first
        answer2 = selectedDefaults.second
    }

    private static func defaultAnswers(for type: String) -> DefaultAnswers {
        switch type {
        case "Plan":
            DefaultAnswers(
                questionPlaceholder: "Ej. ¿Voy a correr?",
                answer1Placeholder: "Ej. Sí, hazlo.",
                answer2Placeholder: "Ej. No, no lo hagas",
                first: "Sí, hazlo.",
                second: "No, no lo hagas"
            )
        case "Ropa":
            DefaultAnswers(
                questionPlaceholder: "Ej. ¿Me pongo esta chaqueta?",
                answer1Placeholder: "Ej. Sí, póntela",
                answer2Placeholder: "Ej. No, mejor no.",
                first: "Sí, póntela",
                second: "No, mejor no."
            )
        case "Tecnología":
            DefaultAnswers(
                questionPlaceholder: "Ej. ¿Me compro estos auriculares?",
                answer1Placeholder: "Ej. Sí, cómpratelo",
                answer2Placeholder: "Ej. No, no te lo compres",
                first: "Sí, cómpratelo",
                second: "No, no te lo compres"
            )
        case "Comida":
            DefaultAnswers(
                questionPlaceholder: "Ej. ¿Pido pizza para cenar?",
                answer1Placeholder: "Ej. Sí, pídelo",
                answer2Placeholder: "Ej. No, mejor no.",
                first: "Sí, pídelo",
                second: "No, mejor no."
            )
        case "Viajes":
            DefaultAnswers(
                questionPlaceholder: "Ej. ¿Me escapo a Roma este finde?",
                answer1Placeholder: "Ej. Sí, hazlo.",
                answer2Placeholder: "Ej. No, esta vez no",
                first: "Sí, hazlo.",
                second: "No, esta vez no"
            )
        case "Otro":
            DefaultAnswers(
                questionPlaceholder: "Ej. ¿Me apunto a clases de baile?",
                answer1Placeholder: "Ej. Sí, hazlo.",
                answer2Placeholder: "Ej. No, no lo hagas",
                first: "Sí, hazlo.",
                second: "No, no lo hagas"
            )
        default:
            DefaultAnswers(
                questionPlaceholder: "Ej. ¿Me compro estas zapatillas?",
                answer1Placeholder: "Ej. Sí, cómpratelo",
                answer2Placeholder: "Ej. No, no te lo compres",
                first: "Sí, cómpratelo",
                second: "No, no te lo compres"
            )
        }
    }

    var parsedPrice: Double? {
        let trimmedPrice = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrice.isEmpty else { return nil }
        let normalizedPrice = trimmedPrice.replacingOccurrences(of: ",", with: ".")
        guard let price = Double(normalizedPrice), price.isFinite else { return nil }
        return price
    }

    var questionValidationMessage: String? {
        guard draft.question.count > CapriceDraft.maxQuestionLength else { return nil }
        return "La pregunta no puede superar \(CapriceDraft.maxQuestionLength) caracteres."
    }

    var answer1ValidationMessage: String? {
        guard draft.answer1.count > CapriceDraft.maxOptionLength else { return nil }
        return "La opción no puede superar \(CapriceDraft.maxOptionLength) caracteres."
    }

    var answer2ValidationMessage: String? {
        guard draft.answer2.count > CapriceDraft.maxOptionLength else { return nil }
        return "La opción no puede superar \(CapriceDraft.maxOptionLength) caracteres."
    }

    var priceValidationMessage: String? {
        let trimmedPrice = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrice.isEmpty else { return nil }
        guard let price = parsedPrice else {
            return "Escribe un precio válido, por ejemplo 49,99."
        }
        guard price >= 0 else { return "El precio no puede ser negativo." }
        guard price <= CapriceDraft.maxPrice else {
            return "El precio no puede superar 1.000.000 €."
        }
        return nil
    }

    var canSave: Bool {
        guard !isSaving, !isPreparingImage, !isPreparingNearbyLocation else { return false }
        guard priceValidationMessage == nil else { return false }
        do {
            try validator.validate(draft)
            return true
        } catch {
            return false
        }
    }

    func setNearbyDiscoveryEnabled(_ enabled: Bool) async {
        guard !isSaving, !isPreparingNearbyLocation else { return }
        nearbyLocationErrorMessage = nil

        guard enabled else {
            isNearbyDiscoveryEnabled = false
            nearbyCell = nil
            return
        }

        guard let locationRepository else {
            nearbyLocationErrorMessage = "La ubicación no está disponible en esta pantalla."
            return
        }

        isPreparingNearbyLocation = true
        defer { isPreparingNearbyLocation = false }

        do {
            let location = try await locationRepository.currentApproximateLocation()
            try Task.checkCancellation()
            let cellID = NearbyCellGrid.cellID(for: location)
            nearbyCell = cellID
            locationCell = cellID
            isNearbyDiscoveryEnabled = true
        } catch DeviceLocationError.permissionDenied {
            guard !Task.isCancelled else { return }
            nearbyLocationErrorMessage = "Permite la ubicación mientras usas la app para publicar en General."
        } catch {
            guard !Task.isCancelled else { return }
            nearbyLocationErrorMessage = "No se pudo obtener tu ubicación aproximada. Inténtalo de nuevo."
        }
    }

    func preparePrivateLocationIfAuthorized() async {
        guard locationCell == nil,
              locationRepository?.authorizationStatus == .authorized,
              let locationRepository else { return }
        do {
            let location = try await locationRepository.currentApproximateLocation()
            try Task.checkCancellation()
            locationCell = NearbyCellGrid.cellID(for: location)
        } catch is CancellationError {
            // La preparación privada no debe bloquear el formulario.
        } catch {
            // Amigos puede usar users/{uid}.locationCell como respaldo.
        }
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

    func save(visibleToUserIDs: [String]? = nil) async {
        guard canSave else { return }

        successMessage = nil
        errorMessage = nil

        guard let userID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión antes de guardar un capricho."
            return
        }

        let draft = draft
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
                question: draft.question,
                answer1: draft.answer1,
                answer2: draft.answer2,
                userID: userID,
                imageURL: imageURL,
                price: parsedPrice,
                visibleToUserIDs: visibleToUserIDs,
                nearbyCell: isNearbyDiscoveryEnabled ? nearbyCell : nil,
                locationCell: locationCell ?? nearbyCell
            )

            createdCaprice = caprice
            successMessage = "Capricho guardado en la nube."
            question = ""
            let defaults = Self.defaultAnswers(for: "Compra")
            answer1 = defaults.first
            answer2 = defaults.second
            priceText = ""
            type = "Compra"
            isNearbyDiscoveryEnabled = false
            nearbyCell = nil
            nearbyLocationErrorMessage = nil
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
            let firestoreError = error as NSError
            if firestoreError.domain == FirestoreErrorDomain,
               firestoreError.code == FirestoreErrorCode.permissionDenied.rawValue {
                errorMessage = "No se pudo publicar. Comprueba la fecha y hora automáticas del móvil. Si son correctas, revisa los permisos."
            } else {
                errorMessage = "No se pudo guardar el capricho: \(error.localizedDescription)"
            }
        }
    }
}
