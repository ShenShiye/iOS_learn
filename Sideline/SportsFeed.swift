import Foundation

enum PressCache {
    static let directory = URL.cachesDirectory.appending(path: "Press", directoryHint: .isDirectory)
    static let edition = URL.applicationSupportDirectory.appending(path: "LatestEdition.json")

    static func write(_ data: Data, at url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    static func cover(_ story: Story) -> URL {
        directory.appending(path: story.url.lastPathComponent + ".cover")
    }

    static func initialNews() -> [Story] {
        guard let data = try? Data(contentsOf: directory.appending(path: "latest.json")),
              let entries = try? JSONDecoder().decode([Story].self, from: data) else { return [] }
        return entries.filter { $0.url.scheme == "https" && $0.url.host == $0.source.url.host }
    }

    static func prune() async {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) else { return }
        let photos = files.filter { $0.pathExtension == "cover" }.compactMap { file -> (URL, Int, Date)? in
            guard let info = try? file.resourceValues(forKeys: keys) else { return nil }
            return (file, info.fileSize ?? 0, info.contentModificationDate ?? .distantPast)
        }
        var total = 0
        for (file, size, _) in photos.sorted(by: { $0.2 > $1.2 }) {
            total += size
            if total > 80 * 1024 * 1024 { try? FileManager.default.removeItem(at: file) }
        }
    }
}

// Aggregate local diagnostic counts only. No article text, searches or user data.
actor FeedHealth {
    static let shared = FeedHealth()
    private var reports: [String: String] = [:]
    private var imageCounts: [String: Int] = [:]
    func record(_ key: String, _ status: String) {
        reports[key] = status
        if let data = try? JSONEncoder().encode(reports) {
            PressCache.write(data, at: URL.cachesDirectory.appending(path: "FeedStatus.json"))
        }
    }
    func image(_ outcome: String) {
        imageCounts[outcome, default: 0] += 1
        let count = imageCounts[outcome] ?? 0
        if count <= 12 || count.isMultiple(of: 5) { record("cover." + outcome, String(count)) }
    }
}

enum League: String, CaseIterable, Codable, Identifiable, Sendable {
    case market = "德转", england = "英超", china = "中超", nba = "NBA"
    case spain = "西甲", italy = "意甲", germany = "德甲", france = "法甲"
    case championship = "英冠"
    static let channels = allCases.filter { $0 != .championship }
    var id: Self { self }
    var source: FeedSource { self == .market ? .market : self == .nba ? .basketball : .football }
}

enum FeedSource: String, CaseIterable, Codable, Sendable {
    case football = "足球", basketball = "NBA", market = "德转"

    var url: URL {
        switch self {
        case .football: URL(string: "https://news.zhibo8.com/zuqiu/more.htm")!
        case .basketball: URL(string: "https://news.zhibo8.com/nba/more.htm")!
        case .market: URL(string: "https://www.transfermarkt.com/rss/news")!
        }
    }
}

struct Story: Codable, Identifiable, Hashable, Sendable {
    let url: URL
    let title: String
    var date: Date
    let source: FeedSource
    let tags: [String]
    let credit: String
    var image: URL?
    var excerpt = ""

    var id: URL { url }
    var leagues: [League] { tags.compactMap(League.init(rawValue:)) }
    var byline: String { source == .market ? "Transfermarkt" : "直播吧" }
    var topics: [String] {
        tags.filter { !["足球","篮球","中国足球","中国篮球"].contains($0) && $0.count <= 20 }
    }

    func matches(_ word: String, translated: String?) -> Bool {
        [title, translated ?? "", tags.joined(separator: " "), credit, byline].contains {
            $0.localizedCaseInsensitiveContains(word)
        }
    }
}

enum Web {
    static func data(_ url: URL, limit: Int = 5_000_000, cached: Bool = false, unmeteredOnly: Bool = false) async throws -> Data {
        guard url.scheme == "https" else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: cached ? .returnCacheDataElseLoad : .reloadRevalidatingCacheData,
                                 timeoutInterval: 14)
        request.setValue("Sideline/1.0 (iOS sports reader)", forHTTPHeaderField: "User-Agent")
        if unmeteredOnly {
            request.allowsCellularAccess = false
            request.allowsExpensiveNetworkAccess = false
            request.allowsConstrainedNetworkAccess = false
        }
        let (data, response) = try await requestWithRetry(request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", let finalHost = http.url?.host,
              finalHost == url.host ||
              (url.host?.hasSuffix(".zhibo8.com") == true && (finalHost.hasSuffix(".zhibo8.com") || finalHost.hasSuffix(".zhibo8.cc"))) ||
              (url.host?.hasSuffix(".duoduocdn.com") == true && finalHost.hasSuffix(".duoduocdn.com")),
              data.count <= limit else { throw URLError(.badServerResponse) }
        return data
    }

