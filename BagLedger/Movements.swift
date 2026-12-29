import SwiftUI
import Charts

struct MovementForm: View {
    let p: Product
    let kind: Kind
    var sale: Entry?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var version: UUID?
    @State private var quantity = "1"
    @State private var price = ""
    @State private var note = ""
    @State private var confirm = false
    @State private var saving = false
    var body: some View {
        let stock = store.book.stock(p)
        let n = Int(quantity).flatMap { (0...99999).contains($0) ? $0 : nil }
        let cost = price.cents
        let total = (n ?? 0) * (cost ?? 0)
        let after = kind == .count ? n ?? 0 : stock.units + (kind == .sale ? -1 : 1) * (n ?? 0)
        let maxReturn = sale.map { store.book.remaining($0) } ?? 99999
        let lower = kind == .count ? 0 : 1
        let upper = kind == .sale ? stock.units : kind == .count ? 99999 : min(maxReturn,99999 - stock.units)
        let issue = validation(n, price:cost, stock:stock.units, after:after, maxReturn:maxReturn)
        let valid = issue == nil
        NavigationStack {
            Form {
                Section { ProductRow(p:p,units:stock.units) }
                Section {
                    if let sale { LabeledContent("可退数量",value:"\(store.book.remaining(sale)) 件") }
                    HStack {
                        Text(kind == .count ? "实有数量" : "数量")
                        Spacer()
                        Button { quantity = String(max(lower,(n ?? lower) - 1)) } label: {
                            Image(systemName:"minus.circle.fill").font(.title).frame(width:44,height:44)
                        }.buttonStyle(.plain).disabled((n ?? lower) <= lower).accessibilityLabel("减少一件")
                        NumberEntry(label:kind == .count ? "实有数量" : "数量", value:$quantity, centered:true)
                            .frame(width:78,height:44).background(Color.paper,in:RoundedRectangle(cornerRadius:10))
                        Button { quantity = String(min(upper,(n ?? 0) + 1)) } label: {
                            Image(systemName:"plus.circle.fill").font(.title).frame(width:44,height:44)
                        }.buttonStyle(.plain).disabled((n ?? 0) >= upper).accessibilityLabel("增加一件")
                    }
                    if kind != .count {
                        LabeledContent(kind == .refund ? "原单单价（元）" : "实际单价（元）") {
                            if kind == .refund { Text(price) }
                            else { NumberEntry(label:"实际单价", value:$price, decimal:true) }
                        }
                        LabeledContent(kind == .sale ? "应收" : kind == .refund ? "应退" : "应付") {
                            Text(cost == nil || n == nil ? "—" : money(total)).font(.title2.bold()).foregroundStyle(Color.pine)
                        }
                    }
                    LabeledContent("记账后库存",value:n == nil || !(0...99999).contains(after) ? "—" : "\(after) 件")
                    if kind == .sale, cost != nil, let n, n > 0, n <= stock.units, total < stock.cost(of:n) {
                        Text("这笔售价低于成本，预计亏损 \(money(stock.cost(of:n) - total))。").foregroundStyle(Color.clay)
                    }
                }
                Section {
                    LabeledContent("经手人", value:store.operatorName)
                    TextField(kind == .count ? "盘点原因（必填）" : "备注，如付款方式或供货商",text:$note,axis:.vertical)
                }
                if let issue { Label(issue,systemImage:"info.circle").foregroundStyle(Color.clay) }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(kind.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() }.disabled(saving) } }
            .safeAreaInset(edge:.bottom) {
                Button { confirm = true } label: {
                    Text(saving ? "保存中…" : "确认\(kind.rawValue)" + (kind == .count || !valid ? "" : "  \(money(total))")).primaryAction()
                }.disabled(!valid || !store.canWrite || saving).opacity(valid && store.canWrite ? 1 : 0.45).padding()
            }
            .onAppear {
                guard version == nil else { return }
                version = store.revision
                price = amount(sale?.price ?? (kind == .sale ? p.price : p.buy))
                if kind == .count { quantity = String(stock.units) }
            }
            .confirmationDialog("\(p.label)\n\(kind.rawValue) \(quantity) 件  \(kind == .count ? "" : money(total))\n库存 \(stock.units) → \(after) 件",isPresented:$confirm,titleVisibility:.visible) {
                Button("确认记账") {
                    guard let n, let cost else { return }
                    saving = true
                    Task {
                        let ok = await store.change(expected:version) {
                            try $0.post(kind,p,quantity:n,price:cost,staff:store.operatorName,note:note,sale:sale)
                        }
                        saving = false
                        if ok { dismiss() }
                    }
                }
                Button("再看一下",role:.cancel) {}
            }.errors(store)
        }.interactiveDismissDisabled(saving)
    }

    private func validation(_ units: Int?, price: Int?, stock: Int, after: Int, maxReturn: Int) -> String? {
        guard let units else { return "数量请填 0 至 99999 的整数。" }
        if kind != .count && units == 0 { return "数量至少为 1 件。" }
        if after < 0 { return "库存只有 \(stock) 件，请减少销售数量。" }
        if units > maxReturn { return "原单还可退 \(maxReturn) 件。" }
        if after > 99999 { return "该规格的库存不能超过 99999 件。" }
        if price == nil { return "单价最多 6 位整数、2 位小数。" }
        if kind == .count {
            if after == stock { return "账面库存与实有数量相同，无需调整。" }
            if note.clean.isEmpty { return "请填写盘点原因。" }
        }
        return nil
    }
}

