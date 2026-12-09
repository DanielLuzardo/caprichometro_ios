import Observation
import SwiftUI

struct PollVoter: Identifiable, Equatable {
    let vote: Vote
    let profile: UserProfile?

    var id: String { vote.voterID }
}

@MainActor
@Observable
final class PollVotersViewModel {
    private(set) var voters: [PollVoter] = []
    private(set) var previewProfiles: [String: UserProfile] = [:]
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let getUserProfileUseCase: GetUserProfileUseCase
    @ObservationIgnored private var profileCache: [String: UserProfile] = [:]
    @ObservationIgnored private var missingProfileIDs = Set<String>()
    @ObservationIgnored private var loadVersion = 0

    init(getUserProfileUseCase: GetUserProfileUseCase) {
        self.getUserProfileUseCase = getUserProfileUseCase
    }

    func loadPreviewProfiles(votes: [Vote], knownProfiles: [UserProfile]) async {
        loadVersion += 1
        let version = loadVersion
        cache(knownProfiles)

        let firstVoterIDs = Array(Set(votes
            .filter { $0.option == 1 || $0.option == 2 }
            .sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp > $1.timestamp }
                return $0.voterID < $1.voterID
            }
            .map(\.voterID)
            .prefix(4)))

        for userID in firstVoterIDs where profileCache[userID] == nil && !missingProfileIDs.contains(userID) {
            do {
                let profile = try await getUserProfileUseCase.execute(userID: userID)
                try Task.checkCancellation()
                guard version == loadVersion else { return }
                profileCache[userID] = profile
                previewProfiles[userID] = profile
            } catch is CancellationError {
                return
            } catch GetUserProfileError.profileNotFound {
                missingProfileIDs.insert(userID)
            } catch UserProfileRepositoryError.invalidUserProfileData {
                missingProfileIDs.insert(userID)
            } catch {
                guard version == loadVersion else { return }
                errorMessage = "No se pudieron cargar algunos perfiles."
            }
        }
    }

    func load(votes: [Vote], knownProfiles: [UserProfile]) async {
        loadVersion += 1
        let version = loadVersion
        let validVotes = votes.filter { $0.option == 1 || $0.option == 2 }

        cache(knownProfiles)

        let voterIDs = Set(validVotes.map(\.voterID))
        let cachedProfileIDs = Set(profileCache.keys)
        let missingIDs = voterIDs.subtracting(cachedProfileIDs).subtracting(missingProfileIDs)
        isLoading = !missingIDs.isEmpty
        errorMessage = nil
        defer {
            if version == loadVersion {
                isLoading = false
            }
        }

        for userID in missingIDs.sorted() {
            do {
                let profile = try await getUserProfileUseCase.execute(userID: userID)
                try Task.checkCancellation()
                guard version == loadVersion else { return }
                profileCache[userID] = profile
            } catch is CancellationError {
                return
            } catch GetUserProfileError.profileNotFound {
                missingProfileIDs.insert(userID)
            } catch UserProfileRepositoryError.invalidUserProfileData {
                missingProfileIDs.insert(userID)
            } catch {
                guard version == loadVersion else { return }
                errorMessage = "No se pudieron cargar algunos perfiles."
            }
        }

        guard !Task.isCancelled, version == loadVersion else { return }
        voters = validVotes.sorted {
            if $0.timestamp != $1.timestamp { return $0.timestamp > $1.timestamp }
            return $0.voterID < $1.voterID
        }.map { vote in
            PollVoter(vote: vote, profile: profileCache[vote.voterID])
        }
    }

    private func cache(_ profiles: [UserProfile]) {
        for profile in profiles {
            profileCache[profile.id] = profile
            previewProfiles[profile.id] = profile
            missingProfileIDs.remove(profile.id)
        }
    }
}

struct PollVotersButton: View {
    let votes: [Vote]
    let answer1: String
    let answer2: String

    @Environment(FriendRequestsViewModel.self) private var friendships: FriendRequestsViewModel?
    @State private var showsVoters = false
    @State private var viewModel: PollVotersViewModel

    init(votes: [Vote], answer1: String, answer2: String) {
        self.votes = votes
        self.answer1 = answer1
        self.answer2 = answer2
#if DEBUG
        if AccessibilityAuditScenario.requested != nil {
            _viewModel = State(initialValue: makeAccessibilityAuditPollVotersViewModel())
        } else {
            _viewModel = State(initialValue: UserProfileComposition.makePollVotersViewModel())
        }
#else
        _viewModel = State(initialValue: UserProfileComposition.makePollVotersViewModel())
#endif
    }

    private var knownProfilesByID: [String: UserProfile] {
        (friendships?.friends ?? []).reduce(into: [:]) { profiles, friend in
            profiles[friend.id] = friend
        }
    }

    private var orderedVotes: [Vote] {
        votes.filter { $0.option == 1 || $0.option == 2 }.sorted {
            if $0.timestamp != $1.timestamp { return $0.timestamp > $1.timestamp }
            return $0.voterID < $1.voterID
        }
    }

