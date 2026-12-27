import Foundation

// MARK: - 天气 App 数据模型层
//
// 学习要点：
// 1. 这一层只导入 Foundation，不依赖 SwiftUI，保证「数据」与「界面」解耦。
// 2. 全部模型遵守 Codable，既能从 JSON 自动解码，也方便日后本地缓存。
// 3. 枚举的原始值刻意对齐 Open-Meteo 的 WMO 天气代码，
//    因此第二版接入真实 API 时，界面、模型都不用重写，只需换数据源。

// MARK: - 天气状况（WMO 天气代码）
enum WeatherCondition: Int, Codable {
    case clearSky = 0          // 晴
    case mainlyClear = 1       // 大部晴朗
    case partlyCloudy = 2      // 局部多云
    case overcast = 3          // 阴
    case fog = 45              // 雾
    case drizzle = 51          // 毛毛雨
    case rain = 61             // 小雨
    case heavyRain = 65        // 大雨
    case snow = 71             // 小雪
    case thunderstorm = 95     // 雷阵雨

    /// 把任意 WMO 代码归到最接近的枚举值，方便后续直接解析 API 数据
    /// 学习要点：Swift _enum 原始值初始化器只接受已定义的 case，
    /// 这里自定义 init(wmoCode:) 做「区间归并」，例如 61...67 都算雨，未知值给默认多云。
    init(wmoCode code: Int) {
        switch code {
        case 0: self = .clearSky
        case 1: self = .mainlyClear
        case 2: self = .partlyCloudy
        case 3: self = .overcast
        case 45, 48: self = .fog
        case 51...57: self = .drizzle
        case 61...67, 80...82: self = code >= 65 || code >= 81 ? .heavyRain : .rain
        case 71...77, 85...86: self = .snow
        case 95...99: self = .thunderstorm
        default: self = .partlyCloudy
        }
    }

    var description: String {
        switch self {
        case .clearSky: return "晴朗"
        case .mainlyClear: return "大部晴朗"
        case .partlyCloudy: return "局部多云"
        case .overcast: return "阴天"
        case .fog: return "有雾"
        case .drizzle: return "毛毛雨"
        case .rain: return "小雨"
        case .heavyRain: return "大雨"
        case .snow: return "小雪"
        case .thunderstorm: return "雷阵雨"
        }
    }
}

// MARK: - 逐小时预报
// 学习要点：Identifiable 让 ForEach(data.hourly) 不需要手动指定 id；
// 这里把 time 字符串当作 id，因为同一城市的每小时时间点一定唯一。
struct HourlyForecast: Identifiable, Codable {
    var id: String { time }
    /// Open-Meteo 格式："2026-12-27T14:00"
    let time: String
    let temperature: Double
    let weatherCode: Int

    var condition: WeatherCondition { WeatherCondition(wmoCode: weatherCode) }

    /// 从 "2026-12-27T14:00" 中取 "14:00"
    /// 学习要点：split(separator:) 返回 Substring 数组，取最后一段再 prefix(5) 截取小时分钟。
    var hourLabel: String {
        guard let hour = time.split(separator: "T").last?.prefix(5) else { return time }
        return String(hour)
    }

    /// 6:00–18:00 视为白天，仅用于图标显示；第二版可改用 API 返回的 is_day 字段
    var isDay: Bool {
        guard let hour = Int(hourLabel.prefix(2)) else { return true }
        return (6..<18).contains(hour)
    }
}

// MARK: - 未来几天预报
struct DailyForecast: Identifiable, Codable {
    var id: String { date }
    /// Open-Meteo 格式："2026-12-27"
    let date: String
    let weatherCode: Int
    let maxTemperature: Double
    let minTemperature: Double

    var condition: WeatherCondition { WeatherCondition(wmoCode: weatherCode) }

    /// 把 "2026-12-27" 转成 "12月27日" 或 "今天"
    var dayLabel: String {
        let parts = date.split(separator: "-")
        guard parts.count == 3 else { return date }
        return "\(parts[1])/\(parts[2])"
    }
}

// MARK: - 一次完整的天气快照
// 命名与 Open-Meteo 的 current / hourly / daily 字段对齐
// 学习要点：把「当前天气 + 逐小时 + 未来几天」打包成一个不可变 struct，
// 视图只需接收一个 WeatherSnapshot，就能一次性渲染整屏，避免散落的多个 @State。
struct WeatherSnapshot: Codable {
    let cityName: String
    let temperature: Double
    let apparentTemperature: Double
    let humidity: Int
    let windSpeed: Double
    let weatherCode: Int
    let isDay: Bool
    let hourly: [HourlyForecast]
    let daily: [DailyForecast]

    var condition: WeatherCondition { WeatherCondition(wmoCode: weatherCode) }
}