struct EntryRow: View {
    let e: Entry
    var body: some View {
        HStack(spacing:10) {
            VStack {
                Image(systemName:e.kind.icon)
                Text(e.kind.rawValue).font(.caption.bold())
            }.foregroundStyle(e.kind == .sale ? Color.pine : Color.clay)
            VStack(alignment:.leading,spacing:4) {
                Text(e.label).font(.subheadline.weight(.medium)).lineLimit(2).foregroundStyle(Color.ink)
                Text("\(e.date.formatted(.dateTime.month().day().hour().minute())) · \(e.staff)").font(.caption).foregroundStyle(Color.secondary)
            }
            Spacer(minLength:0)
            VStack(alignment:.trailing,spacing:4) {
                Text(e.voidBy != nil ? "已撤销" : e.kind == .count ? "调整" : money(e.cash)).font(.headline)
                Text((e.delta > 0 ? "+" : "") + "\(e.delta) 件").font(.caption).foregroundStyle(Color.secondary)
            }.layoutPriority(1)
        }.opacity(e.voidBy == nil ? 1 : 0.55).multilineTextAlignment(.leading)
    }
}

struct History: View {
    @EnvironmentObject var store: Store
    var returns = false
    @State private var query = ""
    @State private var kind = "全部"
    @State private var singleDay = false
    @State private var date = Date()
    var body: some View {
        let b = store.book
        let returned = returns ? b.entries.reduce(into: [UUID:Int]()) { map, e in
            if e.voidBy == nil, let sale = e.original { map[sale,default:0] += e.delta }
        } : [:]
        let list = b.entries.filter { e in
            (!returns || (e.kind == .sale && e.voidBy == nil && -e.delta > (returned[e.id] ?? 0))) &&
            (!singleDay || Calendar.current.isDate(e.date, inSameDayAs:date)) &&
            (kind == "全部" || e.kind.rawValue == kind) &&
            (query.isEmpty || "\(e.label) \(e.staff) \(e.note)".localizedCaseInsensitiveContains(query))
        }
        List {
            Section {
                if !returns {
                    Picker("类别",selection:$kind) {
                        ForEach(["全部"] + Kind.allCases.map(\.rawValue),id:\.self) { Text($0) }
                    }.pickerStyle(.segmented)
                }
                Toggle("按日期查找",isOn:$singleDay)
                if singleDay { DatePicker("日期",selection:$date,displayedComponents:.date) }
            }
            Section(returns ? "选原销售单，按原单价退货" : "共 \(list.count) 笔") {
                if list.isEmpty { ContentUnavailableView(returns ? "没有可退的销售单" : "暂无流水",systemImage:"list.clipboard") }
                ForEach(list) { e in
                    NavigationLink { Receipt(id:e.id) } label: { EntryRow(e:e) }
                }
            }
        }.navigationTitle(returns ? "顾客退货" : "流水")
        .searchable(text:$query,prompt:"款号、品名、经手人或备注")
        .refreshable { await store.refresh(manual:true) }
    }
}

