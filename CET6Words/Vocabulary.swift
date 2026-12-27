import Foundation
import Combine

// MARK: - 单词数据模型
//
// 这是整个 App 的「领域模型」：只描述一个单词有哪些信息，
// 不关心它怎么显示（那是 SwiftUI 视图的事），也不关心它怎么存（那是 StudyProgress 的事）。
// 把模型、数据加载、学习状态分开，是 IOS 项目里最常见的分层思路。
struct VocabularyWord: Identifiable, Hashable {
    /// 唯一标识：直接用小写拼写，天然不会重复，也方便做字典的 key
    let id: String
    /// 国际音标。词库 cet6.json 中这一列目前为空，只有精选词带有音标
    let phonetic: String
    /// 词性，例如 n. / v. / adj.；词库里有 22 个词该字段为空
    let partOfSpeech: String
    /// 中文释义
    let meaning: String
    /// 六级风格例句（仅精选词收录，为原创例句，非历年真题原文）
    let example: String
    /// 例句中文翻译
    let translation: String
    /// 词根 / 构词提示
    let wordParts: String
    /// 联想记忆提示
    let mnemonic: String

    /// 让视图里写 word.title 比写 word.id 更自然；Identifiable 仍使用 id
    var title: String { id }

    /// 音标为空时，界面需要跳过分隔符，这里集中提供「可直接显示」的音标文本
    var displayPhonetic: String {
        phonetic.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 词性为空时返回空字符串，避免界面出现多余的圆点或空白
    var displayPartOfSpeech: String {
        partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 初始化时，如果词根 / 联想没有手工填写，就从内置笔记表里查找兜底内容
    init(
        id: String, phonetic: String, meaning: String, partOfSpeech: String = "",
        example: String = "", translation: String = "", wordParts: String = "", mnemonic: String = ""
    ) {
        self.id = id
        self.phonetic = phonetic
        self.partOfSpeech = partOfSpeech
        self.meaning = meaning
        self.example = example
        self.translation = translation
        let note = WordLearningNotes.entries[id.lowercased()]
        self.wordParts = wordParts.isEmpty ? (note?.parts ?? "暂无可靠词根拆分") : wordParts
        self.mnemonic = mnemonic.isEmpty ? (note?.mnemonic ?? "结合释义和语境反复回想；遇到同族词时一起记。") : mnemonic
    }
}

// MARK: - 精选词根 / 联想笔记
//
// private enum 表示只在本文件内可见。它是「静态字典」，
// 用空间换时间：查询一个词的构词提示是 O(1)，不需要每次遍历数组。
private enum WordLearningNotes {
    struct Note { let parts: String; let mnemonic: String }
    static let entries: [String: Note] = [
        "abstract": .init(parts: "ab-（离开）+ tract（拉、抽取）", mnemonic: "把具体细节抽走，剩下的就是抽象概念。"),
        "accumulate": .init(parts: "cumul（堆积）相关词族", mnemonic: "小步骤不断堆起来，就是积累。"),
        "acquire": .init(parts: "quir / quaer（寻求、获得）相关词族", mnemonic: "主动寻找，最后把知识获得到手。"),
        "advocate": .init(parts: "voc（声音、呼喊）相关词族", mnemonic: "为一个主张发声，就是提倡它。"),
        "alter": .init(parts: "alter（另一个）", mnemonic: "把原来的换成另一个版本，就是改变。"),
        "anticipate": .init(parts: "anti-（在前）构词提示", mnemonic: "先想到接下来会发生什么，就是预料。"),
        "apparent": .init(parts: "par / appear（出现）相关词族", mnemonic: "已经显现出来的东西，往往很明显。"),
        "attain": .init(parts: "tain（握住、达到）相关词族", mnemonic: "伸手够到目标，就是达到目标。"),
        "attribute": .init(parts: "tribut（给予、分配）相关词族", mnemonic: "把功劳分给一个原因，就是归因于它。"),
        "capacity": .init(parts: "cap（拿、容纳）相关词族", mnemonic: "容器能装多少，引申为容量或能力。"),
        "circumstance": .init(parts: "circum-（周围）+ stance（状态）", mnemonic: "环绕着人和事的状态，就是处境。"),
        "clarify": .init(parts: "clar（清楚）+ -ify（使）", mnemonic: "把事情说清楚，就是澄清。"),
        "coherent": .init(parts: "co-（共同）+ her（黏合）相关词族", mnemonic: "观点黏合在一起，表达才连贯。"),
        "constrain": .init(parts: "strain / strict（拉紧、约束）相关词族", mnemonic: "绳子拉紧后，活动范围就受到限制。"),
        "contribute": .init(parts: "tribut（给予）相关词族", mnemonic: "给共同目标添一份力，就是贡献。"),
        "demonstrate": .init(parts: "monstr（展示、指出）相关词族", mnemonic: "把证据摆出来，就是证明或演示。"),
        "distinguish": .init(parts: "mark（标记）相关词族提示", mnemonic: "给不同事物做不同标记，就能区分。"),
        "eliminate": .init(parts: "limin（门槛）相关词族", mnemonic: "把不需要的选项请出门，就是排除。"),
        "emerge": .init(parts: "merge（浸没）相关词族", mnemonic: "从水面下浮出来，就是出现。"),
        "establish": .init(parts: "stable（稳定）相关词族", mnemonic: "把东西稳稳立起来，就是建立。"),
        "evaluate": .init(parts: "value（价值）相关词族", mnemonic: "判断价值和效果，就是评估。"),
        "evident": .init(parts: "vid（看）相关词族", mnemonic: "能看得出来的事实，就是明显的。"),
        "facilitate": .init(parts: "facil（容易、方便）相关词族", mnemonic: "让事情变容易，就是促进、使便利。"),
        "inevitable": .init(parts: "in-（不）+ evit（避免）相关词族", mnemonic: "无法避开的事，就是不可避免的。"),
        "maintain": .init(parts: "tain（保持、握住）相关词族", mnemonic: "把现状稳稳握住，就是维持。"),
        "perceive": .init(parts: "ceive（接收）相关词族", mnemonic: "接收信息并理解，就是感知。"),
        "persist": .init(parts: "sist（站立）相关词族", mnemonic: "遇到困难仍站在那里，就是坚持。"),
        "potential": .init(parts: "potent（有力量的）相关词族", mnemonic: "还没发挥出来的力量，就是潜力。"),
        "priority": .init(parts: "prior（更早、在前）相关词族", mnemonic: "要先处理的事情，就是优先事项。"),
        "relevant": .init(parts: "lev（举起）相关词族", mnemonic: "能把讨论带回主题的信息，才是相关的。"),
        "significant": .init(parts: "sign（标记、信号）相关词族", mnemonic: "带有重要信号、值得注意的，就是显著的。"),
        "strategy": .init(parts: "strateg（统筹、带领）相关词族", mnemonic: "先想好怎么走，再行动，就是策略。"),
        "sufficient": .init(parts: "suffice（足够）相关词族", mnemonic: "足以完成目标的数量，就是足够的。"),
        "sustain": .init(parts: "tain（保持、支撑）相关词族", mnemonic: "从下面持续托住一件事，就是维持。"),
        "transform": .init(parts: "trans-（改变）+ form（形态）", mnemonic: "形态变成另一种样子，就是改变。"),
        "vary": .init(parts: "vari（不同、变化）相关词族", mnemonic: "不同版本轮流出现，就是变化、多样化。")
    ]
}

// MARK: - 词库加载
//
// 用 static let 做懒加载：第一次访问 WordCatalog.words 时才读取 cet6.json，
// 之后整个 App 生命周期内复用同一份数组，避免重复解析 326 KB 的 JSON。
enum WordCatalog {
    /// 47 个精编词：带音标、例句、翻译与构词笔记，加载时会优先覆盖词库里的同名条目
    static let featuredWords: [VocabularyWord] = [
        .init(id: "abandon", phonetic: "/əˈbændən/", meaning: "放弃；遗弃", example: "They abandoned the plan after careful discussion.", translation: "经过仔细讨论，他们放弃了这个计划。"),
        .init(id: "abstract", phonetic: "/ˈæbstrækt/", meaning: "抽象的；摘要", example: "The lecture introduced an abstract idea with a simple story.", translation: "讲座用一个简单的故事介绍了一个抽象概念。"),
        .init(id: "accommodate", phonetic: "/əˈkɑːmədeɪt/", meaning: "容纳；适应；提供便利", example: "The schedule can accommodate different study habits.", translation: "这份日程可以适应不同的学习习惯。"),
        .init(id: "accumulate", phonetic: "/əˈkjuːmjəleɪt/", meaning: "积累；逐渐增加", example: "Small steps accumulate into meaningful progress.", translation: "小小的进步积累起来，就会带来有意义的成长。"),
        .init(id: "acknowledge", phonetic: "/əkˈnɑːlɪdʒ/", meaning: "承认；感谢；确认收到", example: "She acknowledged that the task was challenging.", translation: "她承认这项任务很有挑战。"),
        .init(id: "acquire", phonetic: "/əˈkwaɪər/", meaning: "获得；习得", example: "Reading widely helps students acquire new vocabulary.", translation: "广泛阅读有助于学生习得新词汇。"),
        .init(id: "adequate", phonetic: "/ˈædɪkwət/", meaning: "足够的；合适的", example: "A short review is adequate for today.", translation: "今天做一次简短复习就足够了。"),
        .init(id: "advocate", phonetic: "/ˈædvəkeɪt/", meaning: "提倡；拥护；倡导者", example: "Many teachers advocate learning a little every day.", translation: "许多老师提倡每天学一点。"),
        .init(id: "alter", phonetic: "/ˈɔːltər/", meaning: "改变；修改", example: "You can alter your goal whenever your schedule changes.", translation: "日程变化时，你可以随时调整目标。"),
        .init(id: "anticipate", phonetic: "/ænˈtɪsɪpeɪt/", meaning: "预期；预料；期待", example: "We anticipate a steady improvement with regular practice.", translation: "我们期待规律练习能带来稳步提升。"),
        .init(id: "apparent", phonetic: "/əˈpærənt/", meaning: "明显的；表面上的", example: "The benefits of practice soon became apparent.", translation: "练习的好处很快就显现出来了。"),
        .init(id: "arbitrary", phonetic: "/ˈɑːrbɪtreri/", meaning: "任意的；武断的", example: "The groups were not chosen in an arbitrary way.", translation: "这些小组并不是随意分出来的。"),
        .init(id: "assess", phonetic: "/əˈses/", meaning: "评估；评价", example: "The quiz helps you assess what you remember.", translation: "小测验能帮你评估自己记住了多少。"),
        .init(id: "attain", phonetic: "/əˈteɪn/", meaning: "达到；获得", example: "With patience, learners can attain their goals.", translation: "只要有耐心，学习者就能实现目标。"),
        .init(id: "attribute", phonetic: "/əˈtrɪbjuːt/", meaning: "把……归因于；属性", example: "She attributes her progress to a consistent routine.", translation: "她把自己的进步归功于坚持规律学习。"),
        .init(id: "capacity", phonetic: "/kəˈpæsəti/", meaning: "能力；容量；职位", example: "Everyone has the capacity to learn new words.", translation: "每个人都有学习新单词的能力。"),
        .init(id: "circumstance", phonetic: "/ˈsɜːrkəmstæns/", meaning: "情况；环境；境遇", example: "Under these circumstances, a shorter session is fine.", translation: "在这种情况下，缩短学习时间也没关系。"),
        .init(id: "clarify", phonetic: "/ˈklærɪfaɪ/", meaning: "阐明；澄清", example: "The example helps clarify the meaning of the word.", translation: "这个例句有助于阐明单词的含义。"),
        .init(id: "coherent", phonetic: "/koʊˈhɪrənt/", meaning: "连贯的；有条理的", example: "Try to write a coherent paragraph using the new words.", translation: "试着用新单词写一段连贯的话。"),
        .init(id: "compensate", phonetic: "/ˈkɑːmpenseɪt/", meaning: "补偿；弥补", example: "Extra practice can compensate for a missed lesson.", translation: "额外练习可以弥补错过的一课。"),
        .init(id: "comprehensive", phonetic: "/ˌkɑːmprɪˈhensɪv/", meaning: "全面的；综合的", example: "The app offers a comprehensive review of each word.", translation: "这个应用会对每个单词进行全面复习。"),
        .init(id: "constrain", phonetic: "/kənˈstreɪn/", meaning: "限制；约束", example: "A busy week should not constrain your long-term goals.", translation: "忙碌的一周不该限制你的长期目标。"),
        .init(id: "contribute", phonetic: "/kənˈtrɪbjuːt/", meaning: "贡献；促成；投稿", example: "Daily reading contributes to a stronger vocabulary.", translation: "每日阅读有助于扩大词汇量。"),
        .init(id: "demonstrate", phonetic: "/ˈdemənstreɪt/", meaning: "证明；演示；说明", example: "The results demonstrate how useful a short review can be.", translation: "结果说明了简短复习也很有用。"),
        .init(id: "distinguish", phonetic: "/dɪˈstɪŋɡwɪʃ/", meaning: "区分；辨别", example: "Context helps us distinguish similar words.", translation: "上下文能帮助我们区分相似的单词。"),
        .init(id: "eliminate", phonetic: "/ɪˈlɪmɪneɪt/", meaning: "消除；排除", example: "A clear plan can eliminate some study stress.", translation: "清晰的计划能减少一些学习压力。"),
        .init(id: "emerge", phonetic: "/ɪˈmɜːrdʒ/", meaning: "出现；显露；脱颖而出", example: "A pattern began to emerge after several reviews.", translation: "经过几次复习，一个规律开始显现。"),
        .init(id: "emphasize", phonetic: "/ˈemfəsaɪz/", meaning: "强调；着重", example: "Good learning habits emphasize understanding over speed.", translation: "好的学习习惯更重视理解，而不是速度。"),
        .init(id: "encounter", phonetic: "/ɪnˈkaʊntər/", meaning: "遇到；遭遇", example: "You may encounter this word in academic articles.", translation: "你可能会在学术文章中遇到这个词。"),
        .init(id: "enhance", phonetic: "/ɪnˈhæns/", meaning: "提高；增强；改善", example: "Examples enhance your understanding of a new word.", translation: "例句能加深你对新单词的理解。"),
        .init(id: "establish", phonetic: "/ɪˈstæblɪʃ/", meaning: "建立；确立；证实", example: "It takes time to establish a comfortable study habit.", translation: "养成舒服的学习习惯需要时间。"),
        .init(id: "evaluate", phonetic: "/ɪˈvæljueɪt/", meaning: "评估；评价", example: "Take a moment to evaluate your progress each week.", translation: "每周花点时间评估一下自己的进步。"),
        .init(id: "evident", phonetic: "/ˈevɪdənt/", meaning: "明显的；明白的", example: "Her confidence became evident during the presentation.", translation: "她在展示时表现出的自信显而易见。"),
        .init(id: "facilitate", phonetic: "/fəˈsɪlɪteɪt/", meaning: "促进；使便利", example: "A calm interface can facilitate focused learning.", translation: "平静清晰的界面能让学习更专注。"),
        .init(id: "inevitable", phonetic: "/ɪnˈevɪtəbl/", meaning: "不可避免的；必然发生的", example: "Making a few mistakes is an inevitable part of learning.", translation: "犯几次错是学习中难免的一部分。"),
        .init(id: "maintain", phonetic: "/meɪnˈteɪn/", meaning: "维持；保养；坚持", example: "A realistic goal is easier to maintain over time.", translation: "现实一点的目标更容易长期坚持。"),
        .init(id: "perceive", phonetic: "/pərˈsiːv/", meaning: "感知；理解；认为", example: "People perceive progress differently.", translation: "每个人感受到进步的方式都不一样。"),
        .init(id: "persist", phonetic: "/pərˈsɪst/", meaning: "坚持；持续存在", example: "If you persist, difficult words will become familiar.", translation: "只要坚持，难词也会慢慢变熟悉。"),
        .init(id: "potential", phonetic: "/pəˈtenʃl/", meaning: "潜力；潜在的", example: "Every new word has the potential to unlock an idea.", translation: "每个新单词都可能为你打开一个新想法。"),
        .init(id: "priority", phonetic: "/praɪˈɔːrəti/", meaning: "优先事项；优先权", example: "Make rest a priority during a busy study week.", translation: "学习忙碌时，也要优先保证休息。"),
        .init(id: "relevant", phonetic: "/ˈreləvənt/", meaning: "相关的；切题的", example: "Choose examples that are relevant to your daily life.", translation: "选择与你日常生活相关的例句。"),
        .init(id: "significant", phonetic: "/sɪɡˈnɪfɪkənt/", meaning: "重要的；显著的", example: "Ten focused minutes can make a significant difference.", translation: "专注的十分钟就能带来明显的变化。"),
        .init(id: "strategy", phonetic: "/ˈstrætədʒi/", meaning: "策略；计划；行动方案", example: "Reviewing in context is a useful learning strategy.", translation: "结合语境复习是一种实用的学习策略。"),
        .init(id: "sufficient", phonetic: "/səˈfɪʃnt/", meaning: "足够的；充足的", example: "A few minutes are sufficient to review one card.", translation: "复习一张词卡只需要几分钟。"),
        .init(id: "sustain", phonetic: "/səˈsteɪn/", meaning: "维持；支撑；承受", example: "Small routines help sustain motivation.", translation: "小习惯有助于保持动力。"),
        .init(id: "transform", phonetic: "/trænsˈfɔːrm/", meaning: "改变；使转化", example: "Regular practice can transform the way you read.", translation: "规律练习能改变你的阅读方式。"),
        .init(id: "vary", phonetic: "/ˈveri/", meaning: "变化；使多样化", example: "Try to vary your review methods from time to time.", translation: "偶尔换换复习方式。")
    ]

    /// 完整词库（3991 词）。加载失败时降级为 47 个精选词，保证 App 仍可用。
    static let words: [VocabularyWord] = loadCompleteBank()

    /// 用 Decodable 解析 JSON：只需要 words 字段，meta 会被自动忽略
    private struct WordBank: Decodable {
        let words: [[String]]
    }

    private static func loadCompleteBank() -> [VocabularyWord] {
        // 先把精选词按 id 建成字典，后面遇到同名条目直接替换，拿到更丰富的信息
        let featuredByID = Dictionary(uniqueKeysWithValues: featuredWords.map { ($0.id, $0) })
        guard let url = Bundle.main.url(forResource: "cet6", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bank = try? JSONDecoder().decode(WordBank.self, from: data) else {
            return featuredWords
        }

        var loaded: [VocabularyWord] = []
        var seen = Set<String>()
        // 每行格式：[单词, 音标, 词性, 中文释义]；至少 4 列才算有效行
        for row in bank.words where row.count >= 4 {
            let id = row[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            if let detailed = featuredByID[id] {
                loaded.append(detailed)
            } else {
                loaded.append(VocabularyWord(id: id, phonetic: row[1], meaning: row[3], partOfSpeech: row[2]))
            }
        }
        // 精选词里若有词库未收录的，补在末尾
        for featured in featuredWords where seen.insert(featured.id).inserted {
            loaded.append(featured)
        }
        return loaded
    }

    /// 按单词拼写快速查找，供自测、复习等场景使用
    static func word(forID id: String) -> VocabularyWord? {
        words.first { $0.id == id.lowercased() }
    }
}

// MARK: - 间隔重复（艾宾浩斯遗忘曲线）数据结构
//
// 每个词单独记录复习阶段、下次复习日期、答错次数与收藏状态。
// Codable 让这个结构体可以直接被 JSONEncoder 存进 UserDefaults。
struct WordSchedule: Codable, Equatable {
    /// 当前熟练阶段：0 最生疏，数字越大间隔越长
    var stage: Int = 0
    /// 累计答对 / 记住次数
    var reviewCount: Int = 0
    /// 累计答错次数，大于 0 表示进过「生词本」
    var wrongCount: Int = 0
    /// 上次复习日期（yyyy-MM-dd）
    var lastReviewDay: String = ""
    /// 下次应复习日期（yyyy-MM-dd）；当天或更早即「到期」
    var nextReviewDay: String = ""
    /// 是否加入收藏
    var isFavorite: Bool = false

    /// 每次答对后，间隔按 1 → 2 → 4 → 7 → 15 → 30 天逐步拉长
    static let intervals = [1, 2, 4, 7, 15, 30]
}

// MARK: - 学习会话模式
//
// 用 enum 而不是一堆 Bool，能让「当前在学什么」永远只有一种确定状态。
enum StudyMode: String, CaseIterable, Identifiable {
    /// Identifiable 的 id：直接用 rawValue，便于 .sheet(item:) 绑定弹出
    var id: String { rawValue }
    case newWords = "新词"
    case review = "到期复习"
    case weakWords = "生词本"
    case favorites = "收藏"

    /// 每种模式的中文标题与说明，供界面直接取用
    var title: String {
        switch self {
        case .newWords: return "学习新词"
        case .review: return "今日复习"
        case .weakWords: return "生词巩固"
        case .favorites: return "收藏词卡"
        }
    }

    var subtitle: String {
        switch self {
        case .newWords: return "未掌握的词优先，答错的会稍后再次出现"
        case .review: return "按遗忘曲线安排，到期就该再见一面"
        case .weakWords: return "只练曾经答错的词，直到彻底记住"
        case .favorites: return "反复回看你标星的重点词"
        }
    }
}

// MARK: - 学习进度管理（ObservableObject）
//
// 这是全 App 唯一的「状态中枢」：所有视图通过 @ObservedObject / @StateObject 订阅它，
// 只要 @Published 属性变化，SwiftUI 就会自动刷新相关界面。
// 所有落盘数据都集中在 UserDefaults，离线可用，无需账号。
@MainActor
final class StudyProgress: ObservableObject {
    @Published private(set) var learnedIDs: Set<String>
    @Published private(set) var schedules: [String: WordSchedule]
    @Published private(set) var todayCount: Int
    @Published private(set) var streakDays: Int
    @Published private(set) var dailyHistory: [String: Int]
    @Published var dailyGoal: Int

    private let defaults: UserDefaults
    private var lastStudyDay: String

    private enum Key {
        static let learned = "cet6.learnedWords"
        static let todayCount = "cet6.todayCount"
        static let day = "cet6.lastStudyDay"
        static let streak = "cet6.streakDays"
        static let schedules = "cet6.schedules"
        static let history = "cet6.dailyHistory"
        static let goal = "cet6.dailyGoal"
    }

    /// 可选每日目标；首页进度环和「进步」页都读取它
    static let goalOptions = [5, 10, 12, 20, 30]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.learnedIDs = Set(defaults.stringArray(forKey: Key.learned) ?? [])
        self.lastStudyDay = defaults.string(forKey: Key.day) ?? ""
        let today = Self.dayKey(for: Date())
        self.todayCount = lastStudyDay == today ? defaults.integer(forKey: Key.todayCount) : 0
        // 兼容两种存储格式：JSON Data（新版本）与 plist 字典（旧版本）
        self.dailyHistory = (try? defaults.decode([String: Int].self, forKey: Key.history))
            ?? (defaults.dictionary(forKey: Key.history) as? [String: Int])
            ?? [:]
        self.schedules = (try? defaults.decode([String: WordSchedule].self, forKey: Key.schedules)) ?? [:]
        let savedGoal = defaults.integer(forKey: Key.goal)
        self.dailyGoal = Self.goalOptions.contains(savedGoal) ? savedGoal : 12

        // 修复旧逻辑的 bug：如果上次学习不是昨天或今天，连续天数应当归零，
        // 而不是一直显示过期数字直到下次记录才修正。
        let yesterday = Self.dayKey(for: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        if lastStudyDay == today || lastStudyDay == yesterday {
            self.streakDays = defaults.integer(forKey: Key.streak)
        } else {
            self.streakDays = 0
            defaults.set(0, forKey: Key.streak)
        }
    }

    /// 学习/测验作答后调用：更新掌握集合、间隔复习计划、今日计数与连续天数
    func record(_ word: VocabularyWord, remembered: Bool) {
        let today = Self.dayKey(for: Date())
        var schedule = schedules[word.id] ?? WordSchedule()

        if remembered {
            learnedIDs.insert(word.id)
            schedule.stage = min(schedule.stage + 1, WordSchedule.intervals.count - 1)
            schedule.reviewCount += 1
            let days = WordSchedule.intervals[schedule.stage]
            schedule.nextReviewDay = Self.dayKey(for: Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date())
        } else {
            // 答错：立刻回到第 0 阶段，今天需要再复习，并计入生词本
            learnedIDs.remove(word.id)
            schedule.stage = 0
            schedule.wrongCount += 1
            schedule.nextReviewDay = today
        }
        schedule.lastReviewDay = today
        schedules[word.id] = schedule

        // 跨天时重新计算连续天数：昨天学过则 +1，否则从 1 重新开始
        if lastStudyDay != today {
            let yesterday = Self.dayKey(for: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
            streakDays = lastStudyDay == yesterday ? max(streakDays, 1) + 1 : 1
            lastStudyDay = today
            todayCount = 0
        }
        todayCount += 1
        dailyHistory[today] = (dailyHistory[today] ?? 0) + 1

        // 一次性持久化所有状态；sorted() 让写盘结果稳定，便于 diff 与调试
        defaults.set(Array(learnedIDs).sorted(), forKey: Key.learned)
        defaults.set(todayCount, forKey: Key.todayCount)
        defaults.set(lastStudyDay, forKey: Key.day)
        defaults.set(streakDays, forKey: Key.streak)
        try? defaults.encode(dailyHistory, forKey: Key.history)
        try? defaults.encode(schedules, forKey: Key.schedules)
    }

    /// 标星 / 取消标星（收藏不影响掌握状态）
    func toggleFavorite(_ word: VocabularyWord) {
        var schedule = schedules[word.id] ?? WordSchedule()
        schedule.isFavorite.toggle()
        schedules[word.id] = schedule
        try? defaults.encode(schedules, forKey: Key.schedules)
    }

    /// 修改每日目标
    func setDailyGoal(_ goal: Int) {
        guard Self.goalOptions.contains(goal) else { return }
        dailyGoal = goal
        defaults.set(goal, forKey: Key.goal)
    }

    /// 读取某个词的复习计划（没有记录时返回默认值）
    func schedule(for word: VocabularyWord) -> WordSchedule {
        schedules[word.id] ?? WordSchedule()
    }

    // MARK: 计算属性：按不同背诵场景筛选词表

    /// 到期应复习的词（已到期且已掌握过的词，按复习日期升序）
    var dueReviewWords: [VocabularyWord] {
        let today = Self.dayKey(for: Date())
        return WordCatalog.words.filter { word in
            guard let schedule = schedules[word.id], learnedIDs.contains(word.id) else { return false }
            return !schedule.nextReviewDay.isEmpty && schedule.nextReviewDay <= today
        }
    }

    /// 生词本：答错过的词，按答错次数降序（错得越多越靠前）
    var weakWords: [VocabularyWord] {
        WordCatalog.words
            .filter { (schedules[$0.id]?.wrongCount ?? 0) > 0 }
            .sorted { (schedules[$0.id]?.wrongCount ?? 0) > (schedules[$1.id]?.wrongCount ?? 0) }
    }

    /// 收藏的词
    var favoriteWords: [VocabularyWord] {
        WordCatalog.words.filter { schedules[$0.id]?.isFavorite == true }
    }

    /// 首个未掌握的词；全部掌握时返回 nil，供首页做「全部掌握」提示
    var nextUnlearnedWord: VocabularyWord? {
        WordCatalog.words.first { !learnedIDs.contains($0.id) }
    }

    /// 构造指定模式的学习队列；newWords 会把 4 个到期复习词穿插在新词前面
    func queue(for mode: StudyMode) -> [VocabularyWord] {
        switch mode {
        case .newWords:
            let fresh = WordCatalog.words.filter { !learnedIDs.contains($0.id) }.prefix(12)
            let due = Array(dueReviewWords.prefix(4))
            return Array((due + fresh).prefix(16))
        case .review:
            return Array(dueReviewWords.prefix(20))
        case .weakWords:
            return Array(weakWords.prefix(20))
        case .favorites:
            return Array(favoriteWords.prefix(20))
        }
    }

    /// 最近 7 天的学习数量（从 6 天前到今天），用于「进步」页的打卡条
    var recentSevenDays: [(dayKey: String, label: String, count: Int)] {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        formatter.locale = Locale(identifier: "zh_CN")
        return (0..<7).reversed().map { offset in
            let date = calendar.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            let key = Self.dayKey(for: date)
            return (key, formatter.string(from: date), dailyHistory[key] ?? 0)
        }
    }

    /// 统一日期格式。固定用 en_US_POSIX + 公历，避免系统语言/历法不同导致 key 不一致
    private static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

// MARK: - UserDefaults 编解码小工具
//
// 系统只直接提供 stringArray / integer 等基础类型，
// 这里用泛型封装 JSONEncoder / JSONDecoder，方便存储 Codable 字典。
private extension UserDefaults {
    func encode<T: Encodable>(_ value: T, forKey key: String) throws {
        let data = try JSONEncoder().encode(value)
        set(data, forKey: key)
    }

    func decode<T: Decodable>(_ type: T.Type, forKey key: String) throws -> T? {
        guard let data = data(forKey: key) else { return nil }
        return try JSONDecoder().decode(type, from: data)
    }
}
