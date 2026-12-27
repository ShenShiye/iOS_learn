import SwiftUI

// MARK: - 全局配色
//
// 把颜色集中在一个 enum 里，视图里只写 StudyPalette.violet，
// 以后想换主题只需改这一处，这就是「单一数据源」的好处。
enum StudyPalette {
    static let canvas = Color(red: 0.965, green: 0.960, blue: 0.945)
    static let ink = Color(red: 0.105, green: 0.145, blue: 0.255)
    static let muted = Color(red: 0.405, green: 0.440, blue: 0.525)
    static let violet = Color(red: 0.345, green: 0.300, blue: 0.860)
    static let lilac = Color(red: 0.860, green: 0.835, blue: 0.985)
    static let mint = Color(red: 0.830, green: 0.925, blue: 0.875)
    static let apricot = Color(red: 1.000, green: 0.765, blue: 0.560)
    static let card = Color.white
}

// MARK: - 应用根视图
//
// @StateObject 表示「由本视图创建并持有」一个 ObservableObject；
// 子视图用 @ObservedObject 接收同一个实例，从而共享学习进度。
// 四个 Tab 各自包一层 NavigationStack，拥有独立的导航栈。
struct ContentView: View {
    @StateObject private var progress = StudyProgress()

    var body: some View {
        TabView {
            HomeView(progress: progress)
                .tabItem { Label("学习", systemImage: "sparkles") }
            WordLibraryView(progress: progress)
                .tabItem { Label("词库", systemImage: "books.vertical") }
            QuizView(progress: progress)
                .tabItem { Label("自测", systemImage: "checkmark.circle.badge.questionmark") }
            ProgressDashboard(progress: progress)
                .tabItem { Label("进步", systemImage: "chart.bar.xaxis") }
        }
        .tint(StudyPalette.violet)
        // 这套配色以浅色为基准，显式固定浅色外观，避免深色模式下文字对比度失衡
        .preferredColorScheme(.light)
    }
}

// MARK: - 首页
private struct HomeView: View {
    @ObservedObject var progress: StudyProgress
    /// 控制学习页以哪种模式弹出；nil 表示不显示
    @State private var studyMode: StudyMode?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    brandHeader

                    VStack(alignment: .leading, spacing: 8) {
                        Text("给今天一点\n小小的进步。")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .tracking(-0.8)
                            .lineSpacing(1)
                            .foregroundStyle(StudyPalette.ink)
                        Text("每天几分钟，让六级词汇慢慢变熟悉。")
                            .font(.subheadline)
                            .foregroundStyle(StudyPalette.muted)
                    }
                    .padding(.top, 2)

                    dailyCard

                    // 复习与生词本快捷入口：把「间隔复习」放到首页最显眼的位置
                    HStack(spacing: 12) {
                        quickEntry(
                            title: "今日复习",
                            count: progress.dueReviewWords.count,
                            symbol: "clock.badge.checkmark.fill",
                            tint: Color(red: 0.20, green: 0.56, blue: 0.48)
                        ) { studyMode = .review }
                        quickEntry(
                            title: "生词巩固",
                            count: progress.weakWords.count,
                            symbol: "bookmark.square.fill",
                            tint: Color(red: 0.86, green: 0.44, blue: 0.30)
                        ) { studyMode = .weakWords }
                    }

                    wordOfDayCard

                    HStack(spacing: 12) {
                        SmallMetricCard(
                            label: "已掌握",
                            value: "\(progress.learnedIDs.count)",
                            detail: "个单词",
                            symbol: "checkmark.seal.fill",
                            tint: StudyPalette.violet
                        )
                        SmallMetricCard(
                            label: "连续学习",
                            value: "\(progress.streakDays)",
                            detail: "天",
                            symbol: "flame.fill",
                            tint: Color(red: 0.94, green: 0.48, blue: 0.30)
                        )
                    }

