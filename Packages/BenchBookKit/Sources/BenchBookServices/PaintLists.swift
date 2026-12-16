import BenchBookCore
import BenchBookModel
import Foundation
import OSLog
import SwiftData

/// One range in a website paint list, such as Tamiya Acrylic XF.
public nonisolated struct PaintListRange: Hashable, Sendable, Identifiable {
    public var brand: String
    public var name: String
    public var paints: Int
    public var type: PaintType?
    public var swatches: [String]
    /// The list file it's in.
    public var file: URL

    public init(brand: String, name: String, paints: Int, type: PaintType? = nil, swatches: [String], file: URL) {
        self.brand = brand
        self.name = name
        self.paints = paints
        self.type = type
        self.swatches = swatches
        self.file = file
    }

    public var id: String { "\(PaintIdentity.words(brand))|\(PaintIdentity.words(name))" }
}

/// A brand's ranges, from one or more lists.
public nonisolated struct PaintListBrand: Hashable, Sendable, Identifiable {
    public var name: String
    public var ranges: [PaintListRange]

    public init(name: String, ranges: [PaintListRange]) {
        self.name = name
        self.ranges = ranges
    }

    public var id: String { PaintIdentity.words(name) }
    public var paints: Int { ranges.reduce(0) { $0 + $1.paints } }
}