struct Receipt: View {
    let id: UUID
    @EnvironmentObject var store: Store
    @State private var refund = false
    @State private var cancel = false
    var body: some View {
        let b = store.book
        if let e = b.entries.first(where: { $0.id == id }), let p = b.product(e.product) {
            List {
                Section(e.kind.rawValue) {
                    Text(e.label).font(.headline)
                    LabeledContent("时间",value:e.date.formatted(date:.abbreviated,time:.standard))
                    LabeledContent("经手人",value:e.staff)
                    LabeledContent("库存变化",value:"\(e.delta) 件")
                    if e.kind != .count {
                        LabeledContent("单价",value:money(e.price))
                        LabeledContent("收支",value:money(e.cash))
                    }
                    if e.kind == .sale || e.kind == .refund { LabeledContent("毛利",value:money(e.profit)) }
                    if !e.note.isEmpty { Text(e.note) }
                    if let original = e.original {
                        NavigationLink("查看原销售单") { Receipt(id:original) }
                    }
                    if let staff = e.voidBy { Text("已由\(staff)撤销 \(e.voidDate?.formatted() ?? "")").foregroundStyle(.secondary) }
                }
                if e.kind == .sale && e.voidBy == nil && b.remaining(e) > 0 {
                    if p.archived { Text("请先在库存的已停用列表恢复此商品。") }
                    else { Button("办理退货（可退 \(b.remaining(e)) 件）") { refund = true }.disabled(!store.canWrite) }
                }
                if b.canVoid(e) {
                    Section {
                        Button("撤销这笔账",role:.destructive) { cancel = true }.disabled(!store.canWrite)
                    } footer: { Text("只有该规格最后一笔有效记录可以撤销。撤销会恢复原库存和金额，并保留流水。") }
                }
            }.navigationTitle("流水详情").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented:$refund) { MovementForm(p:p,kind:.refund,sale:e) }
            .confirmationDialog("撤销\(e.kind.rawValue) \(abs(e.delta)) 件？",isPresented:$cancel,titleVisibility:.visible) {
                Button("确认撤销",role:.destructive) { Task { _ = await store.change { try $0.void(e,staff:store.operatorName) } } }
            }
        }
    }
}

struct Reports: View {
    @EnvironmentObject var store: Store
    @State private var period = "近7天"
    @State private var selected = Date()
    var body: some View {
        TimelineView(.everyMinute) { context in
            let cal = Calendar.current
            let now = context.date
            let end = cal.startOfDay(for:period == "指定日" ? selected : now)
            let days = period == "近7天" ? 7 : period == "本月" ? cal.component(.day,from:now) : 1
            let dates = (0..<days).compactMap { cal.date(byAdding:.day,value:$0-days+1,to:end) }
            let b = store.book
            let list = b.live.filter { $0.date >= (dates.first ?? end) && $0.date < (cal.date(byAdding:.day,value:1,to:end) ?? now) }
            let sales = list.filter { $0.kind == .sale || $0.kind == .refund }
            let groups = Dictionary(grouping:sales,by:\.product)
            let ranking = groups.mapValues { $0.reduce(0) { $0 - $1.delta } }.sorted { $0.value > $1.value }
            List {
                Picker("时间",selection:$period) {
                    ForEach(["今天","近7天","本月","指定日"],id:\.self) { Text($0) }
                }.pickerStyle(.segmented)
                if period == "指定日" { DatePicker("选择日期",selection:$selected,displayedComponents:.date) }
                Section("经营汇总") {
                    LabeledContent("净销售额",value:money(sales.reduce(0) { $0 + $1.net }))
                    LabeledContent("销售毛利",value:money(sales.reduce(0) { $0 + $1.profit }))
                    LabeledContent("净售出",value:"\(sales.reduce(0) { $0 - $1.delta }) 件")
                    LabeledContent("退货金额",value:money(sales.filter { $0.kind == .refund }.reduce(0) { $0 - $1.net }))
                    LabeledContent("进货金额",value:money(list.filter { $0.kind == .purchase }.reduce(0) { $0 - $1.cash }))
                    LabeledContent("当前库存成本",value:money(b.stocks.values.reduce(0) { $0 + $1.value }))
                }
                if days > 1 {
                    Section("每日净销售额（元）") {
                        Chart(dates,id:\.self) { d in
                            let sum = sales.filter { cal.isDate($0.date,inSameDayAs:d) }.reduce(0) { $0 + $1.net }
                            BarMark(x:.value("日期",d,unit:.day),y:.value("金额",Double(sum)/100))
                                .foregroundStyle(sum >= 0 ? Color.pine : Color.clay).cornerRadius(4)
                        }.frame(height:160)
                    }
                }
                Section {
                    if ranking.isEmpty { Text("这段时间还没有销售记录").foregroundStyle(.secondary) }
                    ForEach(ranking,id:\.key) { r in
                        LabeledContent(b.product(r.key)?.label ?? "",value:"\(r.value) 件")
                    }
                } header: { Text("按净销量排名") } footer: {
                    Text("退货按实际退货日冲减销售和毛利。毛利按移动加权平均成本计算，未扣房租、人工等费用。")
                }
            }.navigationTitle("经营报表").refreshable { await store.refresh(manual:true) }
        }
    }
}
