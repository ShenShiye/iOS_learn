import SwiftUI

// MARK: - 四选一自测题
//
// 一道题由「目标词 + 4 个互不相同的选项」组成。
// promptIsChinese 决定出题方向：true 看中文选英文，false 看英文选中文。
private struct QuizQuestion {
    let word: VocabularyWord
    let options: [VocabularyWord]
    let promptIsChinese: Bool

    /// 正确答案在选项中的位置，供判分与高亮使用
    var correctID: String { word.id }
}

// MARK: - 自测练习视图
//
// 主动提取（active recall）比反复看卡片更能巩固长期记忆。
// 答对会计入间隔复习计划，答错会自动进入生词本，与学习页共用同一份进度。
struct QuizView: View {
    @ObservedObject var progress: StudyProgress
    @Environment(\.dismiss) private var dismiss

    /// 一组自测固定 10 题，答完给小结
    private let quizLength = 10
    @State private var question: QuizQuestion?
    @State private var selectedID: String?
    @State private var answered = 0
    @State private var correct = 0
    @State private var reverseMode = false

    private var isFinished: Bool { answered >= quizLength }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if isFinished {
                    resultView
                } else if let question {
                    questionView(question)
                } else {
                    ProgressView("正在准备题目…")
                        .frame(maxHeight: .infinity)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 12)
            .background(StudyPalette.canvas.ignoresSafeArea())
            .navigationTitle("词汇自测")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("结束") { dismiss() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(StudyPalette.muted)
                }
            }
            .task { startQuiz() }
        }
    }

    // MARK: 题目区
    private func questionView(_ question: QuizQuestion) -> some View {
        VStack(spacing: 16) {
            // 顶部：进度 + 出题方向切换
            HStack {
                Text("第 \(answered + 1) / \(quizLength) 题")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(StudyPalette.muted)
                Spacer()
                Button {
                    withAnimation { reverseMode.toggle() }
                    nextQuestion()
                } label: {
                    Label(reverseMode ? "看中文选词" : "看英文选义", systemImage: "arrow.left.and.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(StudyPalette.violet)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(StudyPalette.lilac.opacity(0.6), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            // 题干卡片
            VStack(spacing: 8) {
                Text(question.promptIsChinese ? "选出对应的英文单词" : "选出正确的中文释义")
                    .font(.caption.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(StudyPalette.muted)
                Text(question.promptIsChinese ? question.word.meaning : question.word.title)
                    .font(.system(size: question.promptIsChinese ? 22 : 32, weight: .bold, design: .rounded))
                    .foregroundStyle(StudyPalette.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .lineLimit(3)
                if !question.promptIsChinese && !question.word.displayPhonetic.isEmpty {
                    Button {
                        WordSpeaker.shared.speak(question.word.title)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(StudyPalette.violet)
                            .frame(width: 38, height: 38)
                            .background(StudyPalette.lilac.opacity(0.62), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("播放发音")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 160)
            .padding(20)
            .background(.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: StudyPalette.ink.opacity(0.045), radius: 16, x: 0, y: 8)

            // 四个选项：用 enumerated() 拿到序号，统一显示 A / B / C / D
            VStack(spacing: 10) {
                ForEach(Array(question.options.enumerated()), id: \.element.id) { index, option in
                    optionButton(option, letter: ["A", "B", "C", "D"][index], question: question)
                }
            }

            // 选定后显示反馈与「下一题」
            if selectedID != nil {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: selectedID == question.correctID ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(selectedID == question.correctID ? Color(red: 0.22, green: 0.58, blue: 0.38) : Color(red: 0.85, green: 0.34, blue: 0.32))
                        Text(selectedID == question.correctID ? "答对啦，已安排下次复习" : "记到生词本了，稍后会再遇到")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(StudyPalette.ink)
                        Spacer()
                    }
                    Button {
                        nextQuestion()
                    } label: {
                        Text(answered + 1 >= quizLength ? "查看本组成绩" : "下一题")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(StudyPalette.violet, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            Spacer(minLength: 0)
        }
    }

    /// 单个选项按钮：未作答时是普通卡片，作答后高亮正确/错误
    private func optionButton(_ option: VocabularyWord, letter: String, question: QuizQuestion) -> some View {
        let text = question.promptIsChinese ? option.title : option.meaning
        let isCorrect = option.id == question.correctID
        let isChosen = selectedID == option.id
        let answeredState = selectedID != nil
        let background: Color = answeredState
            ? (isCorrect ? StudyPalette.mint : (isChosen ? Color(red: 0.99, green: 0.86, blue: 0.85) : .white))
            : .white
        let border: Color = answeredState && isCorrect
            ? Color(red: 0.22, green: 0.58, blue: 0.38)
            : StudyPalette.ink.opacity(0.05)

        return Button {
            guard selectedID == nil else { return } // 防止一题重复点选
            choose(option, question: question)
        } label: {
            HStack(spacing: 12) {
                Text(letter)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(StudyPalette.violet)
                    .frame(width: 30, height: 30)
                    .background(StudyPalette.lilac.opacity(0.65), in: Circle())
                Text(text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(StudyPalette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if answeredState && isCorrect {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color(red: 0.22, green: 0.58, blue: 0.38))
                } else if answeredState && isChosen {
                    Image(systemName: "xmark")
                        .foregroundStyle(Color(red: 0.85, green: 0.34, blue: 0.32))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .background(background, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(border, lineWidth: answeredState && isCorrect ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(answeredState)
    }

    // MARK: 成绩小结
    private var resultView: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 20)
            Image(systemName: "trophy.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color(red: 0.95, green: 0.68, blue: 0.20))
                .frame(width: 104, height: 104)
                .background(StudyPalette.lilac.opacity(0.6), in: Circle())
            Text("自测完成")
                .font(.title2.weight(.bold))
                .foregroundStyle(StudyPalette.ink)
            Text("答对 \(correct) / \(quizLength) 题 · 正确率 \(correct * 100 / max(answered, 1))%")
                .font(.subheadline)
                .foregroundStyle(StudyPalette.muted)
            Text("答错的词已经收进生词本，可以用「生词巩固」再练一轮。")
                .font(.caption)
                .foregroundStyle(StudyPalette.muted)
                .multilineTextAlignment(.center)
            Button {
                startQuiz()
            } label: {
                Label("再来一组", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(StudyPalette.violet, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            Spacer(minLength: 20)
        }
    }

    // MARK: 出题与判分逻辑

    private func startQuiz() {
        answered = 0
        correct = 0
        selectedID = nil
        nextQuestion()
    }

    private func nextQuestion() {
        selectedID = nil
        if answered >= quizLength { return }
        question = makeQuestion()
    }

    /// 组题：优先从生词、到期复习词和未掌握词中抽题；干扰项从全词库随机取，保证不重复
    private func makeQuestion() -> QuizQuestion {
        let pool: [VocabularyWord]
        let weak = progress.weakWords
        let due = progress.dueReviewWords
        let fresh = WordCatalog.words.filter { !progress.learnedIDs.contains($0.id) }
        if !weak.isEmpty && Int.random(in: 0..<3) == 0 {
            pool = weak
        } else if !due.isEmpty && Int.random(in: 0..<2) == 0 {
            pool = due
        } else {
            pool = fresh.isEmpty ? WordCatalog.words : fresh
        }
        let target = pool.randomElement() ?? WordCatalog.words[0]
        var options = [target]
        var used = Set([target.id])
        // 3991 词里随机取 3 个不同词；用 Set 去重，理论上极少循环超过几次
        while options.count < 4 {
            guard let candidate = WordCatalog.words.randomElement(), used.insert(candidate.id).inserted else { continue }
            options.append(candidate)
        }
        return QuizQuestion(word: target, options: options.shuffled(), promptIsChinese: !reverseMode)
    }

    private func choose(_ option: VocabularyWord, question: QuizQuestion) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            selectedID = option.id
        }
        let isCorrect = option.id == question.correctID
        if isCorrect { correct += 1 }
        answered += 1
        // 复用同一套复习计划：答对推进熟练阶段，答错进入生词本
        progress.record(question.word, remembered: isCorrect)
        WordSpeaker.shared.speak(question.word.title)
    }
}
