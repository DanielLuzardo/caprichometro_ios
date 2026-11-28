//
//  SearchUserByUsernameUseCase.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import Foundation

enum SearchUserByUsernameError: Error {
    case invalidUsername
}

@MainActor
struct SearchUserByUsernameUseCase {
    private let userProfileRepository: any UserProfileRepository

    init(userProfileRepository: any UserProfileRepository) {
        self.userProfileRepository = userProfileRepository
    }

    func execute(username: String) async throws -> UserProfile? {
        let candidate = InviteDeepLink.extractUsername(from: username) ?? username
        let normalizedUsername = UsernameRules.normalize(candidate)

        guard UsernameRules.isValid(normalizedUsername) else {
            throw SearchUserByUsernameError.invalidUsername
        }

        return try await userProfileRepository
            .findByUsername(normalizedUsername)
    }
}

enum InviteDeepLink {
    static let webHost = "adrianrobaina102.github.io"
    static let webPath = "/Caprichometro-Android/invite/"

    static func buildCustomURL(username: String) -> String {
        "caprichometro://invite/\(UsernameRules.normalize(username))"
    }

    static func buildWebURL(username: String) -> String {
        "https://\(webHost)\(webPath)?u=\(UsernameRules.normalize(username))"
    }

    static func buildShareMessage(username: String) -> String {
        let cleanUsername = UsernameRules.normalize(username)
        return "¡Únete a Caprichómetro y ayúdame a decidir mis caprichos en 5 minutos! ⏱️\n\n"
            + "Búscame como @\(cleanUsername):\n"
            + "\(buildWebURL(username: cleanUsername))\n"
            + "\(buildCustomURL(username: cleanUsername))"
    }

    static func extractUsername(from rawInput: String) -> String? {
        let input = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }

        if let directURL = URL(string: input), let username = extractUsername(from: directURL) {
            return username
        }

        let pattern = #"(?i)(?:caprichometro://[^\s<>]+|https?://[^\s<>]+)"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)

        for match in expression.matches(in: input, range: range) {
            guard let matchRange = Range(match.range, in: input) else { continue }
            let candidate = String(input[matchRange])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,!?)]}"))
            if let url = URL(string: candidate), let username = extractUsername(from: url) {
                return username
            }
        }

        if input.localizedCaseInsensitiveContains("caprichometro"),
           let mentionExpression = try? NSRegularExpression(pattern: #"@([a-zA-Z0-9_]{3,20})\b"#),
           let mention = mentionExpression.firstMatch(in: input, range: range),
           let usernameRange = Range(mention.range(at: 1), in: input) {
            let normalized = UsernameRules.normalize(String(input[usernameRange]))
            if UsernameRules.isValid(normalized) { return normalized }
        }

        let normalized = UsernameRules.normalize(input)
        return UsernameRules.isValid(normalized) ? normalized : nil
    }

    static func extractUsername(from url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        let scheme = components.scheme?.lowercased()
        let host = components.host?.lowercased()
        let pathComponents = components.path.split(separator: "/").map(String.init)
        let queryUsername = components.queryItems?.first(where: {
            ["u", "user", "username"].contains($0.name.lowercased())
        })?.value

        let candidate: String?
        if scheme == "caprichometro", host == "invite" {
            candidate = pathComponents.first ?? queryUsername
        } else if host == webHost,
                  components.path.lowercased().hasPrefix(webPath.lowercased()) {
            candidate = queryUsername ?? pathComponents.last
        } else if host == "caprichometro.app",
                  pathComponents.first?.lowercased() == "invite" {
            candidate = queryUsername ?? pathComponents.dropFirst().first
        } else {
            return nil
        }

        guard let candidate else { return nil }
        let normalized = UsernameRules.normalize(candidate)
        return UsernameRules.isValid(normalized) ? normalized : nil
    }
}
