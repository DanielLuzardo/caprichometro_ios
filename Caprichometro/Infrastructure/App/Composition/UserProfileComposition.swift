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
    static func makeFriendInvitationViewModel() -> FriendInvitationViewModel {
        return FriendInvitationViewModel(
            getProfileUseCase: GetUserProfileUseCase(repository: FirestoreUserProfileRepository()),
            currentUserIDProvider: { Auth.auth().currentUser?.uid }
        )
    }

    static func makeProfileViewModel(targetUserID: String? = nil) -> ProfileViewModel {
        let repository = FirestoreUserProfileRepository()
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
        let profiles = FirestoreUserProfileRepository()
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
        let profileRepository = FirestoreUserProfileRepository()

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
