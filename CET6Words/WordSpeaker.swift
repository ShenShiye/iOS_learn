import AVFoundation

// MARK: - 英语朗读器
//
// 把语音合成单独抽成一个类，是「单一职责」的体现：
// ContentView 只管界面，需要发音时调用 WordSpeaker.shared.speak(word)。
// @MainActor 保证所有对 AVSpeechSynthesizer 的操作都在主线程执行，
// 避免 SwiftUI 并发检查报警。
@MainActor
final class WordSpeaker {
    /// 单例：整个 App 共用一个合成器，避免多个语音同时抢播
    static let shared = WordSpeaker()

    private let synthesizer = AVSpeechSynthesizer()
    private var isConfigured = false

    private init() {}

    func speak(_ word: String, rate: Float = 0.82) {
        configureAudioSessionIfNeeded()
        // 先停掉上一段朗读，再播新词，防止快速切卡时声音重叠
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: word)
        // 选美音；若系统没有该语音包，设为 nil 会自动回退到默认英语语音
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * rate
        synthesizer.speak(utterance)
    }

    /// 系统静音开关打开时，默认类别可能不发声；
    /// 设为 .playback 能让背单词时的朗读始终可听（学习类 App 的常用做法）。
    private func configureAudioSessionIfNeeded() {
        guard !isConfigured else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        isConfigured = true
    }
}
