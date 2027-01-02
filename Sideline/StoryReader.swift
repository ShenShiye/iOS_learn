import SwiftUI

struct StoryReader: View {
    let item: Story
    @Environment(NewsDesk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @State private var english = false
    @State private var summary = ""
    @State private var browser: WebPage?
    @State private var loading = false
    @State private var warnBeforeLeaving = false

    private func display(_ text: String) -> String {
        english ? text : desk.chinese[text] ?? text
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Cover(item: item, ratio: 1.55, large: true)
                    VStack(alignment: .leading, spacing: 16) {
                        Text(item.leagues.map(\.rawValue).joined(separator: "  /  "))
                            .font(.subheadline.bold()).foregroundStyle(Pitch.green)
                        Text(display(item.title))
                            .font(.title2.bold()).lineSpacing(4)
                            .textSelection(.enabled)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.credit.isEmpty || item.credit == item.byline ? item.byline : "\(item.byline) · \(item.credit)")
                                .font(.subheadline.weight(.semibold))
                            Text(item.date, format: .dateTime.year().month().day().hour().minute())
                                .font(.footnote).foregroundStyle(Pitch.muted)
                        }
                        if item.source == .market {
                            if desk.chinese[item.title] != nil {
                                Button(english ? "查看简体中文" : "查看英文原文") { english.toggle() }
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(Pitch.green)
                            } else if desk.translationFailed {
                                Button("重试中文翻译") { desk.revision += 1 }
                            }
                        }
                        Divider()
                        if loading {
                            ProgressView().frame(maxWidth: .infinity)
                        } else if !summary.isEmpty, summary != item.title {
                            Text("内容提要").font(.caption.bold()).foregroundStyle(Pitch.muted)
                            Text(display(summary)).lineSpacing(6).textSelection(.enabled)
                        }
                        Button {
                            if desk.tickets.active.isEmpty { browser = WebPage(url: item.url) }
                            else { warnBeforeLeaving = true }
                        } label: {
                            Label("阅读原文", systemImage: "arrow.up.right")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 49)
                                .foregroundStyle(.white)
                                .background(Pitch.field, in: RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reader.open")
                        if !item.topics.isEmpty {
                            Text("关注相关话题").font(.headline).padding(.top, 10)
                            ScrollView(.horizontal) {
                                HStack {
                                    ForEach(Array(Set(item.topics)).sorted(), id: \.self) { name in
                                        TopicButton(name: name)
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                    }
                    .padding(20)
                }
                .foregroundStyle(Pitch.ink)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .background(Pitch.surface.ignoresSafeArea())
            .navigationTitle(item.byline).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    SaveButton(item: item)
                    ShareLink(item: item.url, subject: Text(item.title)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("分享原文")
                }
            }
            .task {
                if item.source == .market { summary = item.excerpt; return }
                loading = true
                let value = await StoryMetadata.shared.read(item).1
                loading = false
                if !value.isEmpty, value != item.title {
                    summary = value
                    if let last = value.last, !"。.!！?？…」”".contains(last) { summary += "…" }
                }
            }
            .fullScreenCover(item: $browser) { page in Browser(page: page).ignoresSafeArea() }
            .alert("原文网页可能包含赛果", isPresented: $warnBeforeLeaving) {
                Button("继续打开") { browser = WebPage(url: item.url) }
                Button("取消", role: .cancel) {}
            } message: { Text("你有正在防剧透的比赛。网页中的内容不受保护。") }
        }
    }
}
