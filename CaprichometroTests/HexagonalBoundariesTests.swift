import Foundation
import XCTest

final class HexagonalBoundariesTests: XCTestCase {
    private let allowedImports: Set<String> = ["Foundation"]

    func testDomainDoesNotImportPresentationOrInfrastructureFrameworks() throws {
        let violations = try forbiddenImports(in: "Domain")

        XCTAssertTrue(
            violations.isEmpty,
            "Domain must only import Foundation and stay independent of platform and infrastructure frameworks:\n"
                + violations.joined(separator: "\n")
        )
    }

    func testApplicationDoesNotImportPresentationOrInfrastructureFrameworks() throws {
        let violations = try forbiddenImports(in: "Application")

        XCTAssertTrue(
            violations.isEmpty,
            "Application must only import Foundation and coordinate operations through Domain ports:\n"
                + violations.joined(separator: "\n")
        )
    }

    func testDomainAndApplicationDoNotReferenceInfrastructureTypes() throws {
        let sourceRoot = try appSourceRoot()
        let infrastructureRoot = sourceRoot.appendingPathComponent("Infrastructure", isDirectory: true)
        let infrastructureTypes = try declaredTypeNames(in: infrastructureRoot).sorted()
        XCTAssertFalse(infrastructureTypes.isEmpty, "The test must find Infrastructure source types to check.")

        let alternatives = infrastructureTypes.map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        let expression = try NSRegularExpression(pattern: "\\b(\(alternatives))\\b")
        var violations: [String] = []

        for layer in ["Domain", "Application"] {
            let layerRoot = sourceRoot.appendingPathComponent(layer, isDirectory: true)
            for file in try swiftFiles(in: layerRoot) {
                let source = try String(contentsOf: file, encoding: .utf8)
                for (lineIndex, line) in source.components(separatedBy: .newlines).enumerated() {
                    let range = NSRange(line.startIndex..<line.endIndex, in: line)
                    for match in expression.matches(in: line, range: range) {
                        guard let nameRange = Range(match.range(at: 1), in: line) else { continue }
                        violations.append(
                            "\(layer)/\(relativePath(of: file, under: layerRoot)):\(lineIndex + 1) -> \(line[nameRange])"
                        )
                    }
                }
            }
        }

        XCTAssertTrue(
            violations.isEmpty,
            "Domain and Application must depend on abstractions, not types defined in Infrastructure:\n"
                + violations.sorted().joined(separator: "\n")
        )
    }

    func testDomainRepositoryPortsAreGroupedByFeature() throws {
        let domainRoot = try appSourceRoot().appendingPathComponent("Domain", isDirectory: true)
        let misplacedPorts = try swiftFiles(in: domainRoot)
            .filter { $0.lastPathComponent.hasSuffix("Repository.swift") }
            .filter { relativePath(of: $0, under: domainRoot).split(separator: "/").count < 2 }
            .map { relativePath(of: $0, under: domainRoot) }

        XCTAssertTrue(
            misplacedPorts.isEmpty,
            "Domain repository ports must stay grouped inside a feature folder: "
                + misplacedPorts.joined(separator: ", ")
        )
    }

    func testApplicationUseCasesAreGroupedByFeature() throws {
        let applicationRoot = try appSourceRoot().appendingPathComponent("Application", isDirectory: true)
        let looseFiles = try swiftFiles(in: applicationRoot)
            .filter { relativePath(of: $0, under: applicationRoot).split(separator: "/").count == 1 }
            .map { relativePath(of: $0, under: applicationRoot) }

        XCTAssertTrue(
            looseFiles.isEmpty,
            "Application use cases must stay grouped inside a feature folder: "
                + looseFiles.joined(separator: ", ")
        )
    }

    func testIncomingFriendRequestsUseCaseLivesInApplication() throws {
        let sourceRoot = try appSourceRoot()
        let fileName = "LoadIncomingFriendRequestsUseCase.swift"
        let domainMatches = try swiftFiles(in: sourceRoot.appendingPathComponent("Domain", isDirectory: true))
            .filter { $0.lastPathComponent == fileName }
        let applicationMatches = try swiftFiles(in: sourceRoot.appendingPathComponent("Application", isDirectory: true))
            .filter { $0.lastPathComponent == fileName }
            .map { relativePath(of: $0, under: sourceRoot.appendingPathComponent("Application", isDirectory: true)) }

        XCTAssertTrue(domainMatches.isEmpty, "The friend-request orchestration use case does not belong in Domain.")
        XCTAssertEqual(applicationMatches, ["Friendship/\(fileName)"])
    }

