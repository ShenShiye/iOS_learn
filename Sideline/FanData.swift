import Foundation
import Observation

enum SquadTopic: String, Codable, CaseIterable {
    case injury = "伤缺", doubt = "出战存疑", returnPlay = "恢复动态", ban = "停赛", lineup = "首发名单"
}

enum DealStage: String, Codable {
    case rumor = "意向传闻", report = "媒体报道", talks = "接触谈判", offer = "报价动态"
    case agreement = "据报谈妥", medical = "体检消息", denied = "否认 / 受阻", announced = "官方消息"
}

enum BriefTopic: String, Codable {
    case result = "赛果", ranking = "排名", performance = "个人表现", move = "转会", availability = "阵容"
}

private struct HeadlineRule {
    let expression: NSRegularExpression
    init(_ pattern: String) {
        expression = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }
    func matches(_ title: String) -> Bool {
        expression.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)) != nil
    }
}

struct FanReport: Identifiable, Codable {
    let story: Story
    let squad: SquadTopic?
    let deal: DealStage?
    let brief: BriefTopic?
    let matchID: String?
    var id: URL { story.id }

    private static let squadRules: [(SquadTopic, HeadlineRule)] = [
        (.ban, .init("停赛|禁赛|累计黄牌|累积黄牌|红牌追加")),
        (.doubt, .init("出战成疑|出战存疑|出场成疑|出战待定|赛前决定|能否出战|可能缺席|可能缺阵|大概率缺阵")),
        (.returnPlay, .init("复出|伤愈|伤势恢复|回归合练|恢复训练|恢复合练|重返赛场|康复训练|解除禁赛")),
        (.injury, .init("伤病报告|伤退|伤缺|伤停|伤情|伤势|伤员|韧带|扭伤|拉伤|因伤|因病|赛季报销|受伤离场|缺席.{0,10}(比赛|训练|合练|对阵)|将缺阵|伤病名单|接受手术")),
        (.lineup, .init("首发[:：]|首发出炉|首发名单|首发公布|公布首发|公布.{0,8}大名单|公布.{0,8}首发"))
    ]
    private static let transferWords = HeadlineRule("转会|转投|敲定|寻求交易|交易|报价|求购|引进|租借|签约|签下|加盟|外租|买断|有意引|离队|离队在即|冬窗|夏窗|达成协议|续约|签新援|租金|解约|官宣|体检|新东家|补强|here we go|HWG")
    private static let dealRules: [(DealStage, HeadlineRule)] = [
        (.denied, .init("辟谣|否认|告吹|拒绝|拒赴|无意|不会加盟|暂无接触|谈崩|未达成|并未达成|尚未达成|叫停|没有报价|未报价|尚未报价|没有接触|搁浅|不属实")),
        (.medical, .init("体检")),
        (.agreement, .init("达成.{0,5}协议|达成一致|已谈妥|已敲定|here we go|HWG")),
        (.offer, .init("报价|求购|出价|要价")),
        (.talks, .init("谈判|谈妥|接触|商谈|洽谈|磋商|谈判中")),
        (.rumor, .init("有意|关注|追逐|考虑|传闻|感兴趣|或将|希望引进|寻求"))
    ]
    private static let official = HeadlineRule("(?:官方[:：]|正式官宣|官方宣布|官宣[:：])")
    private static let confirmedMove = HeadlineRule("加盟|签下|转会至|交易完成|达成交易|正式交易|交易至|续约|离队|解约|租借|外租|买断|签约|签署|转投")
    private static let speculative = HeadlineRule("预测|可能|或将|有望|尚未|还未|未官宣|待官宣|即将|接近|将会|预计|尚无|有意|将达成|会是|未能|[?？]|寻求|希望|争取|力争|能否|尝试|有待|尚待|计划|仍需")
    private static let standings = HeadlineRule("积分榜|排名变化|战绩榜|升至第|排名升至|跌至第|排名更新|东西部排名")
    private static let performance = HeadlineRule("三双|两双|帽子戏法|梅开二度|独造[两三四五0-9]|全场最高|砍下|轰下|刷新.{0,5}纪录|生涯新高|[3-9][0-9]分[0-9]+[板助篮]")
    private static let skip = HeadlineRule("回顾|历史上的今天|一年前|竞猜|预测比分|足彩|梦幻足球|你怎么看|盘点|近十年")

    static func relevant(tags: String, title: String, path: String) -> Bool {
        path.contains("/match") || tags.contains(",转会,") || transferWords.matches(title) ||
        squadRules.contains { $0.1.matches(title) } || standings.matches(title) || performance.matches(title)
    }

    init?(_ story: Story) {
        let title = story.title
        let file = story.url.lastPathComponent
        var eventID: String?
        if file.hasPrefix("match") {
            let digits = file.dropFirst(5).prefix(while: \.isNumber)
            if !digits.isEmpty && file.contains("date") { eventID = String(digits) }
        }
        let roster = Self.squadRules.first { rule in
            guard rule.1.matches(title) else { return false }
            return rule.0 != .lineup || !Self.speculative.matches(title)
        }?.0
        var movement: DealStage?
        if eventID == nil && (story.tags.contains("转会") || Self.transferWords.matches(title)) {
            let stage = Self.dealRules.first { $0.1.matches(title) }?.0 ?? .report
            let tentative = Self.speculative.matches(title)
            if stage == .denied {
                movement = .denied
            } else if Self.official.matches(title) && Self.confirmedMove.matches(title) && !tentative {
                movement = .announced
            } else if stage == .agreement && tentative {
                movement = .report
            } else {
                movement = stage
            }
        }
        var section: BriefTopic?
        if eventID != nil { section = .result }
        else if Self.standings.matches(title) && !Self.speculative.matches(title) { section = .ranking }
        else if Self.performance.matches(title) { section = .performance }
        else if movement != nil { section = .move }
        else if roster != nil { section = .availability }
        guard section != nil, !Self.skip.matches(title) else { return nil }
        self.story = story
        matchID = eventID
        squad = eventID == nil ? roster : nil
        deal = movement
        brief = section
    }