    var body: some View {
        Group {
            if !orderedVotes.isEmpty {
                Button {
                    showsVoters = true
                } label: {
                    HStack(spacing: 12) {
                        HStack(spacing: -9) {
                            ForEach(Array(orderedVotes.prefix(4)), id: \.voterID) { vote in
                                PollVoterAvatar(
                                    userID: vote.voterID,
                                    profile: viewModel.previewProfiles[vote.voterID]
                                        ?? knownProfilesByID[vote.voterID],
                                    size: 30
                                )
                                .overlay {
                                    Circle().strokeBorder(ProfileStyle.background, lineWidth: 2)
                                }
                            }
                        }

                        Text(orderedVotes.count == 1 ? "Ver quién votó" : "Ver quiénes votaron")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)

                        Spacer(minLength: 4)
                        Text("\(orderedVotes.count)")
                            .font(.system(size: 13, weight: .bold).monospacedDigit())
                            .foregroundStyle(ProfileStyle.lime)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ProfileStyle.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ver los \(orderedVotes.count) votos")
                .sheet(isPresented: $showsVoters) {
                    PollVotersSheet(
                        votes: orderedVotes,
                        knownProfiles: friendships?.friends ?? [],
                        answer1: answer1,
                        answer2: answer2,
                        viewModel: viewModel
                    )
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }
        }
        .task(id: previewLoadID) {
            await viewModel.loadPreviewProfiles(
                votes: orderedVotes,
                knownProfiles: friendships?.friends ?? []
            )
        }
    }

    private var previewLoadID: String {
        let voterIDs = orderedVotes.prefix(4)
            .map { "\($0.voterID):\($0.timestamp)" }
            .joined(separator: ",")
        let profileIDs = (friendships?.friends ?? [])
            .map { "\($0.id):\($0.username)" }
            .sorted()
            .joined(separator: ",")
        return "\(voterIDs)|\(profileIDs)"
    }
}

private struct PollVotersSheet: View {
    let votes: [Vote]
    let knownProfiles: [UserProfile]
    let answer1: String
    let answer2: String
    let viewModel: PollVotersViewModel
    @Environment(\.dismiss) private var dismiss

    init(
        votes: [Vote],
        knownProfiles: [UserProfile],
        answer1: String,
        answer2: String,
        viewModel: PollVotersViewModel
    ) {
        self.votes = votes
        self.knownProfiles = knownProfiles
        self.answer1 = answer1
        self.answer2 = answer2
        self.viewModel = viewModel
    }

    private var loadID: String {
        let voterIDs = votes
            .map { "\($0.voterID):\($0.option)" }
            .sorted()
            .joined(separator: ",")
        let profileIDs = knownProfiles
            .map { "\($0.id):\($0.username)" }
            .sorted()
            .joined(separator: ",")
        return "\(voterIDs)|\(profileIDs)"
    }

    private var optionAVoters: [PollVoter] {
        viewModel.voters.filter { $0.vote.option == 1 }
    }

    private var optionBVoters: [PollVoter] {
        viewModel.voters.filter { $0.vote.option == 2 }
    }

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.voters.isEmpty && viewModel.isLoading {
                    ProgressView("Cargando votos…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.voters.isEmpty {
                    ContentUnavailableView(
                        "Todavía no hay votos",
                        systemImage: "person.2",
                        description: Text("Los votos aparecerán aquí cuando alguien opine.")
                    )
                } else {
                    List {
                        if let errorMessage = viewModel.errorMessage {
                            Text(AppLanguage.localized(errorMessage))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        Section("Votaron «\(answer1)» (\(optionAVoters.count))") {
                            if optionAVoters.isEmpty {
                                emptyOptionRow
                            } else {
                                ForEach(optionAVoters) { voter in
                                    voterRow(voter)
                                }
                            }
                        }

                        Section("Votaron «\(answer2)» (\(optionBVoters.count))") {
                            if optionBVoters.isEmpty {
                                emptyOptionRow
                            } else {
                                ForEach(optionBVoters) { voter in
                                    voterRow(voter)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(ProfileStyle.background)
            .navigationTitle("Votos (\(viewModel.voters.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Listo") { dismiss() }
                        .tint(ProfileStyle.lime)
                }
            }
            .task(id: loadID) {
                await viewModel.load(votes: votes, knownProfiles: knownProfiles)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var emptyOptionRow: some View {
        Text("Nadie ha votado esta opción")
            .font(.footnote)
            .foregroundStyle(ProfileStyle.secondary)
            .listRowBackground(ProfileStyle.surface)
    }

    private func voterRow(_ voter: PollVoter) -> some View {
        HStack(spacing: 12) {
            PollVoterAvatar(
                userID: voter.vote.voterID,
                profile: voter.profile,
                size: 42
            )
            VStack(alignment: .leading, spacing: 4) {
                Text(voter.profile.map { "@\($0.username)" } ?? "Usuario")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(voter.vote.option == 1 ? answer1 : answer2)
                    .font(.system(size: 13))
                    .foregroundStyle(ProfileStyle.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
        }
        .padding(.vertical, 5)
        .listRowBackground(ProfileStyle.surface)
    }
}

private struct PollVoterAvatar: View {
    let userID: String
    let profile: UserProfile?
    let size: CGFloat

    var body: some View {
        UserAvatarView(
            userID: userID,
            username: profile?.username ?? "?",
            photoURL: "",
            size: size
        )
        .accessibilityHidden(true)
    }
}
