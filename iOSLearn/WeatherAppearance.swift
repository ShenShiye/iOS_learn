import SwiftUI

// MARK: - 天气状况对应的图标与背景
// 把视觉映射单独放一个文件，模型保持纯数据
//
// 学习要点：
// 1. 用 extension 给已有 enum 增加「视图相关」能力，不污染 WeatherModel.swift。
// 2. 重载同名方法 symbolName(isDay:) 与 symbolName，Swift 会根据参数个数自动选择。
// 3. 所有 SF Symbol 名称都来自系统内置符号表，无需额外图片资源。
extension WeatherCondition {
    /// 白天图标
    var symbolName: String {
        switch self {
        case .clearSky: return "sun.max.fill"
        case .mainlyClear: return "sun.min.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .overcast: return "cloud.fill"
        case .fog: return "cloud.fog.fill"
        case .drizzle: return "cloud.drizzle.fill"
        case .rain: return "cloud.rain.fill"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .snow: return "cloud.snow.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        }
    }

    /// 结合昼夜返回图标：夜间晴空显示月亮，夜间多云显示云+月亮
    func symbolName(isDay: Bool) -> String {
        if !isDay {
            switch self {
            case .clearSky, .mainlyClear: return "moon.stars.fill"
            case .partlyCloudy: return "cloud.moon.fill"
            default: break
            }
        }
        return symbolName
    }

    /// 白天背景渐变
    var backgroundColors: [Color] {
        switch self {
        case .clearSky, .mainlyClear:
            return [Color(red: 0.12, green: 0.42, blue: 0.85), Color(red: 0.38, green: 0.70, blue: 0.98)]
        case .partlyCloudy:
            return [Color(red: 0.19, green: 0.43, blue: 0.72), Color(red: 0.55, green: 0.74, blue: 0.92)]
        case .overcast, .fog:
            return [Color(red: 0.30, green: 0.37, blue: 0.46), Color(red: 0.55, green: 0.62, blue: 0.70)]
        case .drizzle, .rain, .heavyRain:
            return [Color(red: 0.13, green: 0.22, blue: 0.36), Color(red: 0.29, green: 0.42, blue: 0.56)]
        case .snow:
            return [Color(red: 0.36, green: 0.48, blue: 0.64), Color(red: 0.72, green: 0.82, blue: 0.92)]
        case .thunderstorm:
            return [Color(red: 0.10, green: 0.13, blue: 0.24), Color(red: 0.24, green: 0.29, blue: 0.44)]
        }
    }

    /// 结合昼夜返回背景渐变
    func backgroundColors(isDay: Bool) -> [Color] {
        if !isDay && (self == .clearSky || self == .mainlyClear) {
            return [Color(red: 0.05, green: 0.08, blue: 0.22), Color(red: 0.16, green: 0.22, blue: 0.44)]
        }
        return backgroundColors
    }
}
