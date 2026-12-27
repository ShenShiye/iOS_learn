import Foundation

// MARK: - 数据源抽象层（协议 + 错误类型）
//
// 学习要点：这是「面向协议编程」的典型用法。
// ContentView 只依赖 WeatherProviding 协议，而不依赖具体类；
// 第一版注入 MockWeatherService，第二版注入 OpenMeteoWeatherService，
// 视图代码零改动，这就是依赖倒置（DIP）带来的可替换性。

// MARK: - 可选城市
struct City: Identifiable, Hashable {
    let id: String
    let name: String
    let region: String
}

// MARK: - 天气数据源协议
// 第一版用 MockWeatherService 实现；第二版只需新增 OpenMeteoWeatherService 实现同一协议，
// 界面代码不必改动
protocol WeatherProviding {
    func weather(for city: City) async throws -> WeatherSnapshot
}

/// 自定义错误类型：遵守 LocalizedError 后，error.localizedDescription 会返回这里写的中文文案
enum WeatherError: LocalizedError {
    case cityUnavailable

    var errorDescription: String? {
        switch self {
        case .cityUnavailable: return "暂时无法获取该城市的天气"
        }
    }
}
