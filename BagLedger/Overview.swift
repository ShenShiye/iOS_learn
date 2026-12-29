import SwiftUI

extension Color {
    static let pine = Color(red: 0.06, green: 0.30, blue: 0.28)
    static let ink = Color(red: 0.06, green: 0.18, blue: 0.17)
    static let honey = Color(red: 1, green: 0.81, blue: 0.50)
    static let paper = Color(red: 0.962, green: 0.963, blue: 0.944)
    static let clay = Color(red: 0.69, green: 0.26, blue: 0.12)
}

extension View {
    func card() -> some View {
        padding(16).background(.white, in: RoundedRectangle(cornerRadius: 20))
    }
    func primaryAction(_ color: Color = .pine) -> some View {
        font(.headline).frame(maxWidth: .infinity, minHeight: 54)
            .background(color, in: RoundedRectangle(cornerRadius: 16))
            .foregroundStyle(color == .pine ? Color.white : Color.ink)
    }
}

struct CaseArt: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.75), lineWidth: 3)
                .frame(width: 32, height: 38).offset(y: -44)
            Capsule().fill(Color.honey).frame(width: 40,height: 7).offset(y: -63)
            ForEach([-23,23], id: \.self) { x in
                Capsule().fill(Color.ink).frame(width: 11,height: 16).offset(x: CGFloat(x), y: 57)
            }
            RoundedRectangle(cornerRadius: 16).fill(Color.clay).frame(width: 78,height: 91).offset(x: 4,y: 10)
            RoundedRectangle(cornerRadius: 16).fill(LinearGradient(colors: [.honey, Color(red: 0.93,green: 0.57,blue: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 73,height: 91).offset(y: 8)
            HStack(spacing: 9) {
                ForEach(0..<4) { _ in Capsule().fill(Color.clay.opacity(0.35)).frame(width: 4,height: 60).shadow(color: .white.opacity(0.8),radius: 0,x: 1,y: 1) }
            }.offset(y: 8)
            RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 21,height: 31)
                .overlay(Image(systemName: "airplane").font(.footnote).foregroundStyle(Color.pine))
                .rotationEffect(.degrees(22)).offset(x: 26,y: -26)
        }
        .rotationEffect(.degrees(11)).frame(width: 100,height: 138).accessibilityHidden(true)
    }
}