                    Text("慢慢来，也是在向前。")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(StudyPalette.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                        .padding(.bottom, 10)
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
            }
            .background(StudyPalette.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            // 用可选 enum 绑定 sheet：设置 studyMode 时自动弹出对应模式的学习会话
            .sheet(item: $studyMode) { mode in
                StudySessionView(progress: progress, mode: mode)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var brandHeader: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [StudyPalette.violet, Color(red: 0.46, green: 0.60, blue: 0.94)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 46, height: 46)
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("词屿")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(StudyPalette.ink)
                Text("CET-6 · DAILY WORDS")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.05)
                    .foregroundStyle(StudyPalette.muted)
            }
            Spacer()
            Image(systemName: "sun.max.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color(red: 0.91, green: 0.56, blue: 0.25))
                .frame(width: 42, height: 42)
                .background(.white.opacity(0.76), in: Circle())
                .accessibilityLabel("轻松学习")
        }
    }

    /// 今日目标卡片：进度环 + 开始学习按钮 + 到期复习提示
    private var dailyCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) {
                    Label("今日小目标", systemImage: "sun.horizon.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.82))
                    Text("学会 \(progress.dailyGoal) 个词")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text("按自己的节奏来就好")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer(minLength: 8)
                ProgressRing(progress: min(Double(progress.todayCount) / Double(progress.dailyGoal), 1))
                    .frame(width: 66, height: 66)
                    .overlay {
                        VStack(spacing: 0) {
                            Text("\(min(progress.todayCount, progress.dailyGoal))")
                                .font(.headline.weight(.bold))
                            Text("/ \(progress.dailyGoal)")
                                .font(.system(size: 9, weight: .semibold))
                                .opacity(0.72)
                        }
                        .foregroundStyle(.white)
                    }
            }

            Button {
                studyMode = .newWords
            } label: {
                HStack(spacing: 10) {
                    Text(progress.todayCount == 0 ? "开始今天的学习" : "继续学习")
                    Image(systemName: "arrow.right")
                        .font(.footnote.weight(.bold))
                    Spacer()
                    if !progress.dueReviewWords.isEmpty {
                        Text("另有 \(progress.dueReviewWords.count) 词待复习")
                            .font(.caption.weight(.medium))
                            .opacity(0.8)
                    } else {
                        Text("约 5 分钟")
                            .font(.caption.weight(.medium))
                            .opacity(0.75)
                    }
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(StudyPalette.ink)
                .padding(.horizontal, 17)
                .frame(height: 50)
                .background(.white, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [StudyPalette.violet, Color(red: 0.37, green: 0.47, blue: 0.88)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay(alignment: .topTrailing) {
            // 装饰圆：仅视觉用途，不拦截点击
            Circle()
                .fill(.white.opacity(0.07))
                .frame(width: 128, height: 128)
                .offset(x: 32, y: -49)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .allowsHitTesting(false)
        }
        .shadow(color: StudyPalette.violet.opacity(0.18), radius: 22, x: 0, y: 12)
    }

    /// 快捷入口卡片（复习 / 生词本）
    private func quickEntry(title: String, count: Int, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(tint)
                    Spacer()
                    Text("\(count) 词")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(count > 0 ? tint : StudyPalette.muted)
                }
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(StudyPalette.ink)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(StudyPalette.ink.opacity(0.045), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    /// 今日推荐词：优先展示下一个未掌握词；全部掌握时给出鼓励文案
    private var wordOfDayCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("TODAY’S WORD")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.35)
                    .foregroundStyle(StudyPalette.muted)
                Spacer()
                Image(systemName: "sparkle")
                    .foregroundStyle(StudyPalette.violet)
            }
            if let nextWord = progress.nextUnlearnedWord {
                HStack(alignment: .center, spacing: 14) {
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .fill(StudyPalette.mint)
                        .frame(width: 58, height: 58)
                        .overlay {
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 23, weight: .medium))
                                .foregroundStyle(Color(red: 0.23, green: 0.49, blue: 0.36))
                        }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(nextWord.title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(StudyPalette.ink)
                        // 音标为空时不再显示多余的「 · 」，直接显示词性或释义
                        HStack(spacing: 6) {
                            if !nextWord.displayPhonetic.isEmpty {
                                Text(nextWord.displayPhonetic)
                                    .font(.caption)
                                    .foregroundStyle(StudyPalette.muted)
                            }
                            if !nextWord.displayPartOfSpeech.isEmpty {
                                Text(nextWord.displayPartOfSpeech)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(StudyPalette.violet)
                            }
                            Text(nextWord.meaning)
                                .font(.caption)
                                .foregroundStyle(StudyPalette.muted)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    // 修复：只有主动点击才朗读，不再每次切回首页就自动发声
                    Button {
                        WordSpeaker.shared.speak(nextWord.title)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(StudyPalette.violet)
                            .frame(width: 40, height: 40)
                            .background(StudyPalette.lilac.opacity(0.62), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("播放 \(nextWord.title) 的英语发音")
                }
                Text(nextWord.example.isEmpty ? "每天遇见一点，慢慢就熟了。" : nextWord.example)
                    .font(.subheadline)
                    .foregroundStyle(StudyPalette.ink.opacity(0.86))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("词库里的词都掌握啦，去「自测」或「到期复习」巩固一下吧。")
                    .font(.subheadline)
                    .foregroundStyle(StudyPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(19)
        .background(.white, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .stroke(StudyPalette.ink.opacity(0.045), lineWidth: 1)
        }
        .shadow(color: StudyPalette.ink.opacity(0.045), radius: 16, x: 0, y: 8)
    }
}

// MARK: - 进度环
private struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.20), lineWidth: 6)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: progress)
        }
    }
}

