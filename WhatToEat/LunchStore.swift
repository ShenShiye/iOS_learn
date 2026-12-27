import Foundation
import SwiftUI

// MARK: - 午餐决策与本地数据持久化
//
// 学习要点（ObservableObject 状态中枢）：
// 1. @MainActor 保证所有 @Published 属性都在主线程更新，避免 SwiftUI 并发警告。
// 2. @Published 属性变化会自动发出 objectWillChange，订阅它的视图随之刷新。
// 3. 候选池、收藏、最近记录等「业务规则」都收在这里，ContentView 只负责展示与交互，
//    这是 MVVM 中 ViewModel 的典型职责。
// 4. UserDefaults 负责轻量持久化；自定义菜品用 JSONEncoder 编码成 Data 存储。
@MainActor
final class LunchStore: ObservableObject {
    @Published var selectedMood: LunchMood = .any
    @Published var selectedCategory: FoodCategory = .all
    @Published var currentFood: FoodItem?
    @Published var favorites: [String] = []
    @Published var customFoods: [FoodItem] = []
    @Published var recentNames: [String] = []
    @Published var confirmedFood: FoodItem?

    private let defaults = UserDefaults.standard
    private let favoritesKey = "wte.favorites"
    private let customKey = "wte.customFoods"
    private let recentKey = "wte.recentNames"

    init() {
        favorites = defaults.stringArray(forKey: favoritesKey) ?? []
        recentNames = defaults.stringArray(forKey: recentKey) ?? []
        if let data = defaults.data(forKey: customKey),
           let decoded = try? JSONDecoder().decode([FoodItem].self, from: data) {
            customFoods = decoded
        }
    }

    var allFoods: [FoodItem] {
        FoodCatalog.default + customFoods
    }

    /// 按「分类 + 心情」筛选，并尽量避开最近两次吃过的，减少连续重复
    /// 学习要点：计算属性每次读取时按当前条件现算，天然保证与筛选状态同步；
    /// 每一步都做「结果非空才采用」保护，避免筛到空数组让用户无菜可选。
    var candidatePool: [FoodItem] {
        var pool = allFoods
        if selectedCategory != .all {
            pool = pool.filter { $0.category == selectedCategory }
        }
        if selectedMood != .any {
            let matched = pool.filter { $0.moods.contains(selectedMood) }
            if !matched.isEmpty { pool = matched }
        }
        if pool.count > 3 {
            let recent = Array(recentNames.prefix(2))
            let fresh = pool.filter { !recent.contains($0.name) }
            if !fresh.isEmpty { pool = fresh }
        }
        return pool
    }

    var favoriteFoods: [FoodItem] {
        allFoods.filter { favorites.contains($0.id) }
    }

    /// 从候选池随机抽一道；尽量不与当前显示重复
    func pickRandom(excluding current: FoodItem? = nil) -> FoodItem? {
        var pool = candidatePool
        if pool.isEmpty { pool = allFoods }
        guard !pool.isEmpty else { return nil }
        if pool.count > 1, let current {
            let filtered = pool.filter { $0.id != current.id }
            if !filtered.isEmpty { pool = filtered }
        }
        return pool.randomElement()
    }

    /// 抽选动画中快速掠过的候选（只取有真实照片的菜品，视觉更流畅）
    func flashCandidate() -> FoodItem? {
        let photoFoods = allFoods.filter { !$0.imageName.isEmpty }
        return (photoFoods.isEmpty ? allFoods : photoFoods).randomElement()
    }

    func isFavorite(_ food: FoodItem) -> Bool {
        favorites.contains(food.id)
    }

    func toggleFavorite(_ food: FoodItem) {
        if favorites.contains(food.id) {
            favorites.removeAll { $0 == food.id }
        } else {
            favorites.append(food.id)
        }
        defaults.set(favorites, forKey: favoritesKey)
    }

    func confirmCurrent() {
        guard let food = currentFood else { return }
        confirmedFood = food
        recentNames.removeAll { $0 == food.name }
        recentNames.insert(food.name, at: 0)
        if recentNames.count > 8 { recentNames = Array(recentNames.prefix(8)) }
        defaults.set(recentNames, forKey: recentKey)
    }

    func dismissConfirmation() {
        confirmedFood = nil
        currentFood = nil
    }

    func select(_ food: FoodItem) {
        currentFood = food
        confirmedFood = nil
    }

    func addCustomFood(name: String, emoji: String, category: FoodCategory, price: Int, minutes: Int, calories: Int) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let item = FoodItem(
            id: "custom-\(UUID().uuidString)",
            name: trimmed,
            emoji: emoji,
            category: category,
            moods: [.any],
            price: max(price, 0),
            minutes: max(minutes, 1),
            note: "你自己加进来的心仪午餐",
            calories: max(calories, 0),
            protein: 25,
            carbs: 65,
            fat: 18,
            ingredients: ["自定义菜品"],
            recipe: "记录自己常吃的一顿，热量为大致估算值",
            imageName: "",
            isCustom: true
        )
        customFoods.append(item)
        saveCustomFoods()
    }

    func deleteCustomFood(_ food: FoodItem) {
        guard food.isCustom else { return }
        customFoods.removeAll { $0.id == food.id }
        favorites.removeAll { $0 == food.id }
        defaults.set(favorites, forKey: favoritesKey)
        saveCustomFoods()
    }

    /// 把自定义菜品数组编码成 JSON Data 落盘
    private func saveCustomFoods() {
        guard let data = try? JSONEncoder().encode(customFoods) else { return }
        defaults.set(data, forKey: customKey)
    }
}
