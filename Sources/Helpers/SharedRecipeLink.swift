import Foundation
import UniformTypeIdentifiers

/// Extracts a supported website link from the representations a share host advertises.
enum SharedRecipeLink {
    static func from(url: URL) -> URL? {
        guard !url.isFileURL, url.baseURL == nil, url.absoluteString.utf8.count <= 16_384 else {
            return nil
        }
        return try? WebsiteURLPolicy.checkedURL(url)
    }

    static func from(text: String) -> URL? {
        guard text.utf8.count <= 65_536,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return nil }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.matches(in: text, range: range).lazy.compactMap { match -> URL? in
            guard let linkRange = Range(match.range, in: text),
                  let url = URL(string: String(text[linkRange]), encodingInvalidCharacters: false)
            else { return nil }
            return from(url: url)
        }.first
    }
}

/// A file per share makes handoff atomic and allows new links to arrive while a draft is open.
struct SharedRecipeInbox {
    static let groupIdentifier = "group.amishpatel.whattomake"

    struct Entry: Equatable {
        fileprivate let file: URL
        let website: URL
    }

    let directory: URL

    static func appGroup() -> Self? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)
            .map { Self(directory: $0.appending(path: "SharedRecipeLinks", directoryHint: .isDirectory)) }
    }

    func stage(_ website: URL) throws {
        guard let website = SharedRecipeLink.from(url: website) else {
            throw WebsiteRecipeError.invalidURL
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: UUID().uuidString + ".url")
        try Data(website.absoluteString.utf8).write(to: file, options: .atomic)
    }

    func next() throws -> Entry? {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]
            )
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
        let ordered = files.filter {
            $0.pathExtension == "url" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil
        }.map {
            (file: $0, date: (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast)
        }.sorted {
            ($0.date, $0.file.lastPathComponent) < ($1.date, $1.file.lastPathComponent)
        }

        for (file, _) in ordered {
            if let text = try? String(contentsOf: file, encoding: .utf8),
               let url = URL(string: text, encodingInvalidCharacters: false),
               let website = SharedRecipeLink.from(url: url) {
                return Entry(file: file, website: website)
            }
        }
        return nil
    }

    struct SavedRecipe: Codable {
        let draft: WebsiteRecipeDraft
        let sourceURL: URL
    }

    func stageRecipe(_ draft: WebsiteRecipeDraft, sourceURL: URL) throws {
        guard let website = SharedRecipeLink.from(url: sourceURL) else {
            throw WebsiteRecipeError.invalidURL
        }
        let payload = try JSONEncoder().encode(SavedRecipe(draft: draft, sourceURL: website))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try payload.write(to: directory.appending(path: UUID().uuidString + ".recipe"), options: .atomic)
    }

    func savedRecipeFiles() throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ).filter {
                $0.pathExtension == "recipe" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil
            }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return []
        }
    }

    /// Removes only the selected entry. A second app scene cannot claim it again.
    func claim(_ entry: Entry) throws -> URL {
        try FileManager.default.removeItem(at: entry.file)
        return entry.website
    }
}

/// Resolves typed URLs first, then scans text from any supplied item for a website link.
@MainActor
enum SharedRecipeItems {
    static func website(in items: [NSExtensionItem]) async -> URL? {
        let providers = items.flatMap { $0.attachments ?? [] }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            guard !Task.isCancelled else { return nil }
            let url = await loadURL(from: provider)
            if let url, let website = SharedRecipeLink.from(url: url) { return website }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            guard !Task.isCancelled else { return nil }
            let text = await loadText(from: provider)
            if let text, let website = SharedRecipeLink.from(text: text) { return website }
        }
        return items.lazy.compactMap { item in
            item.attributedContentText.flatMap { SharedRecipeLink.from(text: $0.string) }
        }.first
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            if provider.canLoadObject(ofClass: NSURL.self) {
                _ = provider.loadObject(ofClass: NSURL.self) { @Sendable object, _ in
                    continuation.resume(returning: object as? URL)
                }
            } else {
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { @Sendable object, _ in
                    continuation.resume(returning: object as? URL)
                }
            }
        }
    }

    private static func loadText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            if provider.canLoadObject(ofClass: NSString.self) {
                _ = provider.loadObject(ofClass: NSString.self) { @Sendable object, _ in
                    continuation.resume(returning: object as? String)
                }
            } else {
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { @Sendable object, _ in
                    continuation.resume(returning: object as? String)
                }
            }
        }
    }
}
