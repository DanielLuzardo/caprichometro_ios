//
//  CapriceUseCase.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import Foundation

@MainActor
struct SaveCapriceUseCase {
    private let repository: any CapriceRepository

    init(repository: any CapriceRepository) {
        self.repository = repository
    }

    func execute(
        type: String,
        question: String,
        answer1: String,
        answer2: String,
        userID: String,
        imageURL: String = "",
        price: Double? = nil,
        visibleToUserIDs selectedUserIDs: [String]? = nil,
        nearbyCell: String? = nil,
        locationCell: String? = nil
    ) async throws -> Caprice {
        let visibilityList: [String]
        if let selectedUserIDs {
            visibilityList = Array(Set([userID] + selectedUserIDs.filter { !$0.isEmpty })).sorted()
        } else {
            // Nil preserves the old behavior for existing callers and legacy data.
            visibilityList = []
        }
        let builder = Caprice.Builder()
            .setUserID(userID)
            .setType(type)
            .setQuestion(question)
            .setOptions(answer1, answer2)
            .setImageURL(imageURL)
            .setPrice(price)
            .setVisibleToUserIDs(visibilityList)
            .setNearbyCell(nearbyCell)
            .setLocationCell(locationCell)
        let caprice = try builder.build()
        let documentID = try await repository.save(caprice)
        return try builder.setID(documentID).build()
    }
}

enum UpdateCapriceUseCaseError: Error {
    case notAuthor
    case pollClosed
    case hasVotes
}

@MainActor
struct UpdateCapriceUseCase {
    private let repository: any CapriceRepository
    private let voteRepository: any VoteRepository
    private let notificationRepository: (any CapriceNotificationRepository)?
    private let currentUserIDProvider: @MainActor () -> String?

    init(
        repository: any CapriceRepository,
        voteRepository: any VoteRepository,
        notificationRepository: (any CapriceNotificationRepository)? = nil,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.repository = repository
        self.voteRepository = voteRepository
        self.notificationRepository = notificationRepository
        self.currentUserIDProvider = currentUserIDProvider
    }

    func execute(
        caprice: Caprice,
        type: String,
        question: String,
        answer1: String,
        answer2: String,
        price: Double?
    ) async throws -> Caprice {
        guard currentUserIDProvider() == caprice.userID else {
            throw UpdateCapriceUseCaseError.notAuthor
        }
        guard Int64(Date().timeIntervalSince1970 * 1_000) < caprice.expirationTimestamp else {
            throw UpdateCapriceUseCaseError.pollClosed
        }

        let currentVotes = try await voteRepository.getVotes(capriceID: caprice.id)
        try Task.checkCancellation()
        guard currentVotes.isEmpty else { throw UpdateCapriceUseCaseError.hasVotes }

        let draft = CapriceDraft(question: question, answer1: answer1, answer2: answer2)
        try CapriceValidators.makeChain().validate(draft)
        if let price, !price.isFinite || price < 0 || price > CapriceDraft.maxPrice {
            throw CapriceValidationError.invalidPrice
        }

        let updatedCaprice = Caprice(
            id: caprice.id,
            userID: caprice.userID,
            type: type,
            question: draft.question,
            answer1: draft.answer1,
            answer2: draft.answer2,
            price: price,
            timestamp: caprice.timestamp,
            imageURL: caprice.imageURL,
            hasImage: caprice.hasImage,
            visibleToUserIDs: caprice.visibleToUserIDs,
            nearbyCell: caprice.nearbyCell,
            locationCell: caprice.locationCell,
            finalDecision: caprice.finalDecision,
            finalDecisionAt: caprice.finalDecisionAt,
        )
        try await repository.updateCaprice(updatedCaprice)
        if let notificationRepository {
            do {
                try await notificationRepository.schedulePollExpiration(for: updatedCaprice)
            } catch {
                print("[CapriceNotifications] Could not refresh the edited caprice reminder: \(error.localizedDescription)")
            }
        }
        return updatedCaprice
    }
}

enum DeleteCapriceUseCaseError: Error {
    case notAuthor
    case missingCapriceID
}

@MainActor
struct DeleteCapriceUseCase {
    private let repository: any CapriceRepository
    private let notificationRepository: (any CapriceNotificationRepository)?
    private let currentUserIDProvider: @MainActor () -> String?

    init(
        repository: any CapriceRepository,
        notificationRepository: (any CapriceNotificationRepository)? = nil,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.repository = repository
        self.notificationRepository = notificationRepository
        self.currentUserIDProvider = currentUserIDProvider
    }

    func execute(capriceID: String, ownerID: String) async throws {
        guard !capriceID.isEmpty else { throw DeleteCapriceUseCaseError.missingCapriceID }
        guard currentUserIDProvider() == ownerID else {
            throw DeleteCapriceUseCaseError.notAuthor
        }
        try await repository.deleteCaprice(id: capriceID, ownerID: ownerID)
        notificationRepository?.cancelCapriceNotifications(capriceID: capriceID)
    }
}
