import Foundation

enum ReportCapriceUseCaseError: Error {
    case invalidData
    case cannotReportOwnCaprice
}

@MainActor
struct ReportCapriceUseCase {
    static let maximumDetailsLength = 200

    private let repository: any CapriceReportRepository

    init(repository: any CapriceReportRepository) {
        self.repository = repository
    }

    func execute(
        capriceID: String,
        capriceOwnerUserID: String,
        reporterUserID: String,
        reason: CapriceReportReason,
        details: String
    ) async throws {
        guard !capriceID.isEmpty,
              !capriceOwnerUserID.isEmpty,
              !reporterUserID.isEmpty else {
            throw ReportCapriceUseCaseError.invalidData
        }
        guard capriceOwnerUserID != reporterUserID else {
            throw ReportCapriceUseCaseError.cannotReportOwnCaprice
        }

        let cleanDetails = String(
            details.trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(Self.maximumDetailsLength)
        )
        try await repository.reportCaprice(
            capriceID: capriceID,
            capriceOwnerUserID: capriceOwnerUserID,
            reporterUserID: reporterUserID,
            reason: reason,
            details: cleanDetails
        )
    }

    func loadReportedCapriceIDs(for reporterUserID: String) async -> Set<String> {
        guard !reporterUserID.isEmpty else { return [] }
        do {
            return try await repository.getReportedCapriceIDs(for: reporterUserID)
        } catch {
            return repository.cachedReportedCapriceIDs(for: reporterUserID)
        }
    }

    func cachedReportedCapriceIDs(for reporterUserID: String) -> Set<String> {
        repository.cachedReportedCapriceIDs(for: reporterUserID)
    }
}
