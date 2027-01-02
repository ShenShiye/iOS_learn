import SwiftUI
import ImageIO
import SafariServices
import Vision

enum Pitch {
    static let paper = tone(0xF5F5F1, 0x101311)
    static let surface = tone(0xFFFFFF, 0x1D221F)
    static let ink = tone(0x161D18, 0xF4F6EE)
    static let muted = tone(0x666C67, 0xAAB6AF)
    static let green = tone(0x006B49, 0x65DCAB)
    static let wash = tone(0xE1EFE7, 0x1C3930)
    static let orange = tone(0xC9480C, 0xFF965E)
    static let line = tone(0xDFE3DD, 0x343C37)
    static let field = Color(red: 0.01, green: 0.39, blue: 0.27)

    private static func tone(_ day: Int, _ night: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let n = traits.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255,
                           blue: CGFloat(n & 255) / 255, alpha: 1)
        })
    }
}

extension Date {
    var clock: String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: self)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
    func ago(_ now: Date) -> String {
        let delta = Int(now.timeIntervalSince(self))
        if delta < -90 { return formatted(.dateTime.month().day().hour().minute()) }
        if delta < 60 { return "刚刚" }
        if delta < 3600 { return "\(delta / 60)分钟前" }
        if Calendar.current.isDate(self, inSameDayAs: now) { return "\(delta / 3600)小时前" }
        if Calendar.current.isDateInYesterday(self) { return "昨天 \(clock)" }
        let style = Date.FormatStyle.dateTime.month().day()
        return formatted(Calendar.current.isDate(self, equalTo: now, toGranularity: .year) ? style : style.year())
    }
}

struct WebPage: Identifiable {
    let url: URL
    var id: URL { url }
}

struct Browser: UIViewControllerRepresentable {
    let page: WebPage
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let browser = SFSafariViewController(url: page.url)
        browser.preferredControlTintColor = UIColor(Pitch.green)
        return browser
    }
    func updateUIViewController(_ browser: SFSafariViewController, context: Context) {}
}

struct ToolButton: View {
    let symbol: String
    let name: String
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if busy { ProgressView() }
                else { Image(systemName: symbol).font(.system(size: 19, weight: .medium)) }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .foregroundStyle(Pitch.ink)
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .disabled(busy)
    }
}