    private static func requestWithRetry(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await URLSession.shared.data(for: request)
        } catch let error as URLError where [.networkConnectionLost, .cannotConnectToHost, .timedOut].contains(error.code) {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(600))
            var retry = request
            retry.cachePolicy = .reloadIgnoringLocalCacheData
            retry.timeoutInterval = 10
            return try await URLSession.shared.data(for: retry)
        }
    }

    static func photo(_ raw: String) -> URL? {
        var path = raw.replacingOccurrences(of: "&amp;", with: "&")
        if path.hasPrefix("//") { path = "https:" + path }
        if path.hasPrefix("http://") { path = "https://" + path.dropFirst(7) }
        guard let url = URL(string: path), url.scheme == "https", let host = url.host,
              host.hasSuffix(".duoduocdn.com") || host == "img.a.transfermarkt.technology"
                || host == "tmssl.akamaized.net" else { return nil }
        return url
    }

    static func matches(_ pattern: String, _ html: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        return regex.matches(in: html, range: NSRange(html.startIndex..., in: html)).map { match in
            (1..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: html).map { String(html[$0]) } ?? ""
            }
        }
    }

    static func plain(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "<[^>]{1,600}>", with: "", options: .regularExpression)
        for (entity, value) in [("&quot;","\""),("&#39;","'"),("&nbsp;"," "),("&lsquo;","‘"),("&rsquo;","’"),
                                ("&ldquo;","“"),("&rdquo;","”"),("&euro;","€"),("&pound;","£"),
                                ("&ndash;","–"),("&mdash;","—"),("&lt;","<"),("&gt;",">"),("&amp;","&")] {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func chinaClock(minutes: Bool = false) -> DateFormatter {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = TimeZone(identifier: "Asia/Shanghai")
        clock.dateFormat = minutes ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd HH:mm:ss"
        return clock
    }
}

enum SportsFeed {
    static func load(_ source: FeedSource) async throws -> [Story] {
        func fetch(_ url: URL) async throws -> [Story] {
            let data = try await Web.data(url)
            let articles = try parse(data, source: source)
            await MatchArchive.shared.remember(data, from: source)
            return articles
        }
        do {
            return try await fetch(source.url)
        } catch {
            await FeedHealth.shared.record(source.rawValue + ".primary", String((error as NSError).code))
            try Task.checkCancellation()
            if source == .market {
                let alternate = URL(string: "https://www.transfermarkt.co.uk/rss/news")!
                return try parse(try await Web.data(alternate), source: source)
            }
            let alternate = source.url.absoluteString.replacingOccurrences(of: "zhibo8.com/", with: "zhibo8.cc/")
            return try await fetch(URL(string: alternate)!)
        }
    }

