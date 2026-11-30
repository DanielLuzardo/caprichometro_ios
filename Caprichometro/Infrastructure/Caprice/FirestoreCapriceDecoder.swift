import CoreFoundation
import FirebaseFirestore
import Foundation

enum FirestoreCapriceDecoder {
    static func decode(
        id: String,
        data: [String: Any],
        requireValidTimestamp: Bool = true,
        expectedUserID: String? = nil,
        requireNonEmptyNearbyCell: Bool = false
    ) -> Caprice? {
        decodeFields(
            id: id,
            data: data,
            requireValidTimestamp: requireValidTimestamp,
            requireUserID: true,
            expectedUserID: expectedUserID,
            requireNonEmptyNearbyCell: requireNonEmptyNearbyCell
        )
    }

    /// Feed reads tolerate legacy timestamp representations but skip documents
    /// that cannot be shown because their question or options are missing.
    static func decodePermissive(id: String, data: [String: Any]) -> Caprice? {
        decodeFields(
            id: id,
            data: data,
            requireValidTimestamp: false,
            requireUserID: false,
            expectedUserID: nil,
            requireNonEmptyNearbyCell: false
        )
    }

    private static func decodeFields(
        id: String,
        data: [String: Any],
        requireValidTimestamp: Bool,
        requireUserID: Bool,
        expectedUserID: String?,
        requireNonEmptyNearbyCell: Bool
    ) -> Caprice? {
        let userID = trimmedString(data["userId"]) ?? ""
        guard (!requireUserID || !userID.isEmpty),
              expectedUserID == nil || userID == expectedUserID,
              let question = trimmedString(data["question"]), !question.isEmpty,
              let answer1 = trimmedString(data["answer1"]), !answer1.isEmpty,
              let answer2 = trimmedString(data["answer2"]), !answer2.isEmpty else {
            return nil
        }

        let timestamp = timestampMilliseconds(data["timestamp"]) ?? 0
        if requireValidTimestamp {
            guard timestamp > 0,
                  timestamp <= Int64.max - 300_000 else {
                return nil
            }
        }

        let nearbyCell = trimmedString(data["nearbyCell"])
        if requireNonEmptyNearbyCell {
            guard let nearbyCell else { return nil }
        }

        let visibleToUserIDs = ((data["visibleToUserIds"] as? [Any]) ?? [])
            .compactMap { trimmedString($0) }
            .reduce(into: [String]()) { result, userID in
                if !result.contains(userID) { result.append(userID) }
            }
        let imageURL = data["imageUrl"] as? String ?? ""
        let hasImage = boolean(data["hasImage"])
            ?? !imageURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let rawPrice = number(data["price"])?.doubleValue
        let price = rawPrice.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        let rawFinalDecision = number(data["finalDecision"])?.intValue
        let finalDecision = rawFinalDecision.flatMap { $0 == 1 || $0 == 2 ? $0 : nil }

        return Caprice(
            id: id,
            userID: userID,
            type: trimmedString(data["type"]) ?? "Compra",
            question: question,
            answer1: answer1,
            answer2: answer2,
            price: price,
            timestamp: timestamp,
            imageURL: imageURL,
            hasImage: hasImage,
            visibleToUserIDs: visibleToUserIDs,
            nearbyCell: nearbyCell,
            locationCell: trimmedString(data["locationCell"]),
            finalDecision: finalDecision,
            finalDecisionAt: timestampMilliseconds(
                data["finalDecisionAt"],
                allowNumericString: false
            )
        )
    }

    private static func trimmedString(_ value: Any?) -> String? {
        guard let value = value as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func number(_ value: Any?) -> NSNumber? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return nil
        }
        return number
    }

    private static func boolean(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else {
            return nil
        }
        return number.boolValue
    }

    private static func timestampMilliseconds(
        _ value: Any?,
        allowNumericString: Bool = true
    ) -> Int64? {
        if let timestamp = value as? Timestamp {
            let (wholeSeconds, secondsOverflow) = timestamp.seconds
                .multipliedReportingOverflow(by: 1_000)
            guard !secondsOverflow else { return nil }
            let milliseconds = Int64(timestamp.nanoseconds / 1_000_000)
            let (result, millisecondsOverflow) = wholeSeconds
                .addingReportingOverflow(milliseconds)
            return millisecondsOverflow ? nil : result
        }

        if let number = number(value) {
            let rawValue = number.doubleValue
            guard rawValue.isFinite,
                  rawValue >= Double(Int64.min),
                  rawValue < Double(Int64.max) else {
                return nil
            }
            return Int64(rawValue)
        }

        if allowNumericString, let string = value as? String {
            return Int64(string)
        }

        return nil
    }
}
