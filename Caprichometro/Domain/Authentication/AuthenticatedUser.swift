import Foundation

struct AuthenticatedUser: Equatable, Sendable {
    let id: String
    let email: String
    let displayName: String
}
