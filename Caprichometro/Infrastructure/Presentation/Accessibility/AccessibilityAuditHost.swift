#if DEBUG
import SwiftUI

enum AccessibilityAuditScenario: String {
    case feed, create, activePoll, result, profile, edit, report

    static var requested: Self? {
        ProcessInfo.processInfo.environment["CAPRICHOMETRO_ACCESSIBILITY_SCENARIO"]
            .flatMap(Self.init(rawValue:))
    }
}

@MainActor
private final class AccessibilityAuditPlaceNameRepository: ApproximatePlaceNameRepository {
    func placeName(for location: ApproximateLocation) async throws -> String? { nil }
}

@MainActor
private final class AccessibilityAuditLocationRepository: DeviceLocationRepository {
    var authorizationStatus: DeviceLocationAuthorizationStatus { .notDetermined }

    func currentApproximateLocation() async throws -> ApproximateLocation {
        throw DeviceLocationError.locationUnavailable
    }
}

struct AccessibilityAuditHost: View {
    let scenario: AccessibilityAuditScenario
    @State private var showsSheet = false

    private var caprice: Caprice {
        Caprice(
            id: "accessibility-audit-caprice",
            userID: scenario == .activePoll ? "preview-friend" : "preview-user",
            type: "Compra",
            question: "¿Me compro estas zapatillas?",
            answer1: "Sí, cómpratelas",
            answer2: "No, mejor ahorra",
            timestamp: Int64(Date().addingTimeInterval(scenario == .result ? -600 : -30)
                .timeIntervalSince1970 * 1_000),
            nearbyCell: scenario == .activePoll ? "v1_2608_3525" : nil
        )
    }

    var body: some View {
        content
            .environment(\.locale, Locale(identifier: "es_ES"))
            .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        switch scenario {
        case .feed:
            CapriceFeedPreviewHost()
        case .create:
            makeCreateCapricePreview()
        case .activePoll, .result:
            let sample = caprice
            NavigationStack {
                ActivePollView(
                    caprice: sample,
                    authorUsername: scenario == .activePoll ? "lucia" : nil,
                    viewModel: previewPollViewModel(sample, currentUserID: "preview-user"),
                    placeNameViewModel: makeAuditPlaceNameViewModel(),
                    onOpenOwnProfile: {}
                )
            }
            .environment(UserAvatarStore(isEnabled: false))
        case .profile:
            makeProfileMemoriesPreview()
        case .edit, .report:
            Color.black.ignoresSafeArea()
                .onAppear { showsSheet = true }
                .sheet(isPresented: $showsSheet) {
                    if scenario == .edit {
                        EditCapriceSheet(caprice: caprice, isSaving: false, errorMessage: nil) {
                            _, _, _, _, _ in false
                        }
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                    } else {
                        CapriceReportSheet(
                            caprice: caprice,
                            authorUsername: "lucia",
                            reporterUserID: "preview-reporter",
                            onSubmit: { _, _, _ in false },
                            onReported: {},
                            onBlockAuthor: { false }
                        )
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                    }
                }
        }
    }

    @MainActor
    private func makeAuditPlaceNameViewModel() -> ApproximatePlaceNameViewModel {
        let placeNameRepository = AccessibilityAuditPlaceNameRepository()
        let locationRepository = AccessibilityAuditLocationRepository()
        return ApproximatePlaceNameViewModel(
            useCase: GetApproximatePlaceNameUseCase(repository: placeNameRepository),
            locationRepository: locationRepository
        )
    }
}
#endif
