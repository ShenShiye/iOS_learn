import SwiftUI

// MARK: - 菜品真实照片（自定义菜品无照片时用 emoji 占位）
//
// 学习要点：
// 1. 把「按图片名取图 / 没图时用渐变 + emoji 兜底」封装成独立小视图，
//    转盘、卡片网格、详情、收藏夹都能复用，避免到处写 if imageName.isEmpty。
// 2. .scaledToFill() 会填满容器，调用方配合 .clipped() 或 .clipShape() 裁掉溢出部分。
struct FoodPhotoView: View {
    let food: FoodItem

    var body: some View {
        if food.imageName.isEmpty {
            ZStack {
                LinearGradient(colors: [Color(red: 1.0, green: 0.88, blue: 0.78),
                                        Color(red: 1.0, green: 0.74, blue: 0.62)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(food.emoji)
                    .font(.system(size: 54))
            }
        } else {
            Image(food.imageName)
                .resizable()
                .scaledToFill()
        }
    }
}
