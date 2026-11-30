import Foundation

enum FirestoreCapriceDecoder {
    static func decode(
        id: String,
        data: [String: Any],
        requireValidTimestamp: Bool = true,
        expectedUserID: String? = nil,
        requireNonEmptyQuestion: Bool = false,
        requireNonEmptyNearbyCell: Bool = false
    ) -> Caprice? {
        guard let userID = data["userId"] as? String,
              !userID.isEmpty,
              expectedUserID == nil || userID == expectedUserID,
              let type = data["type"] as? String,
              let question = data["question"] as? String,
              !requireNonEmptyQuestion || !question.isEmpty,
              let answer1 = data["answer1"] as? String,
              let answer2 = data["answer2"] as? String else {
            return nil
        }

        let timestamp = data["timestamp"] as? Int64 ?? 0
        if requireValidTimestamp {
            guard data["timestamp"] is Int64,
                  timestamp > 0,
                  timestamp <= Int64.max - 300_000 else {
                return nil
            }
        }

        let nearbyCell = data["nearbyCell"] as? String
        if requireNonEmptyNearbyCell {
            guard let nearbyCell, !nearbyCell.isEmpty else { return nil }
        }

        let rawVisibleToUserIDs = data["visibleToUserIds"]
        let visibleToUserIDs = rawVisibleToUserIDs == nil
            ? []
            : (rawVisibleToUserIDs as? [String] ?? [userID])

        let imageURL = data["imageUrl"] as? String ?? ""
        let hasImage = (data["hasImage"] as? Bool ?? false) || !imageURL.isEmpty

        return Caprice(
            id: id,
            userID: userID,
            type: type,
            question: question,
            answer1: answer1,
            answer2: answer2,
            price: data["price"] as? Double,
            timestamp: timestamp,
            imageURL: imageURL,
            hasImage: hasImage,
            visibleToUserIDs: visibleToUserIDs,
            nearbyCell: nearbyCell,
            locationCell: data["locationCell"] as? String,
            finalDecision: data["finalDecision"] as? Int,
            finalDecisionAt: data["finalDecisionAt"] as? Int64
        )
    }

    static func decodePermissive(id: String, data: [String: Any]) -> Caprice {
        let userID = data["userId"] as? String ?? ""
        let rawVisibleToUserIDs = data["visibleToUserIds"]
        let visibleToUserIDs = rawVisibleToUserIDs == nil
            ? []
            : (rawVisibleToUserIDs as? [String] ?? [userID])
        let imageURL = data["imageUrl"] as? String ?? ""
        let hasImage = (data["hasImage"] as? Bool ?? false) || !imageURL.isEmpty

        return Caprice(
            id: id,
            userID: userID,
            type: data["type"] as? String ?? "",
            question: data["question"] as? String ?? "",
            answer1: data["answer1"] as? String ?? "",
            answer2: data["answer2"] as? String ?? "",
            price: data["price"] as? Double,
            timestamp: data["timestamp"] as? Int64 ?? 0,
            imageURL: imageURL,
            hasImage: hasImage,
            visibleToUserIDs: visibleToUserIDs,
            nearbyCell: data["nearbyCell"] as? String,
            locationCell: data["locationCell"] as? String,
            finalDecision: data["finalDecision"] as? Int,
            finalDecisionAt: data["finalDecisionAt"] as? Int64
        )
    }
}
