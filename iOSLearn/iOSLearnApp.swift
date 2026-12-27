import SwiftUI

// MARK: - 天气 App 入口
//
// 学习要点：
// 1. @main 标记程序入口，App 协议要求实现 body 属性，返回 some Scene。
// 2. WindowGroup 在 iOS 上创建应用主窗口，其根视图是 ContentView。
// 3. 这个 App 是第一版「模拟数据」架构，第二版接入真实天气 API 时入口无需改动。
@main
struct iOSLearnApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
