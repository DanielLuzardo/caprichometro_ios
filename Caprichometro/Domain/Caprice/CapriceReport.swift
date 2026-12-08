import Foundation

enum CapriceReportReason: String, CaseIterable, Equatable, Hashable, Identifiable, Sendable {
    case spam
    case offensive
    case inappropriate
    case other

    var id: String { rawValue }
}

@MainActor
protocol CapriceReportRepository: AnyObject {
    func reportCaprice(
        capriceID: String,
        capriceOwnerUserID: String,
        reporterUserID: String,
        reason: CapriceReportReason,
        details: String
    ) async throws

    func getReportedCapriceIDs(for reporterUserID: String) async throws -> Set<String>
    func cachedReportedCapriceIDs(for reporterUserID: String) -> Set<String>
}
