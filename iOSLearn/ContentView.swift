import SwiftUI

// MARK: - 天气 App 主界面
//
// 学习要点（SwiftUI 状态驱动）：
// 1. @State 存放界面私有状态；修改 @State 后 SwiftUI 会重新计算 body 并局部刷新。
// 2. .task(id:) 在视图出现时启动异步任务，id 变化时自动取消旧任务并重启，
//    这是替代「在 onAppear 里手写防抖」的推荐做法，也不会阻塞主线程。
// 3. 条件分支（if let snapshot / isLoading / else）把「有数据 / 加载中 / 出错」三种状态拆清楚。
// 4. GeometryReader 用于按父容器实际宽度计算温度条的位置与长度。
struct ContentView: View {
    // @State：由 SwiftUI 管理的界面状态，改变时界面自动刷新
    @State private var selectedCity: City = .beijing
    @State private var snapshot: WeatherSnapshot?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showingCityPicker = false

    // 协议类型 any WeatherProviding：第二版换成真实 API 只需改这一行
    private let service: any WeatherProviding = MockWeatherService()

    var body: some View {
        ZStack {
            background
            ScrollView {
                VStack(spacing: 22) {
                    if let snapshot {
                        currentWeatherView(snapshot)
                        detailCards(snapshot)
                        hourlyView(snapshot)
                        dailyView(snapshot)
                    } else if isLoading {
                        ProgressView("加载天气中…")
                            .tint(.white)
                            .foregroundStyle(.white)
                            .padding(.top, 120)
                    } else {
                        errorView
                    }
                    footnote
                }
                .padding(.horizontal, 20)
                .padding(.top, 28)
                .padding(.bottom, 36)
            }
        }
        // 选中城市变化时自动重新加载；task 会在城市再次变化时取消旧任务
        .task(id: selectedCity) {
            await loadWeather()
        }
        .sheet(isPresented: $showingCityPicker) {
            cityPicker
        }
    }

