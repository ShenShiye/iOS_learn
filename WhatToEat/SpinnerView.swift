import SwiftUI

// MARK: - 中央「午餐转盘」：真实菜品照片 + 动态光环 + 热量信息
//
// 学习要点：
// 1. 这是一个「无状态展示组件」：数据全部由 let 属性传入，回调用闭包传出，
//    自己不持有 @State，因此极易复用与预览。
// 2. AngularGradient 做旋转光环，配合 .rotationEffect + .animation(.linear.repeatForever)
//    实现抽选中的持续转动；结束时切回 easeOut 动画平滑停下。
// 3. ZStack 按书写顺序叠层：光环 → 白盘 → 菜品照片 → 收藏心形按钮。
struct SpinnerView: View {
    let food: FoodItem?
    let isSpinning: Bool
    let isFavorite: Bool
    let onFavoriteTap: () -> Void
    let onPhotoTap: () -> Void

    private let ink = Color(red: 0.22, green: 0.15, blue: 0.13)

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                // 旋转渐变光环
                Circle()
                    .stroke(
                        AngularGradient(
                            colors: [Color(red: 1.0, green: 0.45, blue: 0.34),
                                     Color(red: 1.0, green: 0.78, blue: 0.36),
                                     Color(red: 1.0, green: 0.52, blue: 0.68),
                                     Color(red: 1.0, green: 0.45, blue: 0.34)],
                            center: .center
                        ),
                        lineWidth: 7
                    )
                    .frame(width: 248, height: 248)
                    .rotationEffect(.degrees(isSpinning ? 360 : 0))
                    .animation(
                        isSpinning
                            ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                            : .easeOut(duration: 0.4),
                        value: isSpinning
                    )
                    .opacity(isSpinning ? 1 : 0.72)

                // 白色餐盘托底
                Circle()
                    .fill(.white.opacity(0.95))
                    .frame(width: 226, height: 226)
                    .shadow(color: Color(red: 0.95, green: 0.48, blue: 0.30).opacity(0.22),
                            radius: 24, y: 12)

                // 真实食物照片
                if let food {
                    Button(action: onPhotoTap) {
                        FoodPhotoView(food: food)
                            .frame(width: 212, height: 212)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 3))
                            .scaleEffect(isSpinning ? 1.03 : 1.0)
                            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: isSpinning)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看 \(food.name) 的详细菜谱")
                } else {
                    // 空状态：柔化的美食背景 + 友好提示
                    ZStack {
                        Image("huangmenji")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 212, height: 212)
                            .clipShape(Circle())
                            .blur(radius: 3)
                            .opacity(0.35)
                        VStack(spacing: 6) {
                            Text("🍱")
                                .font(.system(size: 52))
                            Text("今天吃什么？")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundStyle(ink)
                        }
                    }
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                }

                if food != nil, !isSpinning {
                    Button(action: onFavoriteTap) {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(isFavorite ? Color(red: 1.0, green: 0.32, blue: 0.48) : .secondary)
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.96), in: Circle())
                            .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    }
                    .accessibilityLabel(isFavorite ? "取消收藏" : "收藏这道菜")
                    .offset(x: 96, y: -96)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(height: 258)

            // 菜名与热量信息
            VStack(spacing: 8) {
                if isSpinning {
                    Text("正在认真纠结…")
                        .font(.headline)
                        .foregroundStyle(ink)
                    Text("40 道真实菜谱里，总有一顿适合今天")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let food {
                    Text(food.name)
                        .font(.system(size: 23, weight: .bold, design: .rounded))
                        .foregroundStyle(ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    HStack(spacing: 8) {
                        HStack(spacing: 4) {
                            Image(systemName: "flame.fill")
                                .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.25))
                            Text("\(food.calories) 千卡")
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(red: 0.86, green: 0.32, blue: 0.22))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(red: 1.0, green: 0.82, blue: 0.72).opacity(0.55), in: Capsule())

                        Text("\(food.category.icon) \(food.category.rawValue) · ¥\(food.price) · \(food.minutes) 分钟")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("轻轻一点，交给好运气")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 62)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: food?.id)
    }
}
