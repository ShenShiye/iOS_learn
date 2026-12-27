import Foundation
import SwiftUI

// MARK: - 午餐 App 领域模型
//
// 学习要点：
// 1. 三个枚举都同时遵守 CaseIterable（可用 .allCases 遍历生成筛选按钮）、
//    Identifiable（可直接用于 ForEach / Picker）、Codable（可存进 UserDefaults）、
//    Hashable（可放进 Set 或作为 Dictionary 的 key）。
// 2. FoodItem 用 String 枚举原始值存储分类与心情，比存数字更可读、也更耐重构。

// MARK: - 美食品类
enum FoodCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case all = "全部"
    case rice = "米饭"
    case noodle = "面食"
    case light = "轻食"
    case japanese = "日料"
    case western = "西餐"
    case fast = "快餐"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .all: return "✨"
        case .rice: return "🍚"
        case .noodle: return "🍜"
        case .light: return "🥗"
        case .japanese: return "🍣"
        case .western: return "🍝"
        case .fast: return "🍔"
        }
    }
}

// MARK: - 今天的心情 / 需求
enum LunchMood: String, CaseIterable, Identifiable, Codable, Hashable {
    case any = "随便都行"
    case light = "清淡点"
    case filling = "要吃饱"
    case quick = "赶时间"
    case treat = "犒劳自己"
    case budget = "省点钱"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .any: return "😋"
        case .light: return "🥬"
        case .filling: return "🍖"
        case .quick: return "⚡"
        case .treat: return "🎉"
        case .budget: return "💰"
        }
    }

    var hint: String {
        switch self {
        case .any: return "把选择权交给运气"
        case .light: return "少油少负担，下午更清醒"
        case .filling: return "踏实吃饱，能量拉满"
        case .quick: return "出餐快，不耽误事"
        case .treat: return "辛苦了，今天值得好一点"
        case .budget: return "好吃不贵，钱包也开心"
        }
    }
}

// MARK: - 一道午餐菜谱
struct FoodItem: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let emoji: String
    let category: FoodCategory
    let moods: [LunchMood]
    let price: Int          // 大致人均，单位：元
    let minutes: Int        // 大致等待时间，单位：分钟
    let note: String        // 一句推荐语
    let calories: Int       // 一份约含热量，单位：千卡
    let protein: Int        // 蛋白质，单位：克
    let carbs: Int          // 碳水化合物，单位：克
    let fat: Int            // 脂肪，单位：克
    let ingredients: [String]
    let recipe: String      // 做法要点
    let imageName: String   // 对应 FoodPhotos.xcassets 中的图片名；自定义菜品为空
    var isCustom: Bool = false

    /// 热量档位，用于视觉提示
    var calorieLevel: String {
        if calories < 450 { return "轻盈" }
        if calories < 650 { return "适中" }
        if calories < 780 { return "扎实" }
        return "满足感拉满"
    }
}
