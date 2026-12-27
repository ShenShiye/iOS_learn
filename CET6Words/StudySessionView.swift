import SwiftUI

// MARK: - 词卡学习会话
//
// 相比第一版「按下标循环整个词库」的做法，这里改成「队列驱动」：
//   1. 开局按模式生成一组待学词（新词优先 + 到期复习插入）
//   2. 答错时把该词重新插回队列第 3 张的位置，实现「稍后再考一次」
//   3. 队列清空后显示本组小结，而不是无限循环
// 这种写法更容易理解，也能真正落实「再复习」的语义。
struct StudySessionView: View {
    @ObservedObject var progress: StudyProgress
    let mode: StudyMode
    @Environment(\.dismiss) private var dismiss

    /// 当前会话的待学队列；removeFirst / insert 都会驱动界面刷新
    @State private var queue: [VocabularyWord] = []
    /// 是否已翻开答案（先回想、再核对，比直接看释义记得牢）
    @State private var isRevealed = false
    /// 反向卡片模式：只看中文释义，回想英文拼写
    @State private var reverseMode = false
    /// 本组已作答 / 答对数量，用于结束小结
    @State private var answered = 0
    @State private var correct = 0

    private var currentWord: VocabularyWord? { queue.first }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let word = currentWord {
                    progressHeader
                    cardView(for: word)
                    actionButtons(for: word)
                    Text("先自己想一想，再翻开核对，记忆会更牢。")
                        .font(.caption2)
                        .foregroundStyle(StudyPalette.muted)
                        .padding(.bottom, 6)
                } else {
                    // 队列为空：显示本组学习小结
                    summaryView
                }
            }
            .padding(.horizontal, 22)
            .background(StudyPalette.canvas.ignoresSafeArea())
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("结束") { dismiss() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(StudyPalette.muted)
                }
            }
            // .task 在视图首次出现时执行一次，适合做一次性的队列初始化
            .task { startSession() }
            // 只在「当前单词变化」时朗读一次，避免 .onAppear 与 onChange 重复触发
            .onChange(of: currentWord?.id) { _, newID in
                isRevealed = false
                if let newID, let word = WordCatalog.word(forID: newID) {
                    WordSpeaker.shared.speak(word.title)
                }
            }
        }
    }

    // MARK: 顶部进度条
    private var progressHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(mode.subtitle)
                    .font(.caption)
                    .foregroundStyle(StudyPalette.muted)
                    .lineLimit(1)
                Spacer()
                Text("待学 \(queue.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(StudyPalette.violet)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(StudyPalette.lilac.opacity(0.75), in: Capsule())
            }
            // 反向模式切换：正向「看英想中」↔ 反向「看中想英」
            HStack(spacing: 8) {
                Button {
                    withAnimation { reverseMode.toggle() }
                } label: {
                    Label(reverseMode ? "看中文回想英文" : "看英文回想中文", systemImage: "arrow.left.and.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(StudyPalette.violet)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(StudyPalette.lilac.opacity(0.55), in: Capsule())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.top, 6)
    }

    // MARK: 单张词卡
    private func cardView(for word: VocabularyWord) -> some View {
        VStack(spacing: 16) {
            HStack {
                Text("CET-6 · WORD CARD")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(StudyPalette.muted)
                Spacer()
                // 收藏标星：直接写入 StudyProgress，列表与收藏页同步生效
                Button {
                    progress.toggleFavorite(word)
                } label: {
                    Image(systemName: progress.schedule(for: word).isFavorite ? "star.fill" : "star")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(progress.schedule(for: word).isFavorite ? Color(red: 0.95, green: 0.68, blue: 0.20) : StudyPalette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("收藏 \(word.title)")
            }

            Spacer(minLength: 8)

            // 未翻开时：正向显示英文，反向显示中文；翻开后显示另一面与记忆线索
            if !isRevealed {
                VStack(spacing: 12) {
                    Text(reverseMode ? word.meaning : word.title)
                        .font(.system(size: reverseMode ? 26 : 38, weight: .bold, design: .rounded))
                        .foregroundStyle(StudyPalette.ink)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                        .lineLimit(reverseMode ? 3 : 1)
                    if !reverseMode {
                        phoneticLine(for: word)
                    } else if !word.displayPartOfSpeech.isEmpty {
                        Text(word.displayPartOfSpeech.uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(StudyPalette.violet)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    // 翻开后，正向显示中文释义，反向显示英文单词
                    Text(reverseMode ? word.title : word.meaning)
                        .font(.system(size: reverseMode ? 32 : 21, weight: .bold, design: .rounded))
                        .foregroundStyle(StudyPalette.violet)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                    if reverseMode {
                        phoneticLine(for: word)
                    }
                    Divider().background(StudyPalette.ink.opacity(0.08))
                    Text("构词：\(word.wordParts)")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(StudyPalette.ink)
                    Text("联想：\(word.mnemonic)")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(StudyPalette.muted)
                        .lineLimit(3)
                    if !word.example.isEmpty {
                        Text(word.example)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(StudyPalette.ink)
                            .lineSpacing(3)
                            .lineLimit(4)
                    }
                    if !word.translation.isEmpty {
                        Text(word.translation)
                            .font(.caption2)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(StudyPalette.muted)
                            .lineLimit(2)
                    }
                }
            }

            Spacer(minLength: 8)

            // 未翻开时显示「轻点查看」按钮，引导主动回忆
            if !isRevealed {
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        isRevealed = true
                    }
                } label: {
                    Label("轻点查看释义", systemImage: "hand.tap")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(StudyPalette.violet)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(StudyPalette.lilac.opacity(0.68), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 350)
        .padding(22)
        .background(.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(StudyPalette.ink.opacity(0.045), lineWidth: 1)
        }
        .shadow(color: StudyPalette.ink.opacity(0.055), radius: 20, x: 0, y: 9)
        // 点击卡片空白处也能翻开，操作更自然
        .contentShape(Rectangle())
        .onTapGesture {
            if !isRevealed {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) { isRevealed = true }
            }
        }
    }

    /// 音标为空时不画多余的分隔符，修复第一版「 · 一致的」这种空圆点问题
    private func phoneticLine(for word: VocabularyWord) -> some View {
        HStack(spacing: 10) {
            if !word.displayPhonetic.isEmpty {
                Text(word.displayPhonetic)
                    .font(.subheadline)
                    .foregroundStyle(StudyPalette.muted)
            } else if !word.displayPartOfSpeech.isEmpty {
                Text(word.displayPartOfSpeech.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.7)
                    .foregroundStyle(StudyPalette.muted)
            }
            Button {
                WordSpeaker.shared.speak(word.title)
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StudyPalette.violet)
                    .frame(width: 38, height: 38)
                    .background(StudyPalette.lilac.opacity(0.62), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("播放 \(word.title) 的英语发音")
        }
    }

    // MARK: 底部作答按钮
    private func actionButtons(for word: VocabularyWord) -> some View {
        HStack(spacing: 12) {
            Button {
                answer(word, remembered: false)
            } label: {
                Label("再复习", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(StudyPalette.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .opacity(isRevealed ? 1 : 0.45)
            .disabled(!isRevealed)

            Button {
                answer(word, remembered: true)
            } label: {
                Label("记住啦", systemImage: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(StudyPalette.violet, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .opacity(isRevealed ? 1 : 0.45)
            .disabled(!isRevealed)
        }
    }

    // MARK: 本组小结
    private var summaryView: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 20)
            Image(systemName: answered > 0 && Double(correct) / Double(answered) >= 0.8 ? "sparkles" : "book.closed.fill")
                .font(.system(size: 52))
                .foregroundStyle(StudyPalette.violet)
                .frame(width: 106, height: 106)
                .background(StudyPalette.lilac, in: Circle())
            Text("这一组完成啦")
                .font(.title2.weight(.bold))
                .foregroundStyle(StudyPalette.ink)
            Text("作答 \(answered) 次 · 记住 \(correct) 次")
                .font(.subheadline)
                .foregroundStyle(StudyPalette.muted)
            Text("答错的词已放进生词本，明天还会提醒你复习。")
                .font(.caption)
                .foregroundStyle(StudyPalette.muted)
                .multilineTextAlignment(.center)
            Button {
                startSession()
            } label: {
                Label("再来一组", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(StudyPalette.violet, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
            Spacer(minLength: 20)
        }
        .padding(.horizontal, 12)
    }

    // MARK: 会话逻辑

    /// 初始化队列，并重置本组计数
    private func startSession() {
        queue = progress.queue(for: mode)
        isRevealed = false
        answered = 0
        correct = 0
        if let first = queue.first {
            WordSpeaker.shared.speak(first.title)
        }
    }

    /// 作答：写入进度；答错则把词插回队列稍后再考
    private func answer(_ word: VocabularyWord, remembered: Bool) {
        progress.record(word, remembered: remembered)
        answered += 1
        if remembered { correct += 1 }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            queue.removeFirst()
            if !remembered {
                // 往后隔两张再出现，既不会立刻重复，也不会在本组里被遗忘
                queue.insert(word, at: min(2, queue.count))
            }
            isRevealed = false
        }
    }
}
