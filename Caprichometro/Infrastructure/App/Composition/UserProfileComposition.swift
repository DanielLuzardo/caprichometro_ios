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

    static func makeProfileViewModel(targetUserID: String? = nil) -> ProfileViewModel {
        let repository = cachedProfileRepository
        let auth = Auth.auth()

        return ProfileViewModel(
            getUserProfileUseCase: GetUserProfileUseCase(repository: repository),
            getCapricesUseCase: GetCapricesUseCase(
                repository: FirestoreCapriceRepository(database: Firestore.firestore())
            ),
            updateBiographyUseCase: UpdateUserBiographyUseCase(repository: repository),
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
                friendshipRepository: friendships,
                userProfileRepository: profiles
            ),
            unblockUserUseCase: UnblockUserUseCase(friendshipRepository: friendships),
            deleteAccountUseCase: DeleteAccountUseCase(
                authRepository: FirebaseAuthRepository(),
                userProfileRepository: profiles,
                friendshipRepository: friendships,
                capriceRepository: FirestoreCapriceRepository(database: Firestore.firestore())
            ),
            requiresPasswordForDeletion: auth.currentUser?.providerData.contains {
                $0.providerID == "password"
            } ?? false,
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
            friendshipRepository: friendshipRepository
        )

        let auth = Auth.auth()

        return SearchUserViewModel(
            searchUserByUsernameUseCase: searchUseCase,
            getCurrentUserProfileUseCase: GetUserProfileUseCase(repository: cachedProfileRepository),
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
            friendshipRepository: friendshipRepository,
            userProfileRepository: profileRepository
        )

        let observeUseCase = ObserveFriendshipsUseCase(
            friendshipRepository: friendshipRepository
        )
        
        let respondUseCase = RespondToFriendRequestUseCase(
            friendshipRepository: friendshipRepository
        )

        let removeFriendUseCase = RemoveFriendUseCase(
            friendshipRepository: friendshipRepository
        )

        let auth = Auth.auth()

        return FriendRequestsViewModel(
            loadUseCase: loadUseCase,
            observeUseCase: observeUseCase,
            respondUseCase: respondUseCase,
            removeFriendUseCase: removeFriendUseCase,
            blockUserUseCase: BlockUserUseCase(
                friendshipRepository: friendshipRepository
            ),
            currentUserIDProvider: {
                auth.currentUser?.uid
            }
        )
        
    }
}
