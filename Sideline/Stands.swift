import SwiftUI

struct Stands: View {
    @Environment(NewsDesk.self) private var desk
    @AppStorage("compact") private var compact = false
    @State private var choice = "最新"
    @State private var showingSearch = false
    @State private var query = ""
    @FocusState private var focused: Bool
    @State private var reading: [Story] = []
    @State private var away = false
    @State private var notice = ""
    @State private var showSources = false
    @State private var scrollID = UUID()
    @Environment(\.dynamicTypeSize) private var size
    private let labels = ["最新", "关注"] + League.channels.map(\.rawValue)

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var league: League? { showingSearch ? nil : League(rawValue: choice) }

    private func selection(_ rows: [Story]) -> [Story] {
        let stories = desk.tickets.visible(rows)
        if showingSearch {
            return term.isEmpty ? [] : stories.filter { $0.matches(term, translated: desk.chinese[$0.title]) }
        }
        if choice == "关注" { return stories.filter(desk.followed) }
        if let league { return stories.filter { $0.leagues.contains(league) } }
        return stories
    }

    private var waiting: Int {
        guard away, !reading.isEmpty, reading.first != desk.stories.first else { return 0 }
        let old = Set(reading.map(\.id))
        return selection(desk.stories).filter { !old.contains($0.id) }.count
    }