/// The ready-made paint lists published on the website: a manifest,
/// `paint-lists.json`, and a CSV file per list beside it. Fetched when
/// needed, never bundled. See behaviour.md › Paint lists.
public nonisolated enum PaintLists {
    public static let format = 1
    public static let manifestLimit = 1_000_000
    public static let listLimit = 5_000_000

    /// Gets a URL's data, refusing anything over the limit in bytes.
    public typealias Fetch = @Sendable (URL, Int) async throws -> Data

    public static var manifestURL: URL {
        #if DEBUG
        if let text = UserDefaults.standard.string(forKey: "BenchBookPaintListsURL"), let url = URL(string: text) {
            return url
        }
        #endif
        return URL(string: "https://jvanlint.github.io/BenchBook-Site/assets/paints/paint-lists.json")!
    }

    public enum LoadError: LocalizedError, Equatable {
        case newerFormat
        case notAManifest
        case tooLarge
        case unavailable(Int)

        public var errorDescription: String? {
            switch self {
            case .newerFormat: String(localized: "These paint lists need a newer version of BenchBook.", bundle: #bundle)
            case .notAManifest: String(localized: "The paint lists couldn't be read.", bundle: #bundle)
            case .tooLarge: String(localized: "A paint list is larger than BenchBook expects, so it wasn't loaded.", bundle: #bundle)
            case .unavailable(let status): String(localized: "The website answered with error \(status).", bundle: #bundle)
            }
        }
    }

    // MARK: Manifest

    private struct Manifest: Decodable {
        var format: Int
        var lists: [Failable<List>]?
    }

    private struct List: Decodable {
        var file: String
        var brand: String
        var ranges: [Failable<Range>]?
    }

    private struct Range: Decodable {
        var name: String
        var paints: Int?
        var type: String?
        var swatches: [String]?
    }

    /// A value that decodes as nil instead of failing the whole manifest.
    private struct Failable<Value: Decodable>: Decodable {
        var value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    /// Fetches the manifest and lists its brands alphabetically, each with
    /// its ranges alphabetically.
    public static func load(from manifestURL: URL = manifestURL, fetch: Fetch = PaintLists.fetch) async throws -> [PaintListBrand] {
        try await LoggedOperation.run("Load paint lists", .catalogueImport, details: { brands in
            "\(brands.count) brands, \(brands.reduce(0) { $0 + $1.ranges.count }) ranges"
        }) {
            try brands(in: await fetch(manifestURL, manifestLimit), manifestURL: manifestURL)
        }
    }

    public static func brands(in data: Data, manifestURL: URL) throws -> [PaintListBrand] {
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { throw LoadError.notAManifest }
        guard manifest.format <= format else { throw LoadError.newerFormat }

        var brands: [String: PaintListBrand] = [:]
        var seen = Set<String>()
        for list in (manifest.lists ?? []).compactMap(\.value) {
            let brand = list.brand.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !brand.isEmpty, let file = fileURL(list.file, beside: manifestURL) else { continue }
            for range in (list.ranges ?? []).compactMap(\.value) {
                let name = range.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                let entry = PaintListRange(
                    brand: brand, name: name, paints: max(0, range.paints ?? 0),
                    type: range.type.flatMap(PaintType.init(text:)),
                    swatches: (range.swatches ?? []).compactMap(SwatchColor.normalized).prefix(8).map { $0 },
                    file: file
                )
                // A brand and range is in one list only.
                guard seen.insert(entry.id).inserted else { continue }
                brands[PaintIdentity.words(brand), default: PaintListBrand(name: brand, ranges: [])].ranges.append(entry)
            }
        }
        func byName(_ a: String, _ b: String) -> Bool { a.localizedStandardCompare(b) == .orderedAscending }
        return brands.values
            .map { PaintListBrand(name: $0.name, ranges: $0.ranges.sorted { byName($0.name, $1.name) }) }
            .sorted { byName($0.name, $1.name) }
    }

    /// A list's file in the manifest's folder. Nil for a path or an address.
    public static func fileURL(_ name: String, beside manifestURL: URL) -> URL? {
        guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), name != ".", name != "..",
              !name.contains(":"), !name.hasPrefix(".")
        else { return nil }
        return manifestURL.deletingLastPathComponent().appending(path: name)
    }

    // MARK: Adding

    public struct Summary: Equatable, Sendable {
        public var added = 0
        /// Paints in the chosen ranges already in the catalogue, left as they are.
        public var alreadyThere = 0
        public var problems: [String] = []

        public init(added: Int = 0, alreadyThere: Int = 0, problems: [String] = []) {
            self.added = added
            self.alreadyThere = alreadyThere
            self.problems = problems
        }
    }

    /// Downloads each list with a chosen range once, and adds the chosen
    /// ranges' paints that aren't in the catalogue. All of it saves at once.
    @MainActor @discardableResult public static func add(_ ranges: [PaintListRange], to context: ModelContext, fetch: Fetch = PaintLists.fetch) async throws -> Summary {
        try await LoggedOperation.run("Add paint lists", .catalogueImport, details: { (summary: Summary) in
            "\(ranges.count) ranges, \(summary.added) paints added, \(summary.alreadyThere) already there, " +
                "\(summary.problems.count) problems"
        }) {
            let byFile = Dictionary(grouping: ranges, by: \.file)
            var texts: [(URL, String)] = []
            for file in byFile.keys.sorted(by: { $0.absoluteString < $1.absoluteString }) {
                let data = try await fetch(file, listLimit)
                guard let text = String(data: data, encoding: .utf8) else { throw LoadError.notAManifest }
                texts.append((file, text))
            }
            return try add(texts.map { ($0.1, Set(byFile[$0.0, default: []].map { PaintIdentity.words($0.name) })) }, to: context)
        }
    }

    /// Adds the given ranges of each list text, in one save.
    @MainActor @discardableResult public static func add(_ lists: [(text: String, ranges: Set<String>)], to context: ModelContext) throws -> Summary {
        let importer = PaintCSVImporter(context: context)
        var summary = Summary()
        do {
            for list in lists {
                let result = try importer.importCSV(
                    list.text,
                    options: .init(ranges: list.ranges, keepsExisting: true, saves: false)
                )
                summary.added += result.added
                summary.alreadyThere += result.unchanged + result.updated
                summary.problems += result.problems
            }
            try PaintService(context: context).save()
        } catch {
            context.rollbackKeepingTyping()
            throw error
        }
        return summary
    }

    // MARK: Fetching

    /// HTTPS only, from the address's own host, saying honestly what's asking.
    public static let fetch: Fetch = { url, limit in
        #if DEBUG
        if url.isFileURL {
            let data = try Data(contentsOf: url)
            guard data.count <= limit else { throw LoadError.tooLarge }
            return data
        }
        #endif
        guard url.scheme == "https" else { throw URLError(.unsupportedURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 20)
        request.setValue("BenchBook", forHTTPHeaderField: "User-Agent")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse {
            guard (200..<300).contains(http.statusCode) else { throw LoadError.unavailable(http.statusCode) }
            guard http.url?.host == url.host else { throw URLError(.badServerResponse) }
        }
        guard data.count <= limit else { throw LoadError.tooLarge }
        return data
    }
}
