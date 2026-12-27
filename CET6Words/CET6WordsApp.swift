import SwiftUI

// MARK: - App 入口
//
// SwiftUI 应用的入口必须标注 @main，并遵守 App 协议。
// WindowGroup 负责创建主窗口；在 iOS 上，一个 WindowGroup 对应一个 App 的主界面。
@main
struct CET6WordsApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
