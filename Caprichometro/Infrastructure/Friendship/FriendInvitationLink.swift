import Foundation

enum FriendInvitationLinkError: Error {
    case invalidUsername
}

enum FriendInvitationLink {
    static let webHost = "adrianrobaina102.github.io"
    static let webPath = "/Caprichometro-Android/invite/"
    static let legacyWebHost = "caprichometro-invitations-7b290.web.app"

    static func shareURL(username: String) throws -> URL {
        let normalized = UsernameRules.normalize(username)
        guard UsernameRules.isValid(normalized) else { throw FriendInvitationLinkError.invalidUsername }
        var components = URLComponents()
        components.scheme = "https"
        components.host = webHost
        components.path = webPath
        components.queryItems = [URLQueryItem(name: "u", value: normalized)]
        guard let url = components.url else { throw FriendInvitationLinkError.invalidUsername }
        return url
    }

    static func username(from url: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.fragment == nil, let scheme = parts.scheme?.lowercased(),
              let host = parts.host?.lowercased() else { return nil }
        let segments = url.pathComponents.filter { $0 != "/" }
        let prefixCount: Int
        if scheme == "caprichometro", host == "invite" {
            prefixCount = 0
        } else if scheme == "https",
                  [legacyWebHost, "caprichometro.app", "www.caprichometro.app"].contains(host),
                  segments.first == "invite" {
            prefixCount = 1
        } else if scheme == "https", host == webHost,
                  Array(segments.prefix(2)) == ["Caprichometro-Android", "invite"] {
            prefixCount = 2
        } else {
            return nil
        }
        guard segments.count <= prefixCount + 1 else { return nil }
        let queryUsername = parts.queryItems?
            .first(where: { ["u", "user", "username"].contains($0.name.lowercased()) })?.value
        let pathUsername = segments.count > prefixCount ? segments.last ?? "" : ""
        let username = UsernameRules.normalize(queryUsername ?? pathUsername)
        return UsernameRules.isValid(username) ? username : nil
    }
}