struct Overview: View {
    @EnvironmentObject var store: Store
    @Binding var tab: Int
    @Environment(\.dynamicTypeSize) var size
    @State private var newProduct = false
    @State private var resetPractice = false
    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let b = store.book
            let today = b.live.filter { Calendar.current.isDate($0.date, inSameDayAs: timeline.date) }
            let low = b.low
            let map = b.stocks
            if store.onlineBook && store.synced == nil {
                ContentUnavailableView {
                    Label("正在等待共享账本", systemImage: "icloud")
                } description: {
                    Text("尚未获取库存和销售数据，请检查联网和 iCloud 登录状态。")
                } actions: {
                    Button("重新加载") { Task { await store.refresh(manual: true) } }.disabled(store.busy)
                }
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("箱包小账").font(.title.bold())
                            Text(timeline.date, format: .dateTime.month().day().weekday(.wide)).foregroundStyle(Color.pine)
                        }
                        Spacer()
                        Button { if store.demo { resetPractice = true } else { tab = 4 } } label: {
                            Label(store.demo ? "重新练习" : store.status,systemImage: store.demo ? "arrow.clockwise" : store.onlineBook ? "icloud" : "book.closed")
                                .font(.subheadline.weight(.medium)).padding(10).background(.white,in: Capsule())
                        }
                        .confirmationDialog("清空练习记录并恢复示例商品？", isPresented:$resetPractice, titleVisibility:.visible) {
                            Button("重新练习") { store.restartPractice() }
                            Button("取消",role:.cancel) {}
                        }
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("今日净销售额").foregroundStyle(.white.opacity(0.85))
                                Text(money(today.reduce(0) { $0 + $1.net }))
                                    .font(.system(size: 40,weight: .bold,design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
                                    .accessibilityLabel("今日净销售额 \(money(today.reduce(0) { $0 + $1.net }))")
                            }
                            Spacer(minLength: 0)
                            if !size.isAccessibilitySize { CaseArt().scaleEffect(0.83).frame(height: 104) }
                        }
                        Divider().overlay(.white.opacity(0.23))
                        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                        layout {
                            metric("净售出", "\(today.filter { [.sale,.refund].contains($0.kind) }.reduce(0) { $0 - $1.delta }) 件")
                            metric("今日毛利", money(today.reduce(0) { $0 + $1.profit }))
                            metric("总库存", "\(map.values.reduce(0) { $0 + $1.units }) 件")
                        }
                    }
                    .foregroundStyle(.white).padding(20)
                    .background(LinearGradient(colors: [.pine,Color(red:0.07,green:0.23,blue:0.23)],startPoint:.topLeading,endPoint:.bottomTrailing),in: RoundedRectangle(cornerRadius: 24))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12),count:size.isAccessibilitySize ? 1 : 2), spacing: 12) {
                        NavigationLink { Products(action: .sale) } label: { Label("卖货",systemImage:"bag.fill").primaryAction(.honey) }
                        NavigationLink { Products(action: .purchase) } label: { Label("进货",systemImage:"shippingbox.fill").primaryAction() }
                        NavigationLink { History(returns: true) } label: { Label("顾客退货",systemImage:"arrow.uturn.backward").primaryAction(.white) }
                        NavigationLink { Products(action: .count) } label: { Label("盘点",systemImage:"checklist").primaryAction(.white) }
                    }
                    if b.products.isEmpty && store.canWrite {
                        VStack(alignment: .leading,spacing: 14) {
                            Text("先录入第一款箱包").font(.title3.bold())
                            Text("同一款有不同颜色或尺寸？每种规格单独录入，卖货时就能看清还剩几件。").foregroundStyle(Color.ink.opacity(0.78))
                            Button { newProduct = true } label: { Label("新增商品",systemImage:"plus").primaryAction() }
                            if !store.onlineBook {
                                Button { store.toggleDemo() } label: {
                                    Label("进入演示账本", systemImage:"play.circle.fill").primaryAction(.honey)
                                }
                            }
                        }.card()
                    }
                    if !low.isEmpty {
                        VStack(spacing: 14) {
                            NavigationLink { Products(filter: "需补货") } label: {
                                heading("待补货 · \(low.count)","查看全部")
                            }
                            ForEach(low.prefix(3)) { p in
                                NavigationLink { Detail(id: p.id) } label: { ProductRow(p: p, units: map[p.id]?.units ?? 0) }
                            }
                        }.card()
                    }
                    if !b.entries.isEmpty {
                        VStack(spacing: 16) {
                            Button { tab = 2 } label: { heading("最近流水","全部流水") }
                            ForEach(b.entries.prefix(4)) { entry in
                                NavigationLink { Receipt(id: entry.id) } label: { EntryRow(e: entry) }
                            }
                        }.card()
                    }
                }.padding(18)
            }
            .background(Color.paper.ignoresSafeArea())
            .foregroundStyle(Color.ink)
            .refreshable { await store.refresh(manual:true) }
            .sheet(isPresented: $newProduct) { ProductForm() }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
    }
    func metric(_ s: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s).font(.subheadline).opacity(0.8)
            Text(value).font(.headline).monospacedDigit().minimumScaleFactor(0.65)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    func heading(_ s: String, _ action: String) -> some View {
        HStack {
            Text(s).font(.title3.bold()).foregroundStyle(Color.ink)
            Spacer()
            Text(action).font(.subheadline).foregroundStyle(Color.pine)
            Image(systemName:"chevron.right").font(.caption).foregroundStyle(Color.pine)
        }
    }
}
