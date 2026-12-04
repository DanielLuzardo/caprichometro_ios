//
//  UserProfileComposition.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import FirebaseAuth
import FirebaseFirestore

@MainActor
enum UserProfileComposition {
    static let cachedProfileRepository: CachedUserProfileRepository = {
        let auth = Auth.auth()
        return CachedUserProfileRepository(
            repository: FirestoreUserProfileRepository(),
            currentUserIDProvider: { auth.currentUser?.uid }
        )
    }()

    static func clearSessionCache() {
        cachedProfileRepository.clearCache()
    }

    static func makePollVotersViewModel() -> PollVotersViewModel {
        PollVotersViewModel(
            getUserProfileUseCase: GetUserProfileUseCase(
                repository: cachedProfileRepository
            )
        )
    }

    static func makeFriendInvitationViewModel() -> FriendInvitationViewModel {
        return FriendInvitationViewModel(
            getProfileUseCase: GetUserProfileUseCase(repository: FirestoreUserProfileRepository()),
            currentUserIDProvider: { Auth.auth().currentUser?.uid }
        )
    }

    static func makeProfileViewModel(targetUserID: String? = nil) -> ProfileViewModel {
        let repository = cachedProfileRepository
        let auth = Auth.auth()

        return ProfileViewModel(
            getUserProfileUseCase: GetUserProfileUseCase(repository: repository),
            getCapricesUseCase: GetCapricesUseCase(
                repository: FirestoreCapriceRepository(database: Firestore.firestore())
            ),
            updateBiographyUseCase: UpdateUserBiographyUseCase(repository: repository),
            updateUserPhotoUseCase: UpdateUserPhotoUseCase(repository: repository),
            getStatisticsUseCase: GetProfileStatisticsUseCase(voteRepository: FirestoreVoteRepository()),
            targetUserID: targetUserID,
            currentUserIDProvider: { auth.currentUser?.uid }
        )
    }

    static func makeProfileSettingsViewModel() -> ProfileSettingsViewModel {
        let friendships = FirestoreFriendshipRepository()
        let profiles = cachedProfileRepository
        let auth = Auth.auth()
        return ProfileSettingsViewModel(
            getBlockedUsersUseCase: GetBlockedUsersUseCase(
                userBlockRepository: friendships,
                userProfileRepository: profiles
            ),
            unblockUserUseCase: UnblockUserUseCase(userBlockRepository: friendships),
            deleteAccountUseCase: DeleteAccountUseCase(
                authRepository: FirebaseAuthRepository(),
                userProfileRepository: profiles,
                friendshipMutationRepository: friendships,
                userBlockRepository: friendships,
                capriceRepository: FirestoreCapriceRepository(database: Firestore.firestore())
            ),
            currentUserIDProvider: { auth.currentUser?.uid }
        )
    }

    static func makeSearchUserViewModel() -> SearchUserViewModel {
        let profileRepository = FirestoreUserProfileRepository()
        let searchUseCase = SearchUserByUsernameUseCase(
            userProfileRepository: profileRepository
        )

        let friendshipRepository = FirestoreFriendshipRepository()
        let sendRequestUseCase = SendFriendRequestUseCase(
            friendshipMutationRepository: friendshipRepository
        )

        let auth = Auth.auth()

        return SearchUserViewModel(
            searchUserByUsernameUseCase: searchUseCase,
            suggestUsernamesByPrefixUseCase: SuggestUsernamesByPrefixUseCase(
                userProfileRepository: profileRepository
            ),
            sendFriendRequestUseCase: sendRequestUseCase,
            currentUserIDProvider: {
                auth.currentUser?.uid
            }
        )
    }
    static func makeFriendRequestsViewModel() -> FriendRequestsViewModel {
        let friendshipRepository = FirestoreFriendshipRepository()
        let profileRepository = cachedProfileRepository

        let loadUseCase = LoadIncomingFriendRequestsUseCase(
            friendshipReadRepository: friendshipRepository,
            userBlockRepository: friendshipRepository,
            userProfileRepository: profileRepository
        )

        let observeUseCase = ObserveFriendshipsUseCase(
            friendshipReadRepository: friendshipRepository
        )
        
        let respondUseCase = RespondToFriendRequestUseCase(
            friendshipMutationRepository: friendshipRepository
        )

        let removeFriendUseCase = RemoveFriendUseCase(
            friendshipMutationRepository: friendshipRepository
        )

        let auth = Auth.auth()

        return FriendRequestsViewModel(
            loadUseCase: loadUseCase,
            observeUseCase: observeUseCase,
            respondUseCase: respondUseCase,
            removeFriendUseCase: removeFriendUseCase,
            blockUserUseCase: BlockUserUseCase(
                userBlockRepository: friendshipRepository
            ),
            currentUserIDProvider: {
                auth.currentUser?.uid
            }
        )
        
    }
}
