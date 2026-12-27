import Foundation

// MARK: - 预设城市列表
// 学习要点：在 extension 里定义 static let 常量，调用时可以直接写 City.beijing，简洁且类型安全。
extension City {
    static let beijing = City(id: "beijing", name: "北京", region: "华北")
    static let shanghai = City(id: "shanghai", name: "上海", region: "华东")
    static let guangzhou = City(id: "guangzhou", name: "广州", region: "华南")
    static let chengdu = City(id: "chengdu", name: "成都", region: "西南")
}

/// 第一版的模拟数据源：覆盖晴、多云、雨、夜间四种状态，用来演示界面与交互
/// 实现 WeatherProviding 协议，第二版替换成 OpenMeteoWeatherService 时界面无需改动
struct MockWeatherService: WeatherProviding {

    private struct Preset {
        let city: City
        let temperature: Double
        let apparentTemperature: Double
        let humidity: Int
        let windSpeed: Double
        let weatherCode: Int
        let isDay: Bool
        let hourlyCodes: [Int]
        let dailyCodes: [Int]
    }

    private let presets: [Preset] = [
        Preset(city: .beijing, temperature: 4, apparentTemperature: 1, humidity: 32, windSpeed: 12,
               weatherCode: 0, isDay: true,
               hourlyCodes: [0, 0, 1, 1, 2, 2, 1, 0, 0, 0, 1, 2],
               dailyCodes: [0, 2, 3, 1, 0]),
        Preset(city: .shanghai, temperature: 11, apparentTemperature: 9, humidity: 58, windSpeed: 16,
               weatherCode: 2, isDay: true,
               hourlyCodes: [2, 2, 2, 3, 3, 2, 2, 1, 1, 2, 3, 3],
               dailyCodes: [2, 3, 51, 2, 1]),
        Preset(city: .guangzhou, temperature: 19, apparentTemperature: 18, humidity: 84, windSpeed: 9,
               weatherCode: 61, isDay: true,
               hourlyCodes: [61, 61, 51, 51, 2, 2, 3, 61, 61, 65, 61, 51],
               dailyCodes: [61, 65, 51, 2, 1]),
        Preset(city: .chengdu, temperature: 8, apparentTemperature: 6, humidity: 72, windSpeed: 6,
               weatherCode: 0, isDay: false,
               hourlyCodes: [0, 0, 1, 2, 2, 3, 3, 2, 1, 0, 0, 0],
               dailyCodes: [0, 2, 3, 51, 2]),
    ]

    /// async throws：模拟真实网络请求的函数签名，
    /// 这样第二版把函数体换成 URLSession 请求时，调用方 await 写法完全不用改
    func weather(for city: City) async throws -> WeatherSnapshot {
        guard let preset = presets.first(where: { $0.city.id == city.id }) else {
            throw WeatherError.cityUnavailable
        }
        return WeatherSnapshot(
            cityName: preset.city.name,
            temperature: preset.temperature,
            apparentTemperature: preset.apparentTemperature,
            humidity: preset.humidity,
            windSpeed: preset.windSpeed,
            weatherCode: preset.weatherCode,
            isDay: preset.isDay,
            hourly: makeHourly(base: preset.temperature, codes: preset.hourlyCodes),
            daily: makeDaily(base: preset.temperature, codes: preset.dailyCodes)
        )
    }

    /// 以当前整点为起点生成未来 12 小时的模拟数据，日期始终是最新的
    private func makeHourly(base: Double, codes: [Int]) -> [HourlyForecast] {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day, .hour], from: Date())
        let start = calendar.date(from: components) ?? Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"

        return (0..<12).map { index in
            let date = calendar.date(byAdding: .hour, value: index, to: start) ?? start
            // 用正弦波 + 缓慢线性升温造出有起伏、又不失真的小时温度曲线
            let wave = sin(Double(index) * 0.65) * 2.0 + Double(index) * 0.12
            return HourlyForecast(
                time: formatter.string(from: date),
                temperature: (base + wave).rounded(),
                weatherCode: codes[index % codes.count]
            )
        }
    }

    /// 生成今天起未来 5 天的模拟数据
    private func makeDaily(base: Double, codes: [Int]) -> [DailyForecast] {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        return (0..<5).map { index in
            let date = calendar.date(byAdding: .day, value: index, to: Date()) ?? Date()
            let high = base + 3.0 - Double(index % 2) * 1.5
            let low = base - 5.0 - Double(index % 3)
            return DailyForecast(
                date: formatter.string(from: date),
                weatherCode: codes[index % codes.count],
                maxTemperature: high.rounded(),
                minTemperature: low.rounded()
            )
        }
    }
}