    func testFriendshipRepositoryExposesReadMutationAndBlockPorts() throws {
        let domainRoot = try appSourceRoot().appendingPathComponent("Domain", isDirectory: true)
        let repositoryFile = domainRoot
            .appendingPathComponent("Friendship", isDirectory: true)
            .appendingPathComponent("FriendshipRepository.swift")
        let source = try String(contentsOf: repositoryFile, encoding: .utf8)

        XCTAssertTrue(source.contains("protocol FriendshipReadRepository"))
        XCTAssertTrue(source.contains("protocol FriendshipMutationRepository"))
        XCTAssertTrue(source.contains("protocol UserBlockRepository"))
        XCTAssertTrue(
            source.contains(
                "protocol FriendshipRepository: FriendshipReadRepository,\n    FriendshipMutationRepository,\n    UserBlockRepository"
            ),
            "The Firestore adapter port should compose the three feature-specific ports."
        )
    }

    private func declaredTypeNames(in directory: URL) throws -> Set<String> {
        let declaration = try NSRegularExpression(
            pattern: #"^\s*(?:(?:@[A-Za-z_]\w*(?:\([^\n]*\))?)\s+)*(?:(?:public|internal|private|fileprivate|open|final|nonisolated|indirect|static)\s+)*(?:class|struct|enum|protocol|actor|typealias)\s+([A-Za-z_]\w*)"#
        )
        var names: Set<String> = []

        for file in try swiftFiles(in: directory) {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in source.components(separatedBy: .newlines) {
                let range = NSRange(line.startIndex..<line.endIndex, in: line)
                guard
                    let match = declaration.firstMatch(in: line, range: range),
                    let nameRange = Range(match.range(at: 1), in: line)
                else {
                    continue
                }
                names.insert(String(line[nameRange]))
            }
        }

        return names
    }

    private func forbiddenImports(in layer: String) throws -> [String] {
        let layerRoot = try appSourceRoot().appendingPathComponent(layer, isDirectory: true)
        var violations: [String] = []

        for file in try swiftFiles(in: layerRoot) {
            let source = try String(contentsOf: file, encoding: .utf8)
            for (lineIndex, rawLine) in source.components(separatedBy: .newlines).enumerated() {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard line.hasPrefix("import ") else { continue }

                let importedName = line
                    .dropFirst("import ".count)
                    .split(whereSeparator: \.isWhitespace)
                    .first(where: { !["class", "struct", "enum", "typealias"].contains(String($0)) })
                guard
                    let importedName,
                    let module = importedName.split(separator: ".").first,
                    !allowedImports.contains(String(module))
                else {
                    continue
                }

                violations.append(
                    "\(relativePath(of: file, under: layerRoot)):\(lineIndex + 1) -> \(line)"
                )
            }
        }

        return violations.sorted()
    }

    private func appSourceRoot() throws -> URL {
        let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let testFile = URL(fileURLWithPath: #filePath, relativeTo: currentDirectory).standardizedFileURL
        let rootFromTestFile = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Caprichometro", isDirectory: true)
        let candidates = [
            rootFromTestFile,
            currentDirectory.appendingPathComponent("Caprichometro", isDirectory: true)
        ]

        guard let root = candidates.first(where: {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("Domain").path)
                && FileManager.default.fileExists(atPath: $0.appendingPathComponent("Application").path)
        }) else {
            throw BoundaryTestError.sourceRootNotFound(candidates.map(\.path))
        }
        return root
    }

    private func swiftFiles(in directory: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw BoundaryTestError.directoryNotFound(directory.path)
        }

        return enumerator.allObjects.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .sorted { $0.path < $1.path }
    }

    private func relativePath(of file: URL, under directory: URL) -> String {
        String(file.path.dropFirst(directory.path.count + 1))
    }

    private enum BoundaryTestError: Error, CustomStringConvertible {
        case sourceRootNotFound([String])
        case directoryNotFound(String)

        var description: String {
            switch self {
            case let .sourceRootNotFound(candidates):
                return "Could not find the app source root. Checked: \(candidates.joined(separator: ", "))"
            case let .directoryNotFound(path):
                return "Could not scan source directory at \(path)"
            }
        }
    }
}
