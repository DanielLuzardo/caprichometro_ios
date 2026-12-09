#if DEBUG
import SwiftUI

enum AccessibilityAuditScenario: String {
    case feed, create, activePoll, result, profile, edit, report

    static var requested: Self? {
        ProcessInfo.processInfo.environment["CAPRICHOMETRO_ACCESSIBILITY_SCENARIO"]
            .flatMap(Self.init(rawValue:))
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
}

/// In-memory profile source for screens opened by the accessibility audit.
/// The audit intentionally runs without Firebase configured, so its UI graph
/// must not reach the production profile composition.
@MainActor
private final class AccessibilityAuditProfileRepository: UserProfileRepository {
    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findByUsername(_ username: String) async throws -> UserProfile? { nil }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] { [] }
    func save(_ profile: UserProfile) async throws {}
    func findByID(_ userID: String) async throws -> UserProfile? { nil }
    func deleteProfile(for userID: String) async throws {}
    func updateBiography(_ biography: String, for userID: String) async throws {}
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {}
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {}
}

@MainActor
private final class AccessibilityAuditCommentRepository: CapriceCommentRepository {
    func observe(capriceID: String, limit: Int?) -> AsyncThrowingStream<[CapriceComment], Error> {
        AsyncThrowingStream { continuation in
            continuation.yield([])
            continuation.finish()
        }
    }

    func observeNewComments(
        for capriceOwnerUserID: String,
        since date: Date
    ) -> AsyncThrowingStream<[CapriceComment], Error> {
        AsyncThrowingStream { continuation in continuation.finish() }
    }

    func add(capriceID: String, userID: String, username: String, text: String) async throws {}
    func delete(capriceID: String, commentID: String, userID: String) async throws {}
}

@MainActor
func makeAccessibilityAuditPollVotersViewModel() -> PollVotersViewModel {
    PollVotersViewModel(
        getUserProfileUseCase: GetUserProfileUseCase(
            repository: AccessibilityAuditProfileRepository()
        )
    )
}

@MainActor
func makeAccessibilityAuditCommentsViewModel(capriceID: String) -> CapriceCommentsViewModel {
    let repository = AccessibilityAuditCommentRepository()
    return CapriceCommentsViewModel(
        capriceID: capriceID,
        observeComments: ObserveCapriceCommentsUseCase(repository: repository),
        postComment: PostCapriceCommentUseCase(
            repository: repository,
            getProfile: GetUserProfileUseCase(repository: AccessibilityAuditProfileRepository())
        ),
        deleteComment: DeleteCapriceCommentUseCase(repository: repository),
        currentUserID: { nil },
        isPreview: true
    )
}
#endif
