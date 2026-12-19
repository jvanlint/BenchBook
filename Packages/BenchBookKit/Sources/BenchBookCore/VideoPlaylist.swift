import Foundation

/// A YouTube playlist's title and the videos its page lists.
public nonisolated struct VideoPlaylist: Equatable, Sendable {
    public struct Video: Equatable, Sendable, Identifiable {
        public var videoID: String
        public var title: String?
        public var channel: String?
        public var durationSeconds: Double?

        public var id: String { videoID }

        public init(videoID: String, title: String? = nil, channel: String? = nil, durationSeconds: Double? = nil) {
            self.videoID = videoID
            self.title = title
            self.channel = channel
            self.durationSeconds = durationSeconds
        }

        /// The address the video is saved with: its watch link, without the playlist.
        public var watchURL: URL {
            URL(string: "https://www.youtube.com/watch?v=\(videoID)")!
        }

        /// A small poster for lists.
        public var posterURL: URL {
            URL(string: "https://i.ytimg.com/vi/\(videoID)/mqdefault.jpg")!
        }
    }

    public var id: String
    public var title: String?
    public var videos: [Video]
    /// The playlist has more videos than its page lists (YouTube shows 100 at a time).
    public var hasMore: Bool

    public init(id: String, title: String? = nil, videos: [Video], hasMore: Bool = false) {
        self.id = id
        self.title = title
        self.videos = videos
        self.hasMore = hasMore
    }

    /// Never more videos than this from one playlist.
    public static let maxVideos = 200

    /// The YouTube playlist a link names, from `list=` on a playlist or watch
    /// link. Mixes and personal lists (Watch Later, Liked) are left out: they
    /// can't be read without signing in, or change every time.
    public static func playlistID(in url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased(),
              ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be", "www.youtu.be"].contains(host),
              let id = components.queryItems?.first(where: { $0.name == "list" })?.value,
              (2...64).contains(id.count),
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
              !["WL", "LL", "LM"].contains(id), !id.hasPrefix("RD")
        else { return nil }
        return id
    }

    /// The playlist's own page.
    public static func pageURL(id: String) -> URL {
        var components = URLComponents(string: "https://www.youtube.com/playlist")!
        components.queryItems = [URLQueryItem(name: "list", value: id)]
        return components.url!
    }

    /// A link to a playlist rather than to one of its videos.
    public static func isPlaylistLink(_ url: URL) -> Bool {
        playlistID(in: url) != nil && VideoLink.parse(url) == nil
    }

    // MARK: - Reading the page

    /// Reads a YouTube playlist page's embedded data. Returns nil when the
    /// page has none, such as a consent page. Videos repeated in the list
    /// appear once; private and deleted ones (no title) are left out.
    public static func parseYouTubePage(_ html: String, id: String) -> VideoPlaylist? {
        guard let data = embeddedJSON(named: "ytInitialData", in: html),
              let root = try? JSONSerialization.jsonObject(with: data)
        else { return nil }

        var videos: [Video] = []
        var seen = Set<String>()
        var title: String?
        var hasMore = false

        func add(_ video: Video) {
            guard video.title != nil, seen.insert(video.videoID).inserted else { return }
            videos.append(video)
        }

        func walk(_ value: Any) {
            if let object = value as? [String: Any] {
                for (key, child) in object {
                    switch key {
                    case "lockupViewModel":
                        if let video = lockupVideo(child) { add(video) }
                    case "playlistVideoRenderer":
                        if let video = rendererVideo(child) { add(video) }
                    case "playlistMetadataRenderer":
                        title = title ?? (child as? [String: Any])?["title"].flatMap { $0 as? String }
                    case "continuationItemRenderer", "continuationItemViewModel":
                        hasMore = true
                    default:
                        walk(child)
                    }
                }
            } else if let array = value as? [Any] {
                array.forEach(walk)
            }
        }
        walk(root)

        if videos.count > maxVideos {
            videos = Array(videos.prefix(maxVideos))
            hasMore = true
        }
        return VideoPlaylist(id: id, title: title?.trimmedOrNil, videos: videos, hasMore: hasMore)
    }

    /// The newer layout: a "lockup" with the video's id and a title.
    private static func lockupVideo(_ value: Any) -> Video? {
        guard let lockup = value as? [String: Any],
              let id = lockup["contentId"] as? String, isPlausibleVideoID(id),
              (lockup["contentType"] as? String).map({ $0 == "LOCKUP_CONTENT_TYPE_VIDEO" }) ?? true
        else { return nil }
        let metadata = dig(lockup, "metadata", "lockupMetadataViewModel") as? [String: Any]
        let title = dig(metadata, "title", "content") as? String
        let rows = dig(metadata, "metadata", "contentMetadataViewModel", "metadataRows") as? [[String: Any]]
        let firstPart = (rows?.first?["metadataParts"] as? [[String: Any]])?.first
        let channel = dig(firstPart, "text", "content") as? String
        return Video(videoID: id, title: title?.trimmedOrNil, channel: channel?.trimmedOrNil,
                     durationSeconds: badgeDuration(in: lockup["contentImage"]))
    }

    /// The older layout.
    private static func rendererVideo(_ value: Any) -> Video? {
        guard let renderer = value as? [String: Any],
              let id = renderer["videoId"] as? String, isPlausibleVideoID(id)
        else { return nil }
        return Video(
            videoID: id,
            title: text(renderer["title"])?.trimmedOrNil,
            channel: text(renderer["shortBylineText"])?.trimmedOrNil,
            durationSeconds: (renderer["lengthSeconds"] as? String).flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil }
        )
    }

    /// The length printed on the poster, such as "13:41".
    private static func badgeDuration(in value: Any?) -> Double? {
        var found: Double?
        func walk(_ value: Any) {
            guard found == nil else { return }
            if let object = value as? [String: Any] {
                if let badge = object["thumbnailBadgeViewModel"] as? [String: Any],
                   let text = badge["text"] as? String, text.contains(":"),
                   let seconds = VideoLink.parseTimestamp(text), seconds > 0 {
                    found = seconds
                    return
                }
                object.values.forEach(walk)
            } else if let array = value as? [Any] {
                array.forEach(walk)
            }
        }
        if let value { walk(value) }
        return found
    }

    /// "simpleText", or the "runs" joined.
    private static func text(_ value: Any?) -> String? {
        guard let object = value as? [String: Any] else { return nil }
        if let simple = object["simpleText"] as? String { return simple }
        let runs = (object["runs"] as? [[String: Any]])?.compactMap { $0["text"] as? String }
        return runs.map { $0.joined() }
    }

    private static func dig(_ value: Any?, _ keys: String...) -> Any? {
        keys.reduce(value) { ($0 as? [String: Any])?[$1] }
    }

    private static func isPlausibleVideoID(_ id: String) -> Bool {
        (1...64).contains(id.count) && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    /// The JSON object assigned to `name` in one of the page's scripts.
    static func embeddedJSON(named name: String, in html: String) -> Data? {
        for marker in ["var \(name) = ", "window[\"\(name)\"] = ", "\(name) = "] {
            guard let start = html.range(of: marker)?.upperBound,
                  html[start...].first == "{",
                  let end = endOfObject(in: html[start...])
            else { continue }
            return Data(html[start..<end].utf8)
        }
        return nil
    }

    /// Just past the brace that closes the object `text` starts with,
    /// skipping braces inside strings.
    private static func endOfObject(in text: Substring) -> String.Index? {
        var depth = 0
        var inString = false
        var escaped = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if inString {
                if escaped { escaped = false }
                else if character == "\\" { escaped = true }
                else if character == "\"" { inString = false }
            } else {
                switch character {
                case "\"": inString = true
                case "{": depth += 1
                case "}":
                    depth -= 1
                    if depth == 0 { return text.index(after: index) }
                default: break
                }
            }
            index = text.index(after: index)
        }
        return nil
    }
}

extension VideoInfoFetcher {
    /// Reads a YouTube playlist's title and videos from its public page.
    /// Throws `notFound` for a private, deleted or empty playlist.
    public func playlist(id: String) async throws -> VideoPlaylist {
        var request = URLRequest(url: VideoPlaylist.pageURL(id: id), timeoutInterval: 20)
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        request.setValue("CONSENT=YES+1", forHTTPHeaderField: "Cookie")
        let data: Data
        let status: Int
        do {
            let (body, response) = try await load(request, .video)
            data = body
            status = (response as? HTTPURLResponse)?.statusCode ?? 200
        } catch {
            throw LinkInfoError.unavailable
        }
        switch status {
        case 200: break
        case 400..<500: throw LinkInfoError.notFound
        default: throw LinkInfoError.unavailable
        }
        guard let playlist = VideoPlaylist.parseYouTubePage(String(decoding: data, as: UTF8.self), id: id) else {
            throw LinkInfoError.unavailable
        }
        guard !playlist.videos.isEmpty else { throw LinkInfoError.notFound }
        return playlist
    }
}