    // MARK: - 背景渐变（随天气与昼夜变化）
    // 学习要点：.animation(_:value:) 只在 value 变化时触发动画，
    // 比直接写 .animation(.easeInOut) 更可控，不会让无关的状态刷新也带动画。
    private var background: some View {
        let colors = snapshot?.condition.backgroundColors(isDay: snapshot?.isDay ?? true)
            ?? [Color(red: 0.12, green: 0.42, blue: 0.85), Color(red: 0.38, green: 0.70, blue: 0.98)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.5), value: snapshot?.weatherCode)
    }

    // MARK: - 顶部当前天气
    private func currentWeatherView(_ data: WeatherSnapshot) -> some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(data.cityName)
                        .font(.system(size: 32, weight: .semibold))
                    Text(data.condition.description)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button {
                    showingCityPicker = true
                } label: {
                    Label("切换城市", systemImage: "location.magnifyingglass")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.18), in: Capsule())
                        .foregroundStyle(.white)
                }
                .accessibilityLabel("切换城市")
            }

            Image(systemName: data.condition.symbolName(isDay: data.isDay))
                .font(.system(size: 68))
                .symbolRenderingMode(.multicolor)
                .padding(.top, 24)

            Text("\(Int(data.temperature.rounded()))°")
                .font(.system(size: 88, weight: .thin))

            if let today = data.daily.first {
                Text("最高 \(Int(today.maxTemperature.rounded()))°  最低 \(Int(today.minTemperature.rounded()))°")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 8)
    }

    // MARK: - 体感 / 湿度 / 风速 / 天气代码
    // 学习要点：把要展示的数据先整理成 [(标题, 值)] 元组数组，
    // ForEach(items, id: \.0) 用标题作为唯一标识，避免在视图里重复堆四段几乎一样的代码。
    private func detailCards(_ data: WeatherSnapshot) -> some View {
        let items: [(String, String)] = [
            ("体感温度", "\(Int(data.apparentTemperature.rounded()))°"),
            ("相对湿度", "\(data.humidity)%"),
            ("风速", "\(Int(data.windSpeed.rounded())) km/h"),
            ("天气代码", "\(data.weatherCode)"),
        ]
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(items, id: \.0) { title, value in
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                    Text(value)
                        .font(.title3.weight(.semibold))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glassCard()
            }
        }
    }

    // MARK: - 逐小时预报（横向滚动）
    private func hourlyView(_ data: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("逐小时预报", systemImage: "clock")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(data.hourly) { hour in
                        VStack(spacing: 10) {
                            Text(hour.hourLabel)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                            Image(systemName: hour.condition.symbolName(isDay: hour.isDay))
                                .font(.title2)
                                .symbolRenderingMode(.multicolor)
                                .frame(height: 28)
                            Text("\(Int(hour.temperature.rounded()))°")
                                .font(.headline)
                        }
                        .frame(width: 58)
                        .padding(.vertical, 12)
                        .glassCard()
                    }
                }
            }
        }
    }

    // MARK: - 未来 5 天预报
    // 学习要点：先算出 5 天里的全局最低/最高温，再把每天的区间归一化到 0...1，
    // 这样温度条在同一把尺子上才有可比性；enumerated() 同时拿到下标用于判断「今天」。
    private func dailyView(_ data: WeatherSnapshot) -> some View {
        let globalMin = data.daily.map(\.minTemperature).min() ?? 0
        let globalMax = data.daily.map(\.maxTemperature).max() ?? 1
        let span = max(globalMax - globalMin, 1)

        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("未来 5 天", systemImage: "calendar")
            VStack(spacing: 0) {
                ForEach(Array(data.daily.enumerated()), id: \.element.id) { index, day in
                    HStack(spacing: 12) {
                        Text(index == 0 ? "今天" : day.dayLabel)
                            .font(.subheadline.weight(.medium))
                            .frame(width: 52, alignment: .leading)
                        Image(systemName: day.condition.symbolName)
                            .font(.title3)
                            .symbolRenderingMode(.multicolor)
                            .frame(width: 28)
                        Text("\(Int(day.minTemperature.rounded()))°")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 34, alignment: .trailing)
                        // 温度范围条：按 5 天整体最低/最高温归一化计算起点与长度
                        GeometryReader { geo in
                            let start = (day.minTemperature - globalMin) / span
                            let length = (day.maxTemperature - day.minTemperature) / span
                            Capsule()
                                .fill(LinearGradient(colors: [.cyan, .yellow, .orange],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(geo.size.width * length, 12), height: 6)
                                .offset(x: geo.size.width * start)
                        }
                        .frame(height: 6)
                        Text("\(Int(day.maxTemperature.rounded()))°")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 34, alignment: .trailing)
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    if index < data.daily.count - 1 {
                        Divider().background(.white.opacity(0.15))
                    }
                }
            }
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        }
        .foregroundStyle(.white)
    }

    private func sectionTitle(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.8))
    }

    private var errorView: some View {
        VStack(spacing: 12) {
            Image(systemName: "cloud.sun.slash")
                .font(.system(size: 48))
            Text(errorMessage ?? "暂无天气数据")
                .font(.subheadline)
            Button("重试") { Task { await loadWeather() } }
                .buttonStyle(.borderedProminent)
                .tint(.white)
        }
        .foregroundStyle(.white)
        .padding(.top, 120)
    }

    private var footnote: some View {
        Text("模拟数据 · 第一版")
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.6))
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
    }

    // MARK: - 城市选择弹窗
    private var cityPicker: some View {
        NavigationStack {
            List {
                ForEach([City.beijing, .shanghai, .guangzhou, .chengdu]) { city in
                    Button {
                        selectedCity = city
                        showingCityPicker = false
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(city.name).font(.headline)
                                Text(city.region).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if city.id == selectedCity.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.blue)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("选择城市")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { showingCityPicker = false }
                }
            }
        }
    }

    // MARK: - 加载数据
    // 学习要点：do / try / await / catch 是 Swift 并发错误处理的标准写法；
    // 无论成功或失败都要把 isLoading 置回 false，否则界面会一直转圈。
    private func loadWeather() async {
        isLoading = true
        errorMessage = nil
        do {
            snapshot = try await service.weather(for: selectedCity)
        } catch {
            errorMessage = error.localizedDescription
            snapshot = nil
        }
        isLoading = false
    }
}

// MARK: - 通用毛玻璃卡片样式
// 学习要点：给 View 写 extension 并返回 some View，就能像内置修饰符一样链式调用 .glassCard()，
// 把重复的「半透明背景 + 描边」收敛到一处。
extension View {
    func glassCard() -> some View {
        self
            .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }
}

#Preview {
    ContentView()
}
