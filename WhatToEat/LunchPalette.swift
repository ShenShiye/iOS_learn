import SwiftUI

// MARK: - 视觉主题：背景、玻璃材质与渐变
//
// 学习要点：
// 1. `#available(iOS 26.0, *)` 是 Swift 的版本条件编译，
//    新系统用 Liquid Glass（液态玻璃），旧系统自动降级为 ultraThinMaterial 毛玻璃。
// 2. ViewModifier 把一组修饰符打包复用，再extension View 暴露成 .lunchGlass()，
//    这是 SwiftUI 里组织通用样式的标准方式。

// MARK: - 随心情变化的柔和环境背景
struct AmbientBackground: View {
    let mood: LunchMood

    private var colors: [Color] {
        switch mood {
        case .any:
            return [Color(red: 1.00, green: 0.97, blue: 0.93),
                    Color(red: 1.00, green: 0.88, blue: 0.79),
                    Color(red: 0.99, green: 0.79, blue: 0.71)]
        case .light:
            return [Color(red: 0.96, green: 0.99, blue: 0.95),
                    Color(red: 0.85, green: 0.96, blue: 0.88),
                    Color(red: 0.76, green: 0.91, blue: 0.83)]
        case .filling:
            return [Color(red: 1.00, green: 0.96, blue: 0.89),
                    Color(red: 1.00, green: 0.84, blue: 0.66),
                    Color(red: 0.98, green: 0.70, blue: 0.55)]
        case .quick:
            return [Color(red: 0.94, green: 0.98, blue: 1.00),
                    Color(red: 0.82, green: 0.93, blue: 0.99),
                    Color(red: 0.74, green: 0.88, blue: 0.97)]
        case .treat:
            return [Color(red: 0.99, green: 0.96, blue: 1.00),
                    Color(red: 0.96, green: 0.84, blue: 0.94),
                    Color(red: 0.93, green: 0.75, blue: 0.88)]
        case .budget:
            return [Color(red: 1.00, green: 0.99, blue: 0.92),
                    Color(red: 0.99, green: 0.94, blue: 0.75),
                    Color(red: 0.97, green: 0.85, blue: 0.66)]
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            // 两团柔光制造层次感
            Circle()
                .fill(Color.white.opacity(0.45))
                .frame(width: 300, height: 300)
                .blur(radius: 70)
                .offset(x: 140, y: -280)
            Circle()
                .fill(Color(red: 1.0, green: 0.62, blue: 0.45).opacity(0.18))
                .frame(width: 260, height: 260)
                .blur(radius: 80)
                .offset(x: -150, y: 300)
        }
        // ignoresSafeArea 让渐变铺满刘海与底部安全区
        .ignoresSafeArea()
        // 切换心情时背景色平滑过渡，而不是硬切
        .animation(.easeInOut(duration: 0.6), value: mood)
    }
}

// MARK: - 玻璃质感容器（iOS 26+ 使用 Liquid Glass，旧系统降级毛玻璃）
// 学习要点：ViewModifier 的 body(content:) 接收被修饰的视图，
// 返回加工后的 some View，实现「样式复用」。
struct LunchGlass: ViewModifier {
    var cornerRadius: CGFloat = 24
    var tintOpacity: Double = 0.55

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius))
        } else {
            content
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(.white.opacity(0.7), lineWidth: 1)
                )
                .shadow(color: Color(red: 0.55, green: 0.32, blue: 0.22).opacity(0.08),
                        radius: 14, y: 8)
        }
    }
}

extension View {
    func lunchGlass(cornerRadius: CGFloat = 24, tintOpacity: Double = 0.55) -> some View {
        modifier(LunchGlass(cornerRadius: cornerRadius, tintOpacity: tintOpacity))
    }
}

// MARK: - 主按钮渐变
let lunchPrimaryGradient = LinearGradient(
    colors: [Color(red: 1.00, green: 0.46, blue: 0.34),
             Color(red: 1.00, green: 0.62, blue: 0.40)],
    startPoint: .leading,
    endPoint: .trailing
)
