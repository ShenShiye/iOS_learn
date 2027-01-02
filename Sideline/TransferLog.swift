import SwiftUI

struct TransferKey: Hashable, Codable, Identifiable {
    let player: String
    let club: String
    var id: Self { self }
    var title: String { club.isEmpty ? player : "\(player) · \(club)" }

    func includes(_ entry: FanReport) -> Bool {
        guard entry.deal != nil, entry.story.title.localizedCaseInsensitiveContains(player) else { return false }
        return club.isEmpty || entry.mentions(club)
    }

    // Names in the suggestions have to recur in actual headlines. Requests that
    // identify both a player and a club use AND, never inferred destinations.
    static func suggestions(_ entries: [FanReport]) -> [TransferKey] {
        let names = """
        姆巴佩 哈兰德 萨拉赫 梅西 C罗 凯恩 萨卡 梅努 孙兴慜 贝林厄姆 维尼修斯 罗德里戈
        罗梅罗 格伊 拉什福德 加纳乔 桑乔 阿玛德 B费 赖斯 奥斯梅恩 维尔茨 恩佐
        穆西亚拉 伊尔迪兹 多夫比克 弗拉霍维奇 特尔 马丁内利 莱奥 伊萨克 王钰栋
        詹姆斯 库里 杜兰特 字母哥 追梦 穆迪 浓眉 杨瀚森 东契奇 哈登 威少 莫兰特
        巴特勒 约基奇 欧文 乔治 福克斯 特雷·杨 唐斯 伦纳德 塔图姆
        """
        let titles = entries.map(\.story.title).joined(separator: "\n")
        guard !titles.isEmpty else { return [] }
        let candidates = names.split(whereSeparator: \.isWhitespace).map(String.init)
        return candidates.compactMap { name -> (String, Int)? in
            let count = titles.components(separatedBy: name).count - 1
            return count >= 3 ? (name, count) : nil
        }.sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
            .prefix(8).map { TransferKey(player: $0.0, club: "") }
    }
}

struct TransferLog: View {
    let rows: [FanReport]
    let shelf: FanShelf
    @State private var player = ""
    @State private var club = ""
    @State private var scope = "全部"
    @State private var limit = 15
    @State private var suggestions = [TransferKey]()
    @FocusState private var focused: Bool
    @Environment(NewsDesk.self) private var desk

    private var query: TransferKey {
        TransferKey(player: player.trimmingCharacters(in: .whitespacesAndNewlines),
                    club: club.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var body: some View {
        let deals = rows.filter { $0.deal != nil }
        let key = query
        let filtered = deals.filter { entry in
            (key.player.isEmpty || key.includes(entry)) &&
            (key.club.isEmpty || entry.mentions(key.club)) &&
            (scope == "全部" || (scope == "官方消息" ? entry.deal == .announced : desk.follows.contains(where: entry.mentions)))
        }
        lookup(key, count: deals.filter { key.includes($0) }.count)
        if key.player.isEmpty && key.club.isEmpty {
            if !shelf.pins.isEmpty {
                HStack {
                    Text("我的追踪").font(.headline)
                    Spacer()
                    Text("本机保存").font(.caption).foregroundStyle(Pitch.muted)
                }
                ForEach(shelf.pins) { pin in
                    link(pin, matches: deals.filter { pin.includes($0) })
                }
            }
            if !suggestions.isEmpty {
                Text("近期常被提到").font(.headline)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions) { pin in
                            NavigationLink {
                                TransferTimeline(key: pin, shelf: shelf)
                            } label: {
                                Text(pin.player).font(.subheadline.bold()).foregroundStyle(Pitch.green)
                                    .padding(.horizontal, 15).frame(minHeight: 42)
                                    .background(Pitch.wash, in: Capsule())
                            }
                            .accessibilityIdentifier("deals.suggest")
                        }
                    }
                }.scrollIndicators(.hidden)
            }
        }
        HStack {
            Text("转会与交易").font(.headline)
            Spacer()
            Menu {
                Picker("筛选", selection: $scope) {
                    ForEach(["全部","关注","官方消息"], id: \.self) { Text($0) }
                }
            } label: { Label(scope, systemImage: "line.3.horizontal.decrease").font(.subheadline) }
        }
        if filtered.isEmpty {
            Text("暂时没找到匹配的转会报道。可试试球员简称，或取消球队限制。")
                .font(.subheadline).foregroundStyle(Pitch.muted)
        }
        ForEach(filtered.prefix(limit)) { row in
            FanHeadline(item: row.story, label: row.deal?.rawValue ?? "报道")
                .padding(.horizontal, 14).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
        }
        if filtered.count > limit { Button("查看更多报道") { limit += 15 } }
        Color.clear.frame(height: 1)
            .transaction { $0.animation = nil }
    }

    private func lookup(_ key: TransferKey, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").foregroundStyle(Pitch.muted)
                TextField("输入球员姓名或简称", text: $player)
                    .focused($focused).accessibilityIdentifier("deals.name")
                if !player.isEmpty || !club.isEmpty {
                    Button { player = ""; club = ""; focused = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Pitch.muted)
                    }.accessibilityLabel("清除球员和球队")
                }
            }.frame(minHeight: 36)
            Divider()
            HStack {
                Image(systemName: "shield").foregroundStyle(Pitch.muted)
                TextField("关联球队（选填）", text: $club)
                    .focused($focused).accessibilityIdentifier("deals.club")
            }.frame(minHeight: 36)
            if key.player.isEmpty {
                Text("输入球员名生成时间线。加上队名，可以分开看多家球队的传闻。")
                    .font(.caption).foregroundStyle(Pitch.muted).lineSpacing(2)
            } else if key.player.count > 32 || key.club.count > 32 {
                Text("球员名和队名各限 32 个字。").font(.footnote).foregroundStyle(Pitch.orange)
            } else {
                NavigationLink {
                    TransferTimeline(key: key, shelf: shelf)
                } label: {
                    HStack {
                        Label("查看时间线", systemImage: "clock.arrow.circlepath")
                        Spacer()
                        Text("\(count) 篇").monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .font(.subheadline.bold()).padding(.horizontal, 13)
                    .frame(minHeight: 44).foregroundStyle(.white)
                    .background(Pitch.field, in: RoundedRectangle(cornerRadius: 10))
                }
                .accessibilityIdentifier("deals.timeline")
            }
        }
        .autocorrectionDisabled()
        .padding(14).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 14))
        .task(id: rows.first?.id) {
            let entries = rows.filter { $0.deal != nil }
            suggestions = await Task.detached(priority: .utility) { TransferKey.suggestions(entries) }.value
        }
        .onChange(of: key) { limit = 15 }
    }

    private func link(_ key: TransferKey, matches: [FanReport]) -> some View {
        NavigationLink {
            TransferTimeline(key: key, shelf: shelf)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "pin.fill").foregroundStyle(Pitch.green)
                    Text(key.title).font(.headline)
                    Spacer()
                    Text("\(matches.count) 篇").font(.caption).foregroundStyle(Pitch.muted)
                    Image(systemName: "chevron.right").font(.caption)
                }
                Text(matches.first?.story.title ?? "还没有匹配的报道").font(.subheadline)
                    .lineLimit(2).foregroundStyle(Pitch.muted)
            }
            .multilineTextAlignment(.leading).padding(14).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain).accessibilityIdentifier("deals.pin")
    }
}