struct Strip: View {
    let labels: [String]
    @Binding var choice: String
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 19) {
                    ForEach(labels, id: \.self) { name in
                        let active = name == choice
                        Button { choice = name } label: {
                            Text(name)
                                .font(.body.weight(active ? .bold : .medium))
                                .foregroundStyle(active ? Pitch.ink : Pitch.muted)
                                .frame(minWidth: 38, minHeight: 44)
                                .overlay(alignment: .bottom) {
                                    if active {
                                        Capsule().fill(Pitch.green).frame(width: 26, height: 3)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .id(name)
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)
            .onChange(of: choice) { _, value in
                withAnimation(reduce ? nil : .easeOut(duration: 0.22)) { proxy.scrollTo(value, anchor: .center) }
            }
        }
    }
}

struct SaveButton: View {
    @Environment(NewsDesk.self) private var desk
    let item: Story

    var body: some View {
        let saved = desk.bookmarked(item)
        Button { desk.toggleBookmark(item) } label: {
            Image(systemName: saved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(saved ? Pitch.orange : Pitch.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(saved ? "取消收藏" : "收藏报道")
        .sensoryFeedback(.selection, trigger: saved)
    }
}

private final class PressPhoto: Sendable {
    let image: UIImage
    private let focus: CGPoint

    init(_ cg: CGImage) {
        image = UIImage(cgImage: cg)
        // Compute a crop anchor on device. Keep only the position, never identities.
        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
        let faces = (request.results ?? []).map(\.boundingBox)
        if let main = faces.max(by: { $0.width < $1.width }) {
            let group = faces.filter { $0.width >= 0.75 * main.width }.reduce(main) { $0.union($1) }
            let region = group.width > 0.68 ? main : group
            focus = CGPoint(x: region.midX, y: 1 - region.midY + region.height * 0.3)
        } else {
            focus = CGPoint(x: 0.5, y: 0.5)
        }
    }

    func fitted(to box: CGSize) -> some View {
        let scale = max(box.width / image.size.width, box.height / image.size.height)
        let w = image.size.width * scale, h = image.size.height * scale
        let dx = max(box.width - w, min(0, box.width / 2 - focus.x * w))
        let dy = max(box.height - h, min(0, box.height / 2 - focus.y * h))
        return Image(uiImage: image).resizable().frame(width: w, height: h)
            .position(x: w / 2 + dx, y: h / 2 + dy)
    }
}

enum CoverWarmup {
    // Cache the first few off-screen thumbnails without spending cellular data on prefetch.
    static func prepare(_ stories: [Story]) async {
        await PressCache.prune()
        var seen = Set<URL>()
        let first = League.channels.flatMap { league in
            stories.lazy.filter { $0.leagues.contains(league) }.prefix(6)
        }
        for story in first where seen.insert(story.id).inserted {
            if Task.isCancelled { return }
            guard !FileManager.default.fileExists(atPath: PressCache.cover(story).path),
                  let image = story.image else { continue }
            _ = await Photos.shared.load(image, for: story, unmeteredOnly: true)
        }
    }
}

private actor Photos {
    static let shared = Photos()
    private let cache = NSCache<NSString, PressPhoto>()
    private var pending: [URL: Task<PressPhoto?, Never>] = [:]

    init() { cache.totalCostLimit = 75 * 1024 * 1024 }

    private func decode(_ data: Data) -> PressPhoto? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1280,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(PressPhoto.init)
    }

    func stored(_ item: Story) async -> PressPhoto? {
        let file = PressCache.cover(item)
        let key = file.lastPathComponent as NSString
        if let photo = cache.object(forKey: key) { return photo }
        guard let data = try? Data(contentsOf: file), let photo = decode(data) else { return nil }
        cache.setObject(photo, forKey: key, cost: Int(photo.image.size.width * photo.image.size.height) * 4)
        await FeedHealth.shared.image("disk")
        return photo
    }

    func load(_ url: URL, for item: Story, unmeteredOnly: Bool = false) async -> PressPhoto? {
        let key = url.absoluteString as NSString
        if let image = cache.object(forKey: key) { return image }
        if let request = pending[url] { return await request.value }
        let task = Task { () -> PressPhoto? in
            do {
                let data = try await Web.data(url, limit: 12_000_000, cached: true, unmeteredOnly: unmeteredOnly)
                guard let image = decode(data) else { return nil }
                let file = PressCache.cover(item)
                if !FileManager.default.fileExists(atPath: file.path), data.count < 4_000_000 {
                    PressCache.write(data, at: file)
                }
                await FeedHealth.shared.image("online")
                return image
            } catch {
                if !unmeteredOnly { await FeedHealth.shared.image("error\((error as NSError).code)") }
                return nil
            }
        }
        pending[url] = task
        let image = await task.value
        pending[url] = nil
        if let image { cache.setObject(image, forKey: key, cost: Int(image.image.size.width * image.image.size.height) * 4) }
        return image
    }
}

struct Cover: View {
    let item: Story
    var ratio: CGFloat = 1.45
    var large = false
    @State private var picture: PressPhoto?
    @State private var failed = false
    @Environment(NewsDesk.self) private var desk

    var body: some View {
        Color.clear.aspectRatio(ratio, contentMode: .fit)
            .overlay {
                GeometryReader { box in
                    ZStack {
                        if let picture {
                            picture.fitted(to: box.size)
                        } else if item.source == .market {
                            MarketCover(date: item.date)
                        } else if failed {
                            ZStack {
                                Pitch.wash
                                Image(systemName: item.source == .basketball ? "basketball" : "soccerball")
                                    .font(.system(size: 76, weight: .light)).foregroundStyle(Pitch.green.opacity(0.13))
                                    .offset(x: 53, y: 18)
                                Text(item.byline).font(.headline.italic()).foregroundStyle(Pitch.green)
                            }
                        } else { Pitch.line }
                    }
                    .frame(width: box.size.width, height: box.size.height)
                    .clipped()
                }
            }
            .accessibilityHidden(true)
            .task(id: "\(item.id)|\(item.image?.absoluteString ?? "")|\(desk.imageRevision)") {
                guard picture == nil || failed else { return }
                failed = false
                if let offline = await Photos.shared.stored(item) {
                    guard !Task.isCancelled else { return }
                    picture = offline
                    if !large && item.source == .market { return }
                }
                var url = item.image
                if url == nil && desk.busy && !large && item.source != .market {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
                if url == nil { url = await StoryMetadata.shared.read(item).0 }
                guard !Task.isCancelled else { return }
                if let url, picture == nil {
                    picture = await Photos.shared.load(url, for: item)
                }
                guard !Task.isCancelled else { return }
                if let url, url.host == "tu.duoduocdn.com", url.path.contains("_thumb."),
                   let full = URL(string: url.absoluteString.replacingOccurrences(of: "_thumb.", with: ".")) {
                    if !large && picture != nil {
                        do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
                    }
                    if let sharp = await Photos.shared.load(full, for: item, unmeteredOnly: !large && picture != nil) {
                        picture = sharp
                    }
                }
                if picture == nil, !Task.isCancelled, let other = await StoryMetadata.shared.read(item).0, other != url {
                    picture = await Photos.shared.load(other, for: item)
                }
                failed = picture == nil
            }
    }
}

// RSS includes no artwork. Use a dated title page while the publisher's photo loads.
private struct MarketCover: View {
    let date: Date

    var body: some View {
        ZStack(alignment: .leading) {
            Color(red: 0.06, green: 0.19, blue: 0.26)
            Image(systemName: "soccerball")
                .font(.system(size: 112, weight: .ultraLight))
                .foregroundStyle(.white.opacity(0.12))
                .rotationEffect(.degrees(-18))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .offset(x: 38, y: 20)
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.body.bold()).foregroundStyle(Color.orange)
                Text("Transfermarkt").font(.headline.bold().italic())
                Text(date, format: .dateTime.month().day()).font(.caption)
            }
            .foregroundStyle(.white).padding(.horizontal, 14)
            .offset(y: -9)
        }
    }
}

struct TopicButton: View {
    @Environment(NewsDesk.self) private var desk
    let name: String

    var body: some View {
        let on = desk.follows(name)
        Button { desk.toggle(name) } label: {
            HStack(spacing: 4) {
                Image(systemName: on ? "checkmark" : "plus").font(.caption.bold())
                Text(name).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .padding(.vertical, 8).padding(.horizontal, 12)
            .foregroundStyle(on ? Pitch.green : Pitch.ink)
            .background(on ? Pitch.wash : Pitch.paper, in: Capsule())
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel((on ? "取消关注" : "关注") + name)
    }
}
