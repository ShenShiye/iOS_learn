import SwiftUI

// MARK: - 「中午吃什么」主界面
//
// 学习要点：
// 1. @StateObject 创建并持有 LunchStore；所有子视图通过同一个 store 读写状态。
// 2. .sensoryFeedback(_:trigger:) 是 SwiftUI 的触感反馈修饰符，
//    只在 trigger 值变化时震动一次，适合抽选与确认这类即时反馈。
// 3. .sheet(item:) 绑定可选模型，适合「点开某道菜看详情」；
//    .sheet(isPresented:) 绑定 Bool，适合开关弹层。
// 4. startSpin() 用 Task + Task.sleep 串起一组逐渐拉长的间隔，
//    制造「快速掠过 → 慢慢减速 → 定格」的转盘手感，全程不阻塞主线程。
struct ContentView: View {
    @StateObject private var store = LunchStore()
    @State private var isSpinning = false
    @State private var spinTick = 0
    @State private var showingLibrary = false
    @State private var showingMenu = false
    @State private var showingAdd = false
    @State private var detailFood: FoodItem?
    @State private var newFoodName = ""
    @State private var newFoodEmoji = "🍱"
    @State private var newFoodCategory: FoodCategory = .rice
    @State private var newFoodPrice = 30
    @State private var newFoodMinutes = 10
    @State private var newFoodCalories = 550

    private let ink = Color(red: 0.22, green: 0.15, blue: 0.13)

