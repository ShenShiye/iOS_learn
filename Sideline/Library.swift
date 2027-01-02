import SwiftUI

struct Library: View {
    @Environment(NewsDesk.self) private var desk
    @State private var choice = "收藏"
    @State private var showingSettings = false
    @State private var confirming = false
    @State private var input = ""

    var body: some View {
        let saved = choice == "收藏"
        let items = desk.tickets.visible(saved ? desk.saved : desk.history)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Text("我的").font(.title.bold()).foregroundStyle(Pitch.ink)
                    Spacer()
                    if choice == "足迹", !items.isEmpty {
                        ToolButton(symbol: "trash", name: "清空足迹") { confirming = true }
                    }
                    ToolButton(symbol: "gearshape", name: "来源与刷新设置") { showingSettings = true }
                }
                .padding(.top, 5).padding(.leading, 17).padding(.trailing, 5)
                Strip(labels: ["收藏","关注","足迹"], choice: $choice)
            }
            .background(Pitch.surface)
            ScrollView {
                if choice != "关注" && !desk.tickets.active.isEmpty {
                    TicketShelf(games: desk.tickets.active, compact: true).padding(.horizontal, 10).padding(.top, 10)
                }
                if choice == "关注" {
                    topics
                } else if items.isEmpty {
                    ContentUnavailableView(saved ? "还没有收藏" : "还没有阅读记录",
                                           systemImage: saved ? "bookmark" : "clock",
                                           description: Text(saved ? "点新闻右下角的书签，留着以后看。" : "读过的最近 100 条报道会留在这里。"))
                        .padding(.top, 65)
                } else {
                    TimelineView(.everyMinute) { time in NewsList(items: items, now: time.date) }
                        .frame(maxWidth: 720).padding(10)
                }
            }
            .id(choice)
        }
        .background(Pitch.paper.ignoresSafeArea())
        .sheet(isPresented: $showingSettings) { SourceSheet() }
        .confirmationDialog("清空本机阅读足迹？", isPresented: $confirming) {
            Button("清空足迹", role: .destructive) { desk.clearHistory() }
        }
    }

    private var word: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var topics: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                TextField("球队、球员或关键词", text: $input)
                    .autocorrectionDisabled()
                    .onSubmit { add() }
                Button("添加") { add() }.disabled(word.isEmpty || word.count > 32 || desk.follows(word))
            }
            .padding(16).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
            if word.count > 32 { Text("关注词最多 32 个字").font(.footnote) }
            if desk.follows(word) { Text("已关注这个词").font(.footnote) }
            Text("在「看台 → 关注」查看匹配的报道。点击已关注的话题可以取消关注。")
                .font(.footnote).foregroundStyle(Pitch.muted).lineSpacing(3)
            if !desk.follows.isEmpty {
                Text("我的关注").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], alignment: .leading) {
                    ForEach(desk.follows, id: \.self) { tag in TopicButton(name: tag) }
                }
            }
            Text("全部频道").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 94))], alignment: .leading) {
                ForEach(League.channels) { league in TopicButton(name: league.rawValue) }
            }
            .padding(9).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
        }
        .foregroundStyle(Pitch.ink)
        .frame(maxWidth: 640).padding(16)
    }

    private func add() {
        guard !word.isEmpty, word.count <= 32, !desk.follows(word) else { return }
        desk.toggle(word)
        input = ""
    }
}

struct SourceSheet: View {
    @Environment(NewsDesk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @AppStorage("interval") private var interval = 60

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("前台检查间隔", selection: $interval) {
                        Text("仅打开和手动刷新").tag(0)
                        Text("1 分钟").tag(60)
                        Text("3 分钟").tag(180)
                        Text("5 分钟").tag(300)
                    }
                } footer: {
                    Text("打开 App 时检查更新。直播吧约每 3 分钟发布一批，德转订阅每 5 分钟检查一次。可随时下拉刷新，实际到达时间取决于来源。")
                }
                Section("上次成功同步") {
                    ForEach(FeedSource.allCases, id: \.self) { source in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(source == .market ? "德国转会市场" : "直播吧 · \(source.rawValue)").font(.headline)
                            if let date = desk.sync(source) {
                                Text(date, format: .dateTime.month().day().hour().minute().second())
                                    .font(.footnote).foregroundStyle(Pitch.muted)
                            } else { Text("尚未同步").font(.footnote) }
                            if desk.failures.contains(source) {
                                Text("暂时无法连接，保留已有报道").font(.footnote).foregroundStyle(Pitch.orange)
                            }
                        }
                    }
                    Button(desk.busy ? "正在更新…" : "立即刷新全部来源") {
                        Task { await desk.refresh(force: true) }
                    }.disabled(desk.busy)
                }
                Section {
                    Text("德转频道来自 Transfermarkt 英文订阅。简体中文由 iPhone 翻译，首次使用可能需要下载语言包。所有报道的时间均为原始发布时间，按本地时区显示。")
                    Text("收藏、关注词和阅读足迹仅保存在本机。新闻、图片及赛程归原发布方所有。")
                }.font(.footnote).foregroundStyle(Pitch.muted)
            }
            .navigationTitle("来源与刷新")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
