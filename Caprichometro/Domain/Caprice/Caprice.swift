//
//  Caprice.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import Foundation

struct Caprice: Identifiable, Hashable, Sendable {
    let id: String
    let userID: String
    let type: String
    let question: String
    let answer1: String
    let answer2: String
    let price: Double?
    let timestamp: Int64
    let imageURL: String
    let hasImage: Bool
    let visibleToUserIDs: [String]
    let nearbyCell: String?
    let locationCell: String?
    let finalDecision: Int?
    let finalDecisionAt: Int64?

    init(
        id: String,
        userID: String,
        type: String,
        question: String,
        answer1: String,
        answer2: String,
        price: Double? = nil,
        timestamp: Int64,
        imageURL: String = "",
        hasImage: Bool? = nil,
        visibleToUserIDs: [String] = [],
        nearbyCell: String? = nil,
        locationCell: String? = nil,
        finalDecision: Int? = nil,
        finalDecisionAt: Int64? = nil
    ) {
        self.id = id
        self.userID = userID
        self.type = type
        self.question = question
        self.answer1 = answer1
        self.answer2 = answer2
        self.price = price
        self.timestamp = timestamp
        self.imageURL = imageURL
        self.hasImage = hasImage ?? !imageURL.isEmpty
        self.visibleToUserIDs = visibleToUserIDs
        self.nearbyCell = nearbyCell
        self.locationCell = locationCell
        self.finalDecision = finalDecision
        self.finalDecisionAt = finalDecisionAt
    }

    var expirationTimestamp: Int64 {
        timestamp + 5 * 60 * 1_000
    }

    func effectiveDistanceCell(authorLocationCell: String? = nil) -> String? {
        [locationCell, nearbyCell, authorLocationCell]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    func isVisible(to viewerUserID: String) -> Bool {
        guard !viewerUserID.isEmpty else { return false }
        guard viewerUserID != userID else { return true }
        // A nearby cell is written only when the author explicitly publishes to General.
        if nearbyCell?.isEmpty == false { return true }
        // Una lista ausente o vacía conserva la visibilidad de los documentos antiguos.
        return visibleToUserIDs.isEmpty || visibleToUserIDs.contains(viewerUserID)
    }

    func isVisibleInFriendsFeed(to viewerUserID: String) -> Bool {
        guard !viewerUserID.isEmpty else { return false }
        guard viewerUserID != userID else { return true }
        // Publicar en General no amplía la audiencia que el autor eligió para Amigos.
        // Los documentos antiguos sin lista mantienen la visibilidad entre amigos.
        return visibleToUserIDs.isEmpty || visibleToUserIDs.contains(viewerUserID)
    }
}


extension Caprice {
    final class Builder {
        private var id = ""
        private var userID = ""
        private var type = "Compra"
        private var question = ""
        private var answer1 = ""
        private var answer2 = ""
        private var price: Double?
        private var imageURL = ""
        private var visibleToUserIDs: [String] = []
        private var nearbyCell: String?
        private var locationCell: String?
        private var timestamp = Int64(Date().timeIntervalSince1970 * 1_000)

        @discardableResult
        func setID(_ id: String) -> Builder {
            self.id = id
            return self
        }

        @discardableResult
        func setUserID(_ userID: String) -> Builder {
            self.userID = userID
            return self
        }

        @discardableResult
        func setType(_ type: String) -> Builder {
            self.type = type
            return self
        }

        @discardableResult
        func setQuestion(_ question: String) -> Builder {
            self.question = question
            return self
        }

        @discardableResult
        func setOptions(_ answer1: String, _ answer2: String) -> Builder {
            self.answer1 = answer1
            self.answer2 = answer2
            return self
        }

        @discardableResult
        func setPrice(_ price: Double?) -> Builder {
            self.price = price
            return self
        }

        @discardableResult
        func setImageURL(_ imageURL: String) -> Builder {
            self.imageURL = imageURL
            return self
        }

        @discardableResult
        func setVisibleToUserIDs(_ visibleToUserIDs: [String]) -> Builder {
            self.visibleToUserIDs = visibleToUserIDs
            return self
        }

        @discardableResult
        func setNearbyCell(_ nearbyCell: String?) -> Builder {
            self.nearbyCell = nearbyCell
            return self
        }

        @discardableResult
        func setLocationCell(_ locationCell: String?) -> Builder {
            self.locationCell = locationCell
            return self
        }

        @discardableResult
        func setTimestamp(_ timestamp: Int64) -> Builder {
            self.timestamp = timestamp
            return self
        }

        func build() throws -> Caprice {
            let draft = CapriceDraft(question: question, answer1: answer1, answer2: answer2)
            try CapriceValidators.makeChain().validate(draft)
            if let price, !price.isFinite || price < 0 || price > CapriceDraft.maxPrice {
                throw CapriceValidationError.invalidPrice
            }
            return Caprice(
                id: id, userID: userID, type: type,
                question: draft.question, answer1: draft.answer1, answer2: draft.answer2,
                price: price,
                timestamp: timestamp,
                imageURL: imageURL,
                visibleToUserIDs: visibleToUserIDs,
                nearbyCell: nearbyCell,
                locationCell: locationCell
            )
        }
    }
}
