import Foundation

/// The app a check reads, or why it can't be read.
struct CheckError: Error, Equatable {
    let message: String
}

struct BuiltApp {
    static let metadataPaths = [
        "Metadata.appintents/extract.actionsdata",
        "Contents/Resources/Metadata.appintents/extract.actionsdata",
    ]

    let name: String
    /// nil when the build has no App Intents metadata.
    let intents: [BuiltIntent]?

    init(path: String) throws(CheckError) {
        let url = URL(filePath: path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw CheckError(message: "No app at \(path)")
        }
        if url.pathExtension == "xcarchive" { throw CheckError(message: Self.appInside(archive: url, at: path)) }
        guard isDirectory.boolValue, url.pathExtension == "app" else {
            throw CheckError(message: "\(path) is not an app")
        }
        name = url.lastPathComponent
        let candidates = Self.metadataPaths.map { url.appending(path: $0) }
        guard let metadata = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            intents = nil
            return
        }
        guard let data = try? Data(contentsOf: metadata), let intents = BuiltMetadataParser.intents(in: data) else {
            throw CheckError(message: "Couldn't read \(metadata.path): the kit doesn't know its layout")
        }
        self.intents = intents
    }

    private static func appInside(archive: URL, at path: String) -> String {
        let applications = archive.appending(path: "Products/Applications")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: applications.path)) ?? []
        guard let app = names.sorted().first(where: { $0.hasSuffix(".app") }) else {
            return "\(path) is an archive with no app in Products/Applications"
        }
        return "\(path) is an archive; check the app inside it: \(applications.appending(path: app).path)"
    }
}

/// The names in an `expo-syrup-ai-kit` tools declaration. The plugin checks the rest of it at prebuild.
enum ToolDeclarationNames {
    /// The intent of each entry, hand-written ones included.
    static func intents(at path: String) throws(CheckError) -> [String] {
        let data = try? Data(contentsOf: URL(filePath: path))
        let declaration = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        let tools = declaration?["tools"] as? [Any] ?? []
        let names = tools.compactMap { ($0 as? [String: Any])?["name"] as? String }
        guard !names.isEmpty, names.count == tools.count else {
            throw CheckError(message: "Couldn't read the tool names in \(path)")
        }
        return names.map { "\($0)Intent" }
    }
}
