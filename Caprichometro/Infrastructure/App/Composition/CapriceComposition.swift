//
//  CapriceComposition.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import Foundation
import FirebaseAuth
import FirebaseFirestore

@MainActor
enum CapriceComposition {
    private static let approximatePlaceNameRepository = CoreLocationPlaceNameRepository()
    private static let deviceLocationRepository = CoreLocationLocationRepository()
    private static let capriceReportRepository = FirestoreCapriceReportRepository()

    private static var reportCapriceUseCase: ReportCapriceUseCase {
        ReportCapriceUseCase(repository: capriceReportRepository)
    }

    static func makeReportCapriceUseCase() -> ReportCapriceUseCase {
        reportCapriceUseCase
    }

    static func makeCommentsViewModel(capriceID: String) -> CapriceCommentsViewModel {
        let repository = FirestoreCapriceCommentRepository()
        return CapriceCommentsViewModel(
            capriceID: capriceID,
            observeComments: ObserveCapriceCommentsUseCase(repository: repository),
            postComment: PostCapriceCommentUseCase(
                repository: repository,
                getProfile: GetUserProfileUseCase(repository: UserProfileComposition.cachedProfileRepository)
            ),
            deleteComment: DeleteCapriceCommentUseCase(repository: repository),
            currentUserID: { Auth.auth().currentUser?.uid },
            isPreview: ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        )
    }

    static func clearSessionCaches() {
        FirestoreCapriceRepository.clearSessionCache()
        UserProfileComposition.clearSessionCache()
        deviceLocationRepository.clearSessionCache()
        approximatePlaceNameRepository.clearCache()
        FirestoreCapriceReportRepository.clearSessionCache()
    }

    static func makeCapriceMediaStore() -> CapriceMediaStore {
        CapriceMediaStore(
            getMediaUseCase: GetCapriceMediaUseCase(
                repository: FirestoreCapriceMediaRepository(database: Firestore.firestore())
            )
        )
    }

    static func makeApproximatePlaceNameViewModel() -> ApproximatePlaceNameViewModel {
        ApproximatePlaceNameViewModel(
            useCase: GetApproximatePlaceNameUseCase(repository: approximatePlaceNameRepository),
            locationRepository: deviceLocationRepository
        )
    }

    static func makeActivePollViewModel(caprice: Caprice) -> ActivePollViewModel {
        let repository = FirestoreVoteRepository()
        let capriceRepository = FirestoreCapriceRepository(database: Firestore.firestore())
        let notificationRepository = UserNotificationsCapriceRepository()
        return ActivePollViewModel(
            caprice: caprice,
            repository: repository,
            castVoteUseCase: CastVoteUseCase(repository: repository),
            observeVotesUseCase: ObserveVotesUseCase(repository: repository),
            updateCapriceUseCase: UpdateCapriceUseCase(
                repository: capriceRepository,
                voteRepository: repository,
                notificationRepository: notificationRepository,
                currentUserIDProvider: { Auth.auth().currentUser?.uid }
            ),
            deleteCapriceUseCase: DeleteCapriceUseCase(
                repository: capriceRepository,
                notificationRepository: notificationRepository,
                currentUserIDProvider: { Auth.auth().currentUser?.uid }
            ),
            getCapriceDetailsUseCase: GetCapriceDetailsUseCase(
                repository: FirestoreCapriceDetailsRepository(database: Firestore.firestore())
            ),
            confirmFinalDecisionUseCase: ConfirmFinalDecisionUseCase(
                repository: capriceRepository
            ),
            currentUserIDProvider: { Auth.auth().currentUser?.uid }
        )
    }