    var body: some View {
        ZStack {
            AmbientBackground(mood: store.selectedMood)

            ScrollView {
                VStack(spacing: 18) {
                    header
                    moodSection
                    categorySection
                    SpinnerView(
                        food: store.currentFood,
                        isSpinning: isSpinning,
                        isFavorite: store.currentFood.map(store.isFavorite) ?? false,
                        onFavoriteTap: {
                            if let food = store.currentFood {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                    store.toggleFavorite(food)
                                }
                            }
                        },
                        onPhotoTap: {
                            if let food = store.currentFood { detailFood = food }
                        }
                    )
                    actionRow
                    if let food = store.currentFood, !isSpinning {
                        recipePreviewCard(food)
                    }
                    recentSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 36)
            }

            if let confirmed = store.confirmedFood {
                celebrationOverlay(confirmed)
            }
        }
        .sensoryFeedback(.selection, trigger: spinTick)
        .sensoryFeedback(.success, trigger: store.confirmedFood?.id)
        .sheet(isPresented: $showingLibrary) { librarySheet }
        .sheet(item: $detailFood) { food in recipeSheet(food) }
        .sheet(isPresented: $showingMenu) { menuSheet }
        .sheet(isPresented: $showingAdd) { addFoodSheet }
    }

    // MARK: - 顶部问候
    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(dateLine)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("中午吃什么")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                Text(greeting)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Button { showingLibrary = true } label: {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 17))
                        .frame(width: 42, height: 42)
                        .lunchGlass(cornerRadius: 14)
                        .foregroundStyle(ink)
                }
                .accessibilityLabel("浏览全部菜谱")
                Button { showingMenu = true } label: {
                    Image(systemName: "heart.text.square.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color(red: 0.92, green: 0.38, blue: 0.42))
                        .frame(width: 42, height: 42)
                        .lunchGlass(cornerRadius: 14)
                }
                .accessibilityLabel("我的午餐本")
            }
        }
    }

    private var dateLine: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 EEEE"
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter.string(from: Date())
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 11 { return "早上好，先惦记一下午饭 ☀️" }
        if hour < 14 { return "中午好，该好好吃饭啦 🍽️" }
        return "辛苦啦，下一顿想吃点什么 ✨"
    }

    // MARK: - 心情选择
    private var moodSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("今天想怎么吃？", subtitle: store.selectedMood.hint)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(LunchMood.allCases) { mood in
                        let selected = store.selectedMood == mood
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                store.selectedMood = mood
                                store.currentFood = nil
                                store.confirmedFood = nil
                            }
                            spinTick += 1
                        } label: {
                            HStack(spacing: 6) {
                                Text(mood.emoji)
                                Text(mood.rawValue)
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? .white : ink)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 10)
                            .background(
                                selected
                                    ? AnyShapeStyle(lunchPrimaryGradient)
                                    : AnyShapeStyle(Color.white.opacity(0.68)),
                                in: Capsule()
                            )
                            .shadow(color: .black.opacity(selected ? 0.12 : 0.04), radius: 8, y: 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 3)
            }
        }
    }

    // MARK: - 分类筛选
    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("来点什么类型", subtitle: "\(store.candidatePool.count) 道可选")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FoodCategory.allCases) { category in
                        let selected = store.selectedCategory == category
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                store.selectedCategory = category
                                store.currentFood = nil
                                store.confirmedFood = nil
                            }
                            spinTick += 1
                        } label: {
                            HStack(spacing: 5) {
                                Text(category.icon)
                                Text(category.rawValue)
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(selected ? .white : ink.opacity(0.8))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(
                                selected
                                    ? AnyShapeStyle(ink)
                                    : AnyShapeStyle(Color.white.opacity(0.58)),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 3)
            }
        }
    }

    private func sectionHeader(_ title: String, subtitle: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(ink)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    // MARK: - 操作按钮
    private var actionRow: some View {
        HStack(spacing: 12) {
            Button {
                startSpin()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isSpinning ? "sparkles" : (store.currentFood == nil ? "wand.and.stars" : "arrow.triangle.2.circlepath"))
                    Text(isSpinning ? "正在挑…" : (store.currentFood == nil ? "帮我选一个" : "再换一个"))
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .foregroundStyle(.white)
                .background(lunchPrimaryGradient, in: RoundedRectangle(cornerRadius: 20))
                .shadow(color: Color(red: 1.0, green: 0.42, blue: 0.30).opacity(0.32), radius: 16, y: 8)
                .scaleEffect(isSpinning ? 0.98 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: isSpinning)
            }
            .disabled(isSpinning)
            .accessibilityLabel("随机推荐午餐")

            if let food = store.currentFood, !isSpinning {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                        store.confirmCurrent()
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                        Text("就吃它")
                            .font(.caption.weight(.bold))
                    }
                    .frame(width: 82, height: 56)
                    .foregroundStyle(Color(red: 0.16, green: 0.62, blue: 0.38))
                    .lunchGlass(cornerRadius: 20)
                }
                .accessibilityLabel("确定就吃 \(food.name)")
            }
        }
    }

    // MARK: - 推荐语与营养速览
    private func recipePreviewCard(_ food: FoodItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "quote.bubble.fill")
                    .font(.subheadline)
                    .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.34))
                Text(food.note)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(ink)
                Spacer(minLength: 0)
            }

            HStack(spacing: 14) {
                nutrientTag("蛋白", value: food.protein, color: Color(red: 0.24, green: 0.66, blue: 0.48))
                nutrientTag("碳水", value: food.carbs, color: Color(red: 0.98, green: 0.64, blue: 0.28))
                nutrientTag("脂肪", value: food.fat, color: Color(red: 0.92, green: 0.45, blue: 0.42))
            }

            Button {
                detailFood = food
            } label: {
                HStack {
                    Text("查看食材与做法")
                        .font(.footnote.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .foregroundStyle(Color(red: 0.86, green: 0.35, blue: 0.28))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .lunchGlass(cornerRadius: 20)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func nutrientTag(_ label: String, value: Int, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text("\(value)g").font(.caption2.weight(.bold)).foregroundStyle(ink)
        }
    }

    // MARK: - 最近定过
    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("最近定过", subtitle: "尽量不连着重复")
            if store.recentNames.isEmpty {
                Text("选好并点「就吃它」，这里会悄悄替你记下 ✨")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.recentNames.prefix(6), id: \.self) { name in
                            Text(name)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(ink.opacity(0.85))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.62), in: Capsule())
                        }
                    }
                }
            }
            HStack(spacing: 18) {
                Button {
                    showingLibrary = true
                } label: {
                    Label("浏览全部 \(store.allFoods.count) 道菜谱", systemImage: "book.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(red: 0.85, green: 0.35, blue: 0.30))
                }
                .buttonStyle(.plain)
                Button {
                    showingMenu = true
                } label: {
                    Label("收藏与自选", systemImage: "heart")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - 确认后的庆祝反馈
    private func celebrationOverlay(_ food: FoodItem) -> some View {
        ZStack {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture { store.dismissConfirmation() }
            VStack(spacing: 12) {
                FoodPhotoView(food: food)
                    .frame(width: 180, height: 180)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 4))
                    .shadow(radius: 14, y: 6)
                Text("就决定是你了！")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                Text(food.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color(red: 0.90, green: 0.38, blue: 0.28))
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                    Text("约 \(food.calories) 千卡  ·  \(food.calorieLevel)")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(red: 0.85, green: 0.36, blue: 0.24))
                Text(food.note)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("好好享用午餐 ☀️") {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        store.dismissConfirmation()
                    }
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 13)
                .background(lunchPrimaryGradient, in: Capsule())
                .padding(.top, 6)
            }
            .padding(28)
            .lunchGlass(cornerRadius: 30)
            .padding(.horizontal, 28)
            .transition(.scale.combined(with: .opacity))
        }
    }

    // MARK: - 全部菜谱浏览
    private var librarySheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 14
                ) {
                    ForEach(store.allFoods) { food in
                        Button { detailFood = food } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                FoodPhotoView(food: food)
                                    .frame(height: 130)
                                    .clipped()
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(food.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(ink)
                                        .lineLimit(1)
                                    HStack(spacing: 4) {
                                        Image(systemName: "flame.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                        Text("\(food.calories) 千卡")
                                            .font(.caption2.weight(.medium))
                                        Text("· ¥\(food.price)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 9)
                            }
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .shadow(color: .black.opacity(0.06), radius: 8, y: 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Color(red: 0.99, green: 0.96, blue: 0.93))
            .navigationTitle("全部菜谱 · \(store.allFoods.count) 道")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { showingLibrary = false }
                }
            }
        }
    }

    // MARK: - 菜谱详情
    private func recipeSheet(_ food: FoodItem) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    FoodPhotoView(food: food)
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("\(food.category.icon) \(food.category.rawValue)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("·  约 ¥\(food.price)  ·  \(food.minutes) 分钟")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(food.name)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(ink)
                        Text(food.note)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    // 热量与营养
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("热量与营养", systemImage: "flame.fill")
                                .font(.headline)
                                .foregroundStyle(ink)
                            Spacer()
                            Text("约 \(food.calories) 千卡")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Color(red: 0.92, green: 0.36, blue: 0.24))
                        }
                        Text("每份估算 · \(food.calorieLevel) · 数值仅供参考")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        nutrientBar("蛋白质", value: food.protein, color: Color(red: 0.24, green: 0.66, blue: 0.48))
                        nutrientBar("碳水", value: food.carbs, color: Color(red: 0.98, green: 0.64, blue: 0.28))
                        nutrientBar("脂肪", value: food.fat, color: Color(red: 0.92, green: 0.45, blue: 0.42))
                    }
                    .padding(16)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                    .shadow(color: .black.opacity(0.05), radius: 10, y: 4)

                    VStack(alignment: .leading, spacing: 10) {
                        Label("主要食材", systemImage: "basket")
                            .font(.headline)
                            .foregroundStyle(ink)
                        FlowTags(tags: food.ingredients)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                    .shadow(color: .black.opacity(0.05), radius: 10, y: 4)

                    VStack(alignment: .leading, spacing: 10) {
                        Label("做法要点", systemImage: "chef.hat")
                            .font(.headline)
                            .foregroundStyle(ink)
                        Text(food.recipe)
                            .font(.subheadline)
                            .foregroundStyle(ink.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                    .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
                }
                .padding(18)
            }
            .background(Color(red: 0.99, green: 0.96, blue: 0.93))
            .navigationTitle("菜谱详情")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { detailFood = nil }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.toggleFavorite(food)
                    } label: {
                        Image(systemName: store.isFavorite(food) ? "heart.fill" : "heart")
                            .foregroundStyle(store.isFavorite(food) ? .pink : .secondary)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    store.select(food)
                    detailFood = nil
                } label: {
                    Text("就选这道 · \(food.calories) 千卡")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .foregroundStyle(.white)
                        .background(lunchPrimaryGradient, in: Capsule())
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.bar)
            }
        }
    }

    private func nutrientBar(_ label: String, value: Int, color: Color) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)
            GeometryReader { geo in
                Capsule()
                    .fill(Color.gray.opacity(0.12))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(color)
                            .frame(width: geo.size.width * min(1, Double(value) / 100))
                    }
            }
            .frame(height: 7)
            Text("\(value) g")
                .font(.caption.weight(.bold))
                .foregroundStyle(ink)
                .frame(width: 42, alignment: .trailing)
        }
    }

    // MARK: - 收藏夹与自选菜单
    private var menuSheet: some View {
        NavigationStack {
            List {
                if !store.favoriteFoods.isEmpty {
                    Section("我收藏的") {
                        ForEach(store.favoriteFoods) { food in
                            HStack(spacing: 10) {
                                FoodPhotoView(food: food)
                                    .frame(width: 52, height: 52)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(food.name).font(.headline)
                                    Text("约 \(food.calories) 千卡 · ¥\(food.price) · \(food.minutes) 分钟")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    store.toggleFavorite(food)
                                } label: {
                                    Image(systemName: "heart.fill").foregroundStyle(.pink)
                                }
                                .buttonStyle(.plain)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { detailFood = food }
                        }
                    }
                }
                Section("我添加的菜") {
                    if store.customFoods.isEmpty {
                        Text("还没有自定义菜品，点右上角添加一道吧")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(store.customFoods) { food in
                            HStack {
                                Text(food.emoji).font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(food.name).font(.headline)
                                    Text("约 \(food.calories) 千卡").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    store.deleteCustomFood(food)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .navigationTitle("我的午餐本")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Label("添加", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { showingMenu = false }
                }
            }
            .sheet(isPresented: $showingAdd) { addFoodSheet }
        }
    }

    // MARK: - 添加自定义菜品
    private var addFoodSheet: some View {
        NavigationStack {
            Form {
                Section("这顿叫什么") {
                    TextField("例如：公司楼下的牛肉粉", text: $newFoodName)
                    HStack(spacing: 8) {
                        ForEach(["🍱", "🍜", "🍲", "🥗", "🍔", "🍣", "🍕", "🥟"], id: \.self) { emoji in
                            Button {
                                newFoodEmoji = emoji
                            } label: {
                                Text(emoji)
                                    .font(.title2)
                                    .frame(width: 36, height: 36)
                                    .background(newFoodEmoji == emoji ? Color.orange.opacity(0.25) : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Section("归类与估算") {
                    Picker("品类", selection: $newFoodCategory) {
                        ForEach(FoodCategory.allCases.filter { $0 != .all }) { category in
                            Text("\(category.icon) \(category.rawValue)").tag(category)
                        }
                    }
                    Stepper("约 ¥\(newFoodPrice)", value: $newFoodPrice, in: 5...200, step: 5)
                    Stepper("约 \(newFoodMinutes) 分钟", value: $newFoodMinutes, in: 1...60, step: 1)
                    Stepper("约 \(newFoodCalories) 千卡", value: $newFoodCalories, in: 100...1500, step: 50)
                }
            }
            .navigationTitle("加一道菜")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { showingAdd = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("加入菜单") {
                        store.addCustomFood(
                            name: newFoodName,
                            emoji: newFoodEmoji,
                            category: newFoodCategory,
                            price: newFoodPrice,
                            minutes: newFoodMinutes,
                            calories: newFoodCalories
                        )
                        newFoodName = ""
                        showingAdd = false
                    }
                    .disabled(newFoodName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .font(.headline)
                }
            }
        }
    }

    // MARK: - 抽选动画
    // 学习要点：先确定最终结果 target，再播放若干「假候选」动画，
    // 最后把 target 赋给 store.currentFood；这样动画再花哨也不会改变随机公平性。
    // intervals 递增（45ms → 235ms）模拟转盘减速，总时长约 1 秒。
    private func startSpin() {
        guard !isSpinning else { return }
        isSpinning = true
        store.confirmedFood = nil
        let target = store.pickRandom()
        let intervals = [45, 50, 55, 62, 72, 85, 105, 135, 175, 235]
        Task { @MainActor in
            for ms in intervals {
                store.currentFood = store.flashCandidate()
                spinTick += 1
                try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
            }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                store.currentFood = target
                isSpinning = false
            }
        }
    }
}

// MARK: - 食材标签流式排版
private struct FlowTags: View {
    let tags: [String]
    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color(red: 0.45, green: 0.30, blue: 0.24))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color(red: 1.0, green: 0.91, blue: 0.83), in: Capsule())
            }
        }
    }
}

// MARK: - 简易流式布局
// 学习要点：遵守 SwiftUI 的 Layout 协议，只需实现两个方法：
// sizeThatFits 负责「算总宽高（遇换行累加行高）」，
// placeSubviews 负责「逐个摆放子视图」，两者共用同一套换行规则。
// 这就是自定义「食材标签自动换行」的底层实现。
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    /// 计算容器所需尺寸：宽度超出可用宽度就换到下一行
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 300
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    /// 按同样的换行规则，给出每个子视图在 bounds 中的具体坐标
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

#Preview {
    ContentView()
}
