import SwiftUI

// MARK: - 「中午吃什么」App 入口
//
// 学习要点：
// 1. @main + App 协议是 SwiftUI 应用的固定入口写法。
// 2. 业务状态放在 ContentView 的 @StateObject LunchStore 中，
//    入口文件保持极简，方便一眼看清程序结构。
@main
struct WhatToEatApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