    static func parse(_ data: Data, source: FeedSource, match: MatchIndex? = nil, fanMode: Bool = false) throws -> [Story] {
        if source == .market { return try MarketRSS.read(data) }
        // The public archives contain thousands of entries. Only scan the recent section.
        let html = String(decoding: data.prefix(match == nil && !fanMode ? 520_000 : data.count), as: UTF8.self)
        let rows = Web.matches(#"<li data-label="([^"]*)">\s*<span class="articleTitle"><a [^>]*?href="(?:https:)?//news\.zhibo8\.com/((?:zuqiu|nba)/[\d-]+/[a-z0-9_-]+\.htm)"[^>]*>(.*?)</a></span>\s*<span class="source">(.*?)</span>\s*<span class="postTime">([^<]+)</span>"#, html)
        let clock = Web.chinaClock()
        var result: [Story] = []
        var seen = Set<URL>()
        var counts: [League: Int] = [:]
        var sides: [MatchIndex.Side: Int] = [:]
        let categories = League.channels.filter { $0.source == source }
        for fields in rows {
            if fanMode {
                try Task.checkCancellation()
                if !FanReport.relevant(tags: fields[0], title: fields[2], path: fields[1]) { continue }
            }
            if let match {
                try Task.checkCancellation()
                guard (match.left + match.right).contains(where: { fields[0].contains($0) || fields[2].contains($0) }) else { continue }
            }
            let tags = fields[0].split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
            let leagues = categories.filter { tags.contains($0.rawValue) }
            let side = match?.side(tags: tags, title: fields[2])
            if fanMode {
                guard !leagues.isEmpty else { continue }
            } else if match != nil {
                guard let side, sides[side, default: 0] < 16 else { continue }
            } else if !leagues.contains(where: { counts[$0, default: 0] < 40 }) { continue }
            guard !tags.contains(where: { ["足彩","彩经","竞彩"].contains($0) }),
                  let url = URL(string: "https://news.zhibo8.com/" + fields[1]),
                  let date = clock.date(from: fields[4]), seen.insert(url).inserted else { continue }
            let title = Web.plain(fields[2])
            guard !title.isEmpty else { continue }
            result.append(Story(url: url, title: title, date: date, source: source,
                                tags: tags, credit: Web.plain(fields[3])))
            if fanMode { continue }
            if let side {
                sides[side, default: 0] += 1
                continue
            }
            leagues.forEach { counts[$0, default: 0] += 1 }
            if categories.allSatisfy({ counts[$0, default: 0] >= 40 }) { break }
        }
        if let match { return match.reports(result) }
        guard !result.isEmpty else { throw URLError(.cannotParseResponse) }
        return result.sorted { $0.date > $1.date }
    }

    // A stable article path joins the desktop archive (tags and timestamps)
    // to the mobile edition (cover photographs), irrespective of their order.
    static func covers() async -> [String: URL] {
        let url = URL(string: "https://m.zhibo8.com/news.htm")!
        do {
            let parsed = parseCovers(try await Web.data(url))
            await FeedHealth.shared.record("index", String(parsed.count))
            return parsed
        } catch {
            await FeedHealth.shared.record("index.error", String((error as NSError).code))
            return [:]
        }
    }

    static func parseCovers(_ data: Data) -> [String: URL] {
        let html = String(decoding: data, as: UTF8.self)
        let rows = Web.matches(#"href="/?news/web/([^"]+)">\s*<img [^>]*?data-src="([^"]+)""#, html)
        var images: [String: URL] = [:]
        for row in rows {
            if let image = Web.photo(row[1]) { images["/" + row[0]] = image }
        }
        return images
    }

    static func metadata(_ story: Story) async -> (URL?, String) {
        guard let data = try? await Web.data(story.url, cached: true) else { return (nil, "") }
        let html = String(decoding: data, as: UTF8.self)
        let summary = Web.matches(#"<meta name="description" content="([^"]+)""#, html).first?[0] ?? ""
        let image = Web.matches(#"<meta property="og:image" content="([^"]+)""#, html).first?[0]
            ?? Web.matches(#"<img [^>]*?src="((?:https?:)?//tu\.duoduocdn\.com/uploads/[^"]+)""#, html).first?[0]
        return (image.flatMap(Web.photo), Web.plain(summary))
    }
}

actor StoryMetadata {
    static let shared = StoryMetadata()
    private var cache: [URL: (URL?, String)] = [:]
    private var pending: [URL: Task<(URL?, String), Never>] = [:]

    func read(_ story: Story) async -> (URL?, String) {
        if let cached = cache[story.url] { return cached }
        if let task = pending[story.url] { return await task.value }
        let task = Task { await SportsFeed.metadata(story) }
        pending[story.url] = task
        let value = await task.value
        pending[story.url] = nil
        if value.0 != nil || !value.1.isEmpty {
            if cache.count >= 200 { cache.removeAll(keepingCapacity: true) }
            cache[story.url] = value
        }
        return value
    }
}

private final class MarketRSS: NSObject, XMLParserDelegate {
    private var fields: [String: String] = [:]
    private var inItem = false
    private var text = ""
    private var items: [Story] = []
    private var seen = Set<URL>()
    private let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        return formatter
    }()

    static func read(_ data: Data) throws -> [Story] {
        let parser = XMLParser(data: data)
        let feed = MarketRSS()
        parser.delegate = feed
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), !feed.items.isEmpty else { throw URLError(.cannotParseResponse) }
        return feed.items.sorted { $0.date > $1.date }
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        if elementName == "item" { inItem = true; fields.removeAll() }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA data: Data) { text += String(decoding: data, as: UTF8.self) }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard inItem else { return }
        if elementName != "item" {
            fields[elementName] = Web.plain(text)
            return
        }
        inItem = false
        guard let link = fields["link"], let url = URL(string: link),
              url.scheme == "https", ["www.transfermarkt.com","www.transfermarkt.co.uk"].contains(url.host ?? ""),
              let title = fields["title"], !title.isEmpty,
              let date = fields["pubDate"].flatMap(clock.date(from:)), seen.insert(url).inserted else { return }
        items.append(Story(url: url, title: title, date: date, source: .market, tags: ["德转"],
                           credit: "Transfermarkt", excerpt: fields["description"] ?? ""))
    }
}
