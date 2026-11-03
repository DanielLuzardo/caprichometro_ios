//
//  CapriceComposition.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import FirebaseAuth
import FirebaseFirestore

@MainActor
enum CapriceComposition {
    static func makeViewModel() -> CreateCapriceViewModel {
        let auth = Auth.auth()
        let database = Firestore.firestore()

        let repository = FirestoreCapriceRepository(
            database: database
        )

        let useCase = SaveCapriceUseCase(
            repository: repository
        )

        let imageStorageRepository = Base64ImageStorageRepository()
        let uploadImageUseCase = UploadCapriceImageUseCase(
            repository: imageStorageRepository
        )

        let notificationRepository = UserNotificationsCapriceRepository()
        let scheduleNotificationsUseCase = ScheduleCapriceNotificationsUseCase(
            repository: notificationRepository
        )

        return CreateCapriceViewModel(
            saveCapriceUseCase: useCase,
            uploadCapriceImageUseCase: uploadImageUseCase,
            scheduleNotificationsUseCase: scheduleNotificationsUseCase,
            currentUserIDProvider: {
                auth.currentUser?.uid
            }
        )
    }
    static func makeFeedViewModel() -> CapriceFeedViewModel {
        let auth = Auth.auth()
        let database = Firestore.firestore()

        let capriceRepository = FirestoreCapriceRepository(
            database: database
        )

        let getCapricesUseCase = GetCapricesUseCase(
            repository: capriceRepository
        )

        let loadFriendsUseCase = LoadIncomingFriendRequestsUseCase(
            friendshipRepository: FirestoreFriendshipRepository(),
            userProfileRepository: FirestoreUserProfileRepository()
        )

        let getFriendsCapricesUseCase = GetFriendsCapricesUseCase(
            loadFriendsUseCase: loadFriendsUseCase,
            getCapricesUseCase: getCapricesUseCase
        )

        return CapriceFeedViewModel(
            getFriendsCapricesUseCase: getFriendsCapricesUseCase,
            currentUserIDProvider: {
                auth.currentUser?.uid
            }
        )
    }
}