    func mentions(_ word: String) -> Bool {
        MatchIndex.names(for: word).contains { name in
            if story.tags.contains(name) { return true }
            if name == "米兰" { return story.title.replacingOccurrences(of: "国际米兰", with: "").contains("米兰") }
            return story.title.localizedCaseInsensitiveContains(name)
        }
    }
}

// An overnight edition keeps its local date during the day. After midnight, include
// reports since yesterday evening, even across daylight-saving changes.
struct MorningEdition {
    let from: Date
    let through: Date
    let rows: [FanReport]

    init(_ reports: [FanReport], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let prior = calendar.date(byAdding: .day, value: -1, to: today)!
        let start = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: prior)!
        let end = min(now, calendar.date(bySettingHour: 14, minute: 0, second: 0, of: today)!)
        from = start
        through = end
        rows = reports.filter { $0.story.date >= start && $0.story.date <= end }
    }

    func highlights(following: [String]) -> [(String, FanReport)] {
        var used = Set<URL>()
        var selected = [(String, FanReport)]()
        func pick(_ label: String, _ predicate: (FanReport) -> Bool) {
            guard let row = rows.first(where: { !used.contains($0.id) && predicate($0) }) else { return }
            selected.append((label, row))
            used.insert(row.id)
        }
        if !following.isEmpty {
            pick("我的关注") { $0.brief == .result && following.contains(where: $0.mentions) }
            if selected.isEmpty { pick("我的关注") { following.contains(where: $0.mentions) } }
        }
        for source in [FeedSource.football, .basketball] {
            let label = source == .football ? "足球战报" : "NBA 战报"
            pick(label) { $0.brief == .result && $0.story.source == source && $0.story.title.contains("爆冷") }
            if !selected.contains(where: { $0.0 == label }) {
                pick(label) { $0.brief == .result && $0.story.source == source }
            }
        }
        pick("排名变化") { $0.brief == .ranking }
        pick("个人表现") { $0.brief == .performance }
        pick("转会动态") { $0.deal == .announced || $0.deal == .agreement }
        if !selected.contains(where: { $0.0 == "转会动态" }) { pick("转会动态") { $0.deal != nil } }
        if selected.count < 6 { pick("阵容消息") { $0.squad != nil } }
        return selected
    }
}

actor FanArchive {
    static let shared = FanArchive()
    private let file = URL.applicationSupportDirectory.appending(path: "FanReports-v1.json")
    private var saved: [FanReport]?

    func cached() -> [FanReport] {
        if let saved { return saved }
        let data = try? Data(contentsOf: file)
        let decoded = data.flatMap { try? JSONDecoder().decode([FanReport].self, from: $0) } ?? []
        saved = decoded
        return decoded
    }

    func update(_ latest: [Story]) async throws -> [FanReport] {
        let pages = await MatchArchive.shared.fanPages()
        let previous = cached()
        var merged = [URL: FanReport]()
        for report in previous { merged[report.id] = report }
        let now = Date.now
        for (source, page) in pages {
            try Task.checkCancellation()
            let batch = try? SportsFeed.parse(page, source: source, fanMode: true)
            for story in batch ?? [] where merged[story.id]?.story.title != story.title {
                if let row = FanReport(story) { merged[row.id] = row }
            }
        }
        for story in latest where story.source != .market {
            if let row = FanReport(story) { merged[row.id] = row }
        }
        try Task.checkCancellation()
        var transfers = 0
        let result = merged.values.sorted {
            $0.story.date == $1.story.date ? $0.id.absoluteString < $1.id.absoluteString : $0.story.date > $1.story.date
        }.filter { row in
            let age = now.timeIntervalSince(row.story.date)
            guard age >= 0 else { return false }
            if row.deal != nil {
                transfers += 1
                return age <= 30 * 86400 && transfers <= 3200
            }
            return age <= (row.squad != nil ? 7 : 2) * 86400
        }
        if !result.isEmpty, let data = try? JSONEncoder().encode(result) {
            PressCache.write(data, at: file)
            saved = result
        }
        await FeedHealth.shared.record("fanReports", String(result.count))
        return result
    }
}

@MainActor @Observable
final class FanShelf {
    private(set) var pins = Local.load("transfer.pins.1", [TransferKey]())

    func toggle(_ key: TransferKey) {
        if pins.contains(key) { pins.removeAll { $0 == key } }
        else { pins.insert(key, at: 0) }
        Local.save(pins, "transfer.pins.1")
    }

    private(set) var rows: [FanReport] = []
    private(set) var loading = false
    private var revision = 0

    func update(_ latest: [Story]) async {
        revision += 1
        let version = revision
        loading = true
        defer { if revision == version { loading = false } }
        if rows.isEmpty { rows = await FanArchive.shared.cached() }
        if let refreshed = try? await FanArchive.shared.update(latest), !Task.isCancelled, version == revision {
            rows = refreshed
        }
    }

    func readable(_ tickets: TicketBook) -> [FanReport] {
        guard !tickets.active.isEmpty else { return rows }
        let allowed = Set(tickets.visible(rows.map(\.story)).map(\.id))
        return rows.filter { allowed.contains($0.id) && $0.matchID.map(tickets.shields) != true }
    }
}