    static func makeOwnActiveCapriceViewModel() -> OwnActiveCapriceViewModel {
        OwnActiveCapriceViewModel(
            observeUseCase: ObserveOwnActiveCapriceUseCase(
                repository: FirestoreOwnCapriceObservationRepository(database: Firestore.firestore())
            ),
            getProfileUseCase: GetUserProfileUseCase(
                repository: UserProfileComposition.cachedProfileRepository
            ),
            currentUserIDProvider: { Auth.auth().currentUser?.uid }
        )
    }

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
            locationRepository: deviceLocationRepository,
            currentUserIDProvider: {
                auth.currentUser?.uid
            }
        )
    }
    static func makeNotificationDetailViewModel() -> NotificationCapriceViewModel {
        let auth = Auth.auth()
        let friendshipRepository = FirestoreFriendshipRepository()
        let useCase = GetNotificationCapriceUseCase(
            repository: FirestoreCapriceDetailsRepository(database: Firestore.firestore()),
            loadFriendsUseCase: LoadIncomingFriendRequestsUseCase(
                friendshipReadRepository: friendshipRepository,
                userBlockRepository: friendshipRepository,
                userProfileRepository: UserProfileComposition.cachedProfileRepository
            )
        )
        return NotificationCapriceViewModel(
            useCase: useCase,
            currentUserIDProvider: { auth.currentUser?.uid }
        )
    }

    static func makeFriendNotificationsViewModel() -> FriendCapriceNotificationsViewModel {
        let auth = Auth.auth()
        let repository = FirestoreCapriceObservationRepository(
            database: Firestore.firestore()
        )
        return FriendCapriceNotificationsViewModel(
            observeUseCase: ObserveFriendCapricesUseCase(repository: repository),
            getCapricesUseCase: GetCapricesUseCase(
                repository: FirestoreCapriceRepository(
                    database: Firestore.firestore(),
                    readSource: .server
                )
            ),
            notifyUseCase: NotifyFriendCapriceUseCase(
                repository: UserNotificationsCapriceRepository(),
                historyRepository: UserDefaultsCapriceNotificationHistoryRepository()
            ),
            currentUserIDProvider: { auth.currentUser?.uid }
        )
    }

    static func makeOwnCommentNotificationsViewModel() -> OwnCapriceCommentNotificationsViewModel {
        let auth = Auth.auth()
        let commentRepository = FirestoreCapriceCommentRepository()
        return OwnCapriceCommentNotificationsViewModel(
            observeComments: ObserveCapriceCommentsUseCase(repository: commentRepository),
            notifyComment: NotifyCapriceCommentUseCase(
                repository: UserNotificationsCapriceRepository()
            ),
            currentUserIDProvider: { auth.currentUser?.uid }
        )
    }

    static func makeFeedViewModel() -> CapriceFeedViewModel {
        let auth = Auth.auth()
        let database = Firestore.firestore()

        let getCapricesUseCase = GetCapricesUseCase(
            repository: FirestoreCapriceRepository(
                database: database,
                readSource: .server
            )
        )
        let cachedGetCapricesUseCase = GetCapricesUseCase(
            repository: FirestoreCapriceRepository(
                database: database,
                readSource: .cache
            )
        )

        let locationRepository = deviceLocationRepository
        let profileRepository = UserProfileComposition.cachedProfileRepository
        let friendshipRepository = FirestoreFriendshipRepository()
        let loadFriendsUseCase = LoadIncomingFriendRequestsUseCase(
            friendshipReadRepository: friendshipRepository,
            userBlockRepository: friendshipRepository,
            userProfileRepository: profileRepository
        )

        let getFriendsCapricesUseCase = GetFriendsCapricesUseCase(
            loadFriendsUseCase: loadFriendsUseCase,
            getCapricesUseCase: getCapricesUseCase,
            cachedGetCapricesUseCase: cachedGetCapricesUseCase
        )

        return CapriceFeedViewModel(
            getFriendsCapricesUseCase: getFriendsCapricesUseCase,
            reportCapriceUseCase: reportCapriceUseCase,
            locationRepository: locationRepository,
            userProfileRepository: profileRepository,
            currentUserIDProvider: {
                auth.currentUser?.uid
            }
        )
    }

    static func makeFeedPollResultViewModel() -> FeedPollResultViewModel {
        let profileRepository = UserProfileComposition.cachedProfileRepository
        let useCase = GetFeedPollResultUseCase(
            voteRepository: FirestoreVoteRepository(),
            userProfileRepository: profileRepository
        )
        return FeedPollResultViewModel(getFeedPollResultUseCase: useCase)
    }

    static func makeNearbyFeedViewModel() -> NearbyCapriceFeedViewModel {
        let database = Firestore.firestore()
        let profileRepository = UserProfileComposition.cachedProfileRepository
        let friendshipRepository = FirestoreFriendshipRepository()
        let useCase = GetNearbyCapricesUseCase(
            capriceRepository: FirestoreNearbyCapriceRepository(database: database),
            userProfileRepository: profileRepository,
            locationRepository: deviceLocationRepository,
            userBlockRepository: friendshipRepository
        )
        return NearbyCapriceFeedViewModel(
            getNearbyCapricesUseCase: useCase,
            reportCapriceUseCase: reportCapriceUseCase
        )
    }
}