private struct TransferTimeline: View {
    let key: TransferKey
    let shelf: FanShelf
    @Environment(NewsDesk.self) private var desk
    @State private var oldestFirst = false

    var body: some View {
        let pinned = shelf.pins.contains(key)
        let matches = shelf.readable(desk.tickets).filter { key.includes($0) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 11) {
                    Text(key.title).font(.title2.bold())
                    HStack {
                        Text("已收录 \(matches.count) 篇").font(.subheadline)
                        Spacer()
                        Button { shelf.toggle(key) } label: {
                            Label(pinned ? "取消追踪" : "持续追踪", systemImage: pinned ? "pin.slash" : "pin.fill")
                                .font(.subheadline.bold()).padding(.horizontal, 14).frame(minHeight: 40)
                                .background(.white.opacity(0.16), in: Capsule())
                        }.accessibilityIdentifier("deals.follow")
                    }
                    Text("按球员名和关联球队归集，保留最近 30 天内已同步的报道。阶段按标题标注，交易结果以官方公告为准。")
                        .font(.caption).lineSpacing(3).foregroundStyle(.white.opacity(0.88))
                }
                .padding(17).foregroundStyle(.white).background(Pitch.field, in: RoundedRectangle(cornerRadius: 15))
                if matches.isEmpty {
                    ContentUnavailableView("暂时没有公开报道", systemImage: "newspaper",
                                           description: Text("可以先追踪，下次同步时自动匹配。"))
                } else {
                    Button {
                        oldestFirst.toggle()
                    } label: {
                        Label(oldestFirst ? "最早在前" : "最新在前", systemImage: "arrow.up.arrow.down")
                            .font(.subheadline.bold()).frame(minHeight: 38)
                    }
                    .accessibilityIdentifier("deals.order")
                    ForEach(oldestFirst ? Array(matches.reversed()) : matches) { row in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(spacing: 5) {
                                Text(row.story.date, format: .dateTime.month(.twoDigits).day(.twoDigits))
                                    .font(.caption.bold().monospacedDigit())
                                Text(row.story.date.clock).font(.caption2.monospacedDigit()).foregroundStyle(Pitch.muted)
                            }.frame(width: 50).padding(.top, 12)
                            VStack(spacing: 2) {
                                Circle().fill(row.deal == .announced ? Pitch.orange : Pitch.green).frame(width: 9, height: 9)
                                Rectangle().fill(Pitch.line).frame(width: 2)
                            }.padding(.top, 15)
                            FanHeadline(item: row.story, label: row.deal?.rawValue ?? "报道")
                                .padding(.horizontal, 12).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 11))
                        }
                    }
                }
            }.padding(14).frame(maxWidth: 740).frame(maxWidth: .infinity)
        }
        .background(Pitch.paper.ignoresSafeArea())
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle("转会档案").navigationBarTitleDisplayMode(.inline)
    }
}