    var body: some View {
        let articles = selection(reading)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                if showingSearch { search } else {
                    heading
                    Strip(labels: labels, choice: $choice)
                }
                Rectangle().fill(Pitch.line).frame(height: 0.5)
            }
            .background(Pitch.surface)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !desk.tickets.active.isEmpty {
                        TicketShelf(games: desk.tickets.active, compact: true)
                    }
                    if showingSearch {
                        searchDetails
                    } else if choice == "关注" {
                        following
                    }
                    if !desk.failures.isEmpty, !desk.busy {
                        Button { showSources = true } label: {
                            Label("\(desk.failures.map(\.rawValue).sorted().joined(separator: "、")) 暂未更新 · 查看来源",
                                  systemImage: "clock.arrow.circlepath")
                                .font(.footnote).foregroundStyle(Pitch.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 6)
                    }
                    if let league, league == .market && desk.translationFailed {
                        Button("德转部分内容暂未翻译，点此重试") { desk.revision += 1 }
                            .font(.footnote).padding(.horizontal, 6)
                    }
                    if !articles.isEmpty {
                        TimelineView(.everyMinute) { time in
                            if compact || size.isAccessibilitySize || showingSearch {
                                NewsList(items: articles, now: time.date)
                            } else {
                                Waterfall(items: articles, league: league, now: time.date)
                            }
                        }
                    } else if desk.busy && !showingSearch {
                        ProgressView("正在取回报道").frame(maxWidth: .infinity, minHeight: 220)
                    } else if let league, desk.tickets.active.contains(where: { $0.league == league }) {
                        ContentUnavailableView("防剧透已开启", systemImage: "eye.slash",
                                               description: Text("开赛后的\(league.rawValue)报道已隐藏，看完回放再拆票。"))
                    } else if !showingSearch || !term.isEmpty {
                        empty
                    }
                }
                .frame(maxWidth: 800)
                .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .id(scrollID)
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await refresh() }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 120 } action: { _, value in
                away = value
                if !value { reading = desk.stories }
            }
            .overlay(alignment: .top) {
                if waiting > 0 {
                    Button { reset() } label: {
                        Label("有 \(waiting) 条新报道", systemImage: "arrow.up").font(.subheadline.bold())
                            .foregroundStyle(.white).padding(12).background(Pitch.field, in: Capsule())
                    }
                    .padding(.top, 10)
                } else if !notice.isEmpty {
                    Text(notice).font(.footnote.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.black.opacity(0.82), in: Capsule())
                        .padding(.top, 10).allowsHitTesting(false)
                }
            }
        }
        .background(Pitch.paper.ignoresSafeArea())
        .onChange(of: desk.stories, initial: true) { _, latest in
            if !away || reading.isEmpty {
                reading = latest
            } else {
                let updated = Dictionary(latest.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                reading = reading.map { updated[$0.id] ?? $0 }
            }
        }
        .onChange(of: choice) { reset() }
        .onChange(of: showingSearch) { reset() }
        .onChange(of: query) { reset() }
        .onChange(of: desk.tickets.active) { reading = desk.stories }
        .task(id: notice) {
            guard !notice.isEmpty else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            notice = ""
        }
        .sheet(isPresented: $showSources) { SourceSheet() }
    }

    private func reset() {
        reading = desk.stories
        away = false
        notice = ""
        scrollID = UUID()
    }

    private func refresh() async {
        guard !desk.busy else { return }
        let ids = Set(reading.map(\.id))
        await desk.refresh(force: true)
        reading = desk.stories
        let count = selection(reading).filter { !ids.contains($0.id) }.count
        let failed = league.map { desk.failures.contains($0.source) } ?? !desk.failures.isEmpty
        if failed { notice = "部分来源暂未更新" }
        else { notice = count > 0 ? "新增 \(count) 条报道" : "暂时没有新报道" }
    }

    private var heading: some View {
        HStack(spacing: 0) {
            Button { showSources = true } label: {
                HStack(spacing: 8) {
                    Image("Mark").resizable().frame(width: 32, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
                    Text("边线").font(.system(size: 27, weight: .black)).italic().foregroundStyle(Pitch.green)
                    if !size.isAccessibilitySize {
                        let sync = league.flatMap { desk.sync($0.source) } ?? (league == nil ? desk.newestSync : nil)
                        Text(desk.busy ? "更新中" : (sync.map { Calendar.current.isDateInToday($0) ? $0.clock + " 更新" : $0.ago(.now) } ?? (desk.stories.isEmpty ? "来源" : "离线缓存")))
                            .font(.caption.monospacedDigit()).foregroundStyle(Pitch.muted)
                            .lineLimit(1).padding(.leading, 3)
                    }
                }
                .frame(minHeight: 48)
            }
            .buttonStyle(.plain).accessibilityLabel("边线，查看来源与刷新设置")
            Spacer(minLength: 0)
            ToolButton(symbol: compact ? "square.grid.2x2" : "list.bullet", name: compact ? "双列看台" : "切换快讯") {
                compact.toggle()
                reset()
            }
            ToolButton(symbol: "magnifyingglass", name: "搜索新闻") {
                showingSearch = true
                focused = true
            }
            ToolButton(symbol: "arrow.clockwise", name: "刷新新闻", busy: desk.busy) { Task { await refresh() } }
        }
        .padding(.leading, 16).padding(.trailing, 5).padding(.top, 5)
    }

    private var search: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Pitch.muted)
                TextField("球队、球员或联赛", text: $query)
                    .focused($focused).autocorrectionDisabled().submitLabel(.search)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .accessibilityLabel("清空搜索")
                }
            }
            .padding(12)
            .background(Pitch.paper, in: RoundedRectangle(cornerRadius: 10))
            Button("取消") { query = ""; showingSearch = false }
        }
        .padding(14)
    }

    @ViewBuilder private var searchDetails: some View {
        if term.isEmpty {
            VStack(alignment: .leading, spacing: 15) {
                Text("试试这些关键词").font(.headline)
                let guesses = desk.follows + ["曼联","皇马","湖人","巴萨","马刺","申花","德转","转会","阿森纳","勇士"]
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))]) {
                    ForEach(Array(NSOrderedSet(array: guesses).array as? [String] ?? []).prefix(12), id: \.self) { tag in
                        Button(tag) { query = tag; focused = false }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 9))
                    }
                }
            }
            .padding(10)
        } else {
            HStack {
                Text("本机收录 · \(selection(reading).count) 条").font(.footnote).foregroundStyle(Pitch.muted)
                Spacer()
                if term.count <= 32 { TopicButton(name: term) }
            }
            .padding(.horizontal, 4)
        }
    }

    private var following: some View {
        ScrollView(.horizontal) {
            HStack {
                Button { showingSearch = true; focused = true } label: {
                    Label("添加关注", systemImage: "plus.circle").font(.subheadline.bold()).frame(minHeight: 44)
                }
                ForEach(desk.follows, id: \.self) { word in TopicButton(name: word) }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var empty: some View {
        let following = !showingSearch && choice == "关注"
        return ContentUnavailableView {
            Label(following ? "关注喜欢的球队和球员" : "没有找到报道", systemImage: following ? "sportscourt" : "newspaper")
        } description: {
            Text(following ? "搜索关键词后点加号。相关新闻会出现在这里。" :
                    showingSearch ? "可以换个名字，或关注这个词等下次更新。" : "下拉刷新，或稍后再来看看。")
        }
        .padding(.top, 55)
    }
}

private struct Waterfall: View {
    let items: [Story]
    let league: League?
    let now: Date

    private struct Tile: Identifiable {
        let item: Story
        let ratio: CGFloat
        var id: URL { item.id }
    }

    // Keep the two lazy columns balanced without waiting for network image dimensions.
    private var columns: [[Tile]] {
        var heights = [CGFloat.zero, CGFloat.zero]
        var result: [[Tile]] = [[], []]
        let ratios: [CGFloat] = [1.03, 1.42, 1.12, 1.35, 1.48, 1.04, 1.24, 1.08]
        for (index, item) in items.enumerated() {
            let side = heights[0] <= heights[1] ? 0 : 1
            let ratio = ratios[index % ratios.count]
            result[side].append(Tile(item: item, ratio: ratio))
            heights[side] += 180 / ratio + CGFloat(min(3, (item.title.count + 10) / 11) * 21 + 60)
        }
        return result
    }

    var body: some View {
        let groups = columns
        HStack(alignment: .top, spacing: 9) {
            ForEach(groups.indices, id: \.self) { index in
                LazyVStack(spacing: 10) {
                    ForEach(groups[index]) { tile in
                        StoryTile(item: tile.item, league: league, ratio: tile.ratio, now: now)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct StoryTile: View {
    @Environment(NewsDesk.self) private var desk
    let item: Story
    let league: League?
    let ratio: CGFloat
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { desk.open(item) } label: {
                VStack(alignment: .leading, spacing: 9) {
                    Cover(item: item, ratio: ratio)
                        .overlay(alignment: .bottomLeading) {
                            Text(league?.rawValue ?? item.leagues.first?.rawValue ?? item.byline)
                                .font(.caption2.bold())
                                .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 4)
                                .background(.black.opacity(0.67), in: RoundedRectangle(cornerRadius: 5))
                                .padding(8)
                        }
                    Text(desk.chinese[item.title] ?? item.title)
                        .font(.system(.subheadline, weight: .semibold))
                        .lineSpacing(3).lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(Pitch.ink)
                        .padding(.horizontal, 10)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("story.tile")
            HStack(spacing: 0) {
                Button { desk.open(item) } label: {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) {
                            Text(item.source == .market ? "德转" : "直播吧")
                            Text("·")
                            Text(item.date.ago(now))
                        }
                        Text(item.date.ago(now))
                    }
                    .font(.caption).foregroundStyle(Pitch.muted)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                SaveButton(item: item)
            }
            .padding(.leading, 10)
        }
        .background(Pitch.surface)
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .contextMenu {
            Button(desk.bookmarked(item) ? "取消收藏" : "收藏报道", systemImage: "bookmark") { desk.toggleBookmark(item) }
            ShareLink(item: item.url)
        }
    }
}

struct NewsList: View {
    @Environment(NewsDesk.self) private var desk
    let items: [Story]
    let now: Date
    var showClock = false
    var onOpen: ((Story) -> Void)?

    var body: some View {
        LazyVStack(spacing: 1) {
            ForEach(items) { item in
                HStack(spacing: 0) {
                    Button {
                        if let onOpen { onOpen(item) } else { desk.open(item) }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Cover(item: item, ratio: 1.1)
                                .frame(width: 94)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                            VStack(alignment: .leading, spacing: 9) {
                                Text(desk.chinese[item.title] ?? item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(4).lineSpacing(3).foregroundStyle(Pitch.ink)
                                if showClock {
                                    HStack(spacing: 6) {
                                        Text(item.date, format: .dateTime.month().day())
                                        Text(item.date.clock).bold().monospacedDigit()
                                    }
                                    .font(.caption).foregroundStyle(Pitch.green)
                                } else {
                                    Text("\(item.leagues.first?.rawValue ?? item.byline) · \(item.date.ago(now))")
                                        .font(.caption).foregroundStyle(Pitch.muted)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("story.list")
                    SaveButton(item: item)
                }
                .padding(.leading, 10).padding(.vertical, 13)
                .background(Pitch.surface)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
