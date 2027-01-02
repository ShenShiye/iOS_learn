import Foundation

typealias ScoreState = ScoreActivity.ContentState

struct ScoreRow: Sendable {
    let id: String
    let league: League?
    let date: Date
    let left: String
    let right: String
    let url: URL
    let state: ScoreState

    func fixture(known: Fixture?, label: League?) -> Fixture? {
        if let known { return known }
        guard let category = label ?? league else { return nil }
        return Fixture(id: id, league: category, round: category.rawValue, date: date,
                       left: left, right: right, logos: [], url: url)
    }

    func oriented(to game: Fixture) -> ScoreState? {
        guard game.id == id else { return nil }
        // NBA lists the visiting team on the left. Prefer matching the actual fixture names
        // when they differ from the score provider's default presentation order.
        var result = state
        if left == game.right && right == game.left {
            result.left = state.right
            result.right = state.left
        }
        return result
    }
}

enum ScoreFeed {
    private static let hosts = ["bifen4pc.qiumibao.com", "bifen4m.qiumibao.com"]
    private static let knownLeagues: [String: League] = ["924": .nba, "18": .championship]

    static func current() async throws -> [ScoreRow] {
        for host in hosts {
            try Task.checkCancellation()
            if let data = try? await request(host: host, path: "list.htm"),
               let rows = try? parse(data) { return rows }
        }
        throw URLError(.cannotLoadFromNetwork)
    }

    static func detail(id: String, start: Date) async -> ScoreRow? {
        guard id.allSatisfy(\.isNumber), !id.isEmpty else { return nil }
        let day = String(Web.chinaClock().string(from: start).prefix(10))
        guard let data = try? await request(host: hosts[0], path: "\(day)/\(id).htm"),
              let result = try? parse(data).first, result.id == id else { return nil }
        return result
    }

    private static func request(host: String, path: String) async throws -> Data {
        let url = URL(string: "https://\(host)/json/\(path)")!
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6)
        req.setValue("Sideline/1.3 (iOS sports reader)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.host == host, http.url?.scheme == "https", data.count <= 2_000_000 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    static func parse(_ data: Data, checked: Date = .now) throws -> [ScoreRow] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }
        let rows = root["list"] as? [[String: Any]] ?? [root]
        let clock = Web.chinaClock(minutes: true)
        let result = rows.compactMap { item -> ScoreRow? in
            func field(_ key: String) -> String {
                if let number = item[key] as? NSNumber { return number.stringValue }
                return (item[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let id = field("id")
            let home = field("home_team"), away = field("visit_team")
            let path = field("url")
            guard ["football", "basketball"].contains(field("type")), !home.isEmpty, !away.isEmpty,
                  !id.isEmpty, id.allSatisfy(\.isNumber),
                  let date = clock.date(from: field("start")),
                  path.hasPrefix("/zhibo/"), path.hasSuffix("/match\(id)v.htm"),
                  let url = URL(string: "https://www.zhibo8.com" + path) else { return nil }

            let flip = field("rightishome") == "1"
            let period = field("period_cn").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            var state: ScoreState
            switch field("state") {
            case "2", "3":
                guard let a = Int(field("home_score")), let b = Int(field("visit_score")),
                      (0...999).contains(a), (0...999).contains(b) else { return nil }
                let final = field("state") == "3"
                state = ScoreState(phase: final ? .final : .playing,
                                   period: final ? "完赛" : (period.isEmpty ? "进行中" : period),
                                   left: flip ? b : a, right: flip ? a : b, checked: checked)
            case "4","5","6","7":
                state = ScoreState(phase: .interrupted, period: period.isEmpty ? "暂缓" : period, checked: checked)
            default: return nil
            }
            return ScoreRow(id: id, league: knownLeagues[field("leagueid")], date: date,
                            left: flip ? away : home, right: flip ? home : away, url: url, state: state)
        }
        if result.isEmpty && !rows.isEmpty { throw URLError(.cannotParseResponse) }
        return result
    }

    // The desktop site removes some games after kickoff. The mobile schedule still
    // supplies their competition labels, joined by immutable game ID (never by name).
    static func liveLeagues() async -> [String: League] {
        guard let data = try? await Web.data(URL(string: "https://m.zhibo8.com/")!) else { return [:] }
        let rows = Web.matches(#"<li [^>]*label="([^"]+)"[^>]*id="saishi(\d+)""#, String(decoding: data, as: UTF8.self))
        var found = [String: League]()
        for row in rows {
            if let league = row[0].split(separator: ",").compactMap({ League(rawValue: String($0)) }).first,
               league != .market { found[row[1]] = league }
        }
        return found
    }
}