// MARK: - 小数据卡片
private struct SmallMetricCard: View {
    let label: String
    let value: String
    let detail: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                Spacer()
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(StudyPalette.muted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(StudyPalette.ink)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(StudyPalette.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - 词库筛选
private enum LibraryFilter: String, CaseIterable {
    case all = "全部"
    case learning = "待学习"
    case learned = "已掌握"
    case weak = "生词本"
    case favorites = "收藏"
}

// MARK: - 词库列表
private struct WordLibraryView: View {
    @ObservedObject var progress: StudyProgress
    @State private var searchText = ""
    @State private var filter: LibraryFilter = .all
    @State private var selectedWord: VocabularyWord?

    /// 计算属性：搜索与筛选每次组合生成，LazyVStack 只会创建可见行，3991 词也不卡
    private var filteredWords: [VocabularyWord] {
        WordCatalog.words.filter { word in
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = query.isEmpty
                || word.id.localizedCaseInsensitiveContains(query)
                || word.meaning.localizedCaseInsensitiveContains(query)
                || word.example.localizedCaseInsensitiveContains(query)
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .learning: matchesFilter = !progress.learnedIDs.contains(word.id)
            case .learned: matchesFilter = progress.learnedIDs.contains(word.id)
            case .weak: matchesFilter = progress.schedule(for: word).wrongCount > 0
            case .favorites: matchesFilter = progress.schedule(for: word).isFavorite
            }
            return matchesSearch && matchesFilter
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 15) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(StudyPalette.muted)
                        TextField("搜单词、中文释义或例句", text: $searchText)
                            .font(.subheadline)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 15)
                    .frame(height: 49)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    // 筛选胶囊横向可滚动，小屏也不会挤成两行
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(LibraryFilter.allCases, id: \.self) { item in
                                Button {
                                    filter = item
                                } label: {
                                    Text(item.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(filter == item ? .white : StudyPalette.muted)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .background(filter == item ? StudyPalette.violet : .white, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    HStack {
                        Text("\(filteredWords.count) 词")
                            .font(.caption)
                            .foregroundStyle(StudyPalette.muted)
                        Spacer()
                    }

                    LazyVStack(spacing: 10) {
                        ForEach(filteredWords) { word in
                            Button {
                                selectedWord = word
                            } label: {
                                WordRow(word: word, progress: progress)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .background(StudyPalette.canvas.ignoresSafeArea())
            .navigationTitle("六级词库")
            .navigationBarTitleDisplayMode(.large)
            .sheet(item: $selectedWord) { word in
                WordDetailSheet(word: word, progress: progress)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }
}

// MARK: - 词库行
private struct WordRow: View {
    let word: VocabularyWord
    @ObservedObject var progress: StudyProgress

    var body: some View {
        let schedule = progress.schedule(for: word)
        let isLearned = progress.learnedIDs.contains(word.id)
        return HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isLearned ? StudyPalette.mint : StudyPalette.lilac)
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemName: isLearned ? "checkmark" : "character.book.closed.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(isLearned ? Color(red: 0.22, green: 0.47, blue: 0.34) : StudyPalette.violet)
                }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(word.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(StudyPalette.ink)
                    if !word.displayPhonetic.isEmpty {
                        Text(word.displayPhonetic)
                            .font(.caption2)
                            .foregroundStyle(StudyPalette.muted)
                            .lineLimit(1)
                    }
                    if schedule.wrongCount > 0 {
                        Text("错 \(schedule.wrongCount)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(red: 0.85, green: 0.34, blue: 0.32))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color(red: 0.99, green: 0.86, blue: 0.85), in: Capsule())
                    }
                }
                Text(word.meaning)
                    .font(.caption)
                    .foregroundStyle(StudyPalette.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if schedule.isFavorite {
                Image(systemName: "star.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(red: 0.95, green: 0.68, blue: 0.20))
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(StudyPalette.muted.opacity(0.65))
        }
        .padding(12)
        .background(.white, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
    }
}

// MARK: - 单词详情弹层
private struct WordDetailSheet: View {
    let word: VocabularyWord
    @ObservedObject var progress: StudyProgress
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let schedule = progress.schedule(for: word)
        let isLearned = progress.learnedIDs.contains(word.id)
        // 用 ScrollView 包裹长内容，修复小屏或 .medium 弹层下信息被截断的问题
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text("词卡")
                            .font(.caption.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(StudyPalette.muted)
                        Spacer()
                        Button("完成") { dismiss() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(StudyPalette.violet)
                    }
                    Text(word.title)
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle(StudyPalette.ink)
                    HStack(spacing: 10) {
                        if !word.displayPhonetic.isEmpty {
                            Text(word.displayPhonetic)
                                .font(.subheadline)
                                .foregroundStyle(StudyPalette.muted)
                        } else if !word.displayPartOfSpeech.isEmpty {
                            Text(word.displayPartOfSpeech.uppercased())
                                .font(.caption2.weight(.bold))
                                .tracking(0.7)
                                .foregroundStyle(StudyPalette.violet)
                        }
                        Button {
                            WordSpeaker.shared.speak(word.title)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(StudyPalette.violet)
                                .frame(width: 36, height: 36)
                                .background(StudyPalette.lilac.opacity(0.62), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("播放 \(word.title) 的英语发音")
                        Spacer()
                        Button {
                            progress.toggleFavorite(word)
                        } label: {
                            Label(schedule.isFavorite ? "已收藏" : "收藏", systemImage: schedule.isFavorite ? "star.fill" : "star")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(schedule.isFavorite ? Color(red: 0.95, green: 0.68, blue: 0.20) : StudyPalette.muted)
                        }
                        .buttonStyle(.plain)
                    }
                    if !word.displayPartOfSpeech.isEmpty {
                        Text(word.displayPartOfSpeech.uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.7)
                            .foregroundStyle(StudyPalette.violet)
                    }
                    Text(word.meaning)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(StudyPalette.ink)
                    VStack(alignment: .leading, spacing: 7) {
                        Label("构词提示", systemImage: "puzzlepiece.extension")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(StudyPalette.violet)
                        Text(word.wordParts)
                            .font(.caption)
                            .foregroundStyle(StudyPalette.ink)
                        Label("联想记忆", systemImage: "lightbulb.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(StudyPalette.violet)
                            .padding(.top, 3)
                        Text(word.mnemonic)
                            .font(.caption)
                            .foregroundStyle(StudyPalette.ink)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text(word.example.isEmpty ? "例句暂未收录" : "六级风格例句 · 原创")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(StudyPalette.violet)
                        Text(word.example.isEmpty ? "这条词目前还没有例句；可先结合释义和发音记忆。" : word.example)
                            .font(.subheadline)
                            .foregroundStyle(StudyPalette.ink)
                        if !word.translation.isEmpty {
                            Text(word.translation)
                                .font(.caption)
                                .foregroundStyle(StudyPalette.muted)
                        }
                    }
                    // 复习状态摘要：让学习者看懂间隔重复是怎么安排的
                    VStack(alignment: .leading, spacing: 6) {
                        Text("复习档案")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(StudyPalette.violet)
                        Text("记住 \(schedule.reviewCount) 次 · 答错 \(schedule.wrongCount) 次 · 熟练阶段 \(schedule.stage + 1)/6")
                            .font(.caption)
                            .foregroundStyle(StudyPalette.ink)
                        if !schedule.nextReviewDay.isEmpty {
                            Text("下次复习：\(schedule.nextReviewDay)")
                                .font(.caption)
                                .foregroundStyle(StudyPalette.muted)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(StudyPalette.canvas, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            // 底部操作固定在弹层底部，不随内容滚动
            Button {
                progress.record(word, remembered: !isLearned)
                dismiss()
            } label: {
                Label(isLearned ? "标记为待学习" : "标记为已掌握", systemImage: isLearned ? "arrow.clockwise" : "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(isLearned ? StudyPalette.muted : StudyPalette.violet, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .background(StudyPalette.canvas)
        }
        .background(StudyPalette.canvas.ignoresSafeArea())
        .onAppear { WordSpeaker.shared.speak(word.title) }
    }
}

// MARK: - 进步页
private struct ProgressDashboard: View {
    @ObservedObject var progress: StudyProgress

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        LargeProgressMetric(
                            title: "今日学习",
                            value: "\(progress.todayCount)",
                            subtitle: "个词卡",
                            symbol: "sparkles",
                            color: StudyPalette.violet
                        )
                        LargeProgressMetric(
                            title: "连续学习",
                            value: "\(progress.streakDays)",
                            subtitle: "天",
                            symbol: "flame.fill",
                            color: Color(red: 0.92, green: 0.46, blue: 0.28)
                        )
                    }

                    VStack(alignment: .leading, spacing: 15) {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("离今天的目标")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(StudyPalette.ink)
                                Text("完成目标后，今天就很棒啦。")
                                    .font(.caption)
                                    .foregroundStyle(StudyPalette.muted)
                            }
                            Spacer()
                            Text("\(min(progress.todayCount, progress.dailyGoal))/\(progress.dailyGoal)")
                                .font(.headline.weight(.bold).monospacedDigit())
                                .foregroundStyle(StudyPalette.violet)
                        }
                        GeometryReader { geometry in
                            let ratio = min(Double(progress.todayCount) / Double(progress.dailyGoal), 1)
                            ZStack(alignment: .leading) {
                                Capsule().fill(StudyPalette.lilac.opacity(0.8))
                                // 修复：0 进度时不画最小宽度，避免出现「假进度条」
                                if ratio > 0 {
                                    Capsule()
                                        .fill(LinearGradient(colors: [StudyPalette.violet, Color(red: 0.55, green: 0.70, blue: 0.96)], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: max(11, geometry.size.width * ratio))
                                }
                            }
                        }
                        .frame(height: 11)
                    }
                    .padding(19)
                    .background(.white, in: RoundedRectangle(cornerRadius: 23, style: .continuous))

                    // 近 7 天打卡条：把 dailyHistory 变成直观的柱状图
                    VStack(alignment: .leading, spacing: 14) {
                        Text("最近 7 天")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(StudyPalette.ink)
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(progress.recentSevenDays, id: \.dayKey) { day in
                                VStack(spacing: 6) {
                                    let maxCount = max(progress.recentSevenDays.map(\.count).max() ?? 1, progress.dailyGoal)
                                    let height = day.count == 0 ? 6 : max(10, 64 * CGFloat(day.count) / CGFloat(maxCount))
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(day.count > 0 ? StudyPalette.violet : StudyPalette.lilac)
                                        .frame(width: 26, height: height)
                                    Text(day.label)
                                        .font(.system(size: 10))
                                        .foregroundStyle(StudyPalette.muted)
                                    Text("\(day.count)")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(day.count > 0 ? StudyPalette.ink : StudyPalette.muted.opacity(0.6))
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.top, 4)
                    }
                    .padding(19)
                    .background(.white, in: RoundedRectangle(cornerRadius: 23, style: .continuous))

                    // 每日目标设置
                    VStack(alignment: .leading, spacing: 12) {
                        Text("每日目标")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(StudyPalette.ink)
                        Text("目标只是提醒，不是负担；随时按状态调整。")
                            .font(.caption)
                            .foregroundStyle(StudyPalette.muted)
                        HStack(spacing: 8) {
                            ForEach(StudyProgress.goalOptions, id: \.self) { goal in
                                Button {
                                    progress.setDailyGoal(goal)
                                } label: {
                                    Text("\(goal) 词")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(progress.dailyGoal == goal ? .white : StudyPalette.muted)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(progress.dailyGoal == goal ? StudyPalette.violet : StudyPalette.canvas, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(19)
                    .background(.white, in: RoundedRectangle(cornerRadius: 23, style: .continuous))

                    VStack(alignment: .leading, spacing: 13) {
                        Text("你的积累")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(StudyPalette.ink)
                        HStack(spacing: 13) {
                            Image(systemName: "books.vertical.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(StudyPalette.violet)
                                .frame(width: 42, height: 42)
                                .background(StudyPalette.lilac, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("已掌握 \(progress.learnedIDs.count) / \(WordCatalog.words.count) 个")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(StudyPalette.ink)
                                Text("生词本 \(progress.weakWords.count) 个 · 收藏 \(progress.favoriteWords.count) 个 · 今日待复习 \(progress.dueReviewWords.count) 个")
                                    .font(.caption)
                                    .foregroundStyle(StudyPalette.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background(StudyPalette.canvas, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    }
                    .padding(19)
                    .background(.white, in: RoundedRectangle(cornerRadius: 23, style: .continuous))

                    Text("进度保存在这台设备上，离线也能学习。")
                        .font(.caption)
                        .foregroundStyle(StudyPalette.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 5)
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .background(StudyPalette.canvas.ignoresSafeArea())
            .navigationTitle("我的进步")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

// MARK: - 大号进度指标卡
private struct LargeProgressMetric: View {
    let title: String
    let value: String
    let subtitle: String
    let symbol: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(StudyPalette.muted)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(value)
                        .font(.system(size: 27, weight: .bold, design: .rounded))
                        .foregroundStyle(StudyPalette.ink)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(StudyPalette.muted)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }
}

#Preview {
    ContentView()
}
