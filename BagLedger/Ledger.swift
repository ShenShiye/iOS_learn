import Foundation

struct Notice: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var cents: Int? {
        let s = clean.replacingOccurrences(of: "。", with: ".").replacingOccurrences(of: ",", with: ".")
        guard s.range(of: #"^[0-9]{1,6}(\.[0-9]{0,2})?$"#, options: .regularExpression) != nil else { return nil }
        let parts = s.components(separatedBy: ".")
        return (Int(parts[0]) ?? 0) * 100 + (parts.count == 2 ? Int((parts[1] + "00").prefix(2)) ?? 0 : 0)
    }
}

func amount(_ n: Int) -> String {
    (n < 0 ? "-" : "") + String(abs(n) / 100) + (n % 100 == 0 ? "" : String(format: ".%02d", abs(n) % 100))
}
func money(_ n: Int) -> String { (n < 0 ? "-¥" : "¥") + amount(abs(n)) }

struct Product: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var code = ""
    var color = ""
    var size = ""
    var category = "拉杆箱"
    var supplier = ""
    var price = 0
    var buy = 0
    var threshold = 2
    var image: Data?
    var archived = false
    var variant: String { [code, color, size].filter { !$0.isEmpty }.joined(separator: " · ") }
    var label: String { "\(name)  \(variant)" }
    var key: [String] { [code, color, size].map { $0.clean.lowercased() } }
    func matches(_ query: String) -> Bool {
        query.split(whereSeparator: \.isWhitespace).allSatisfy {
            "\(label) \(category) \(supplier)".localizedCaseInsensitiveContains(String($0))
        }
    }
    static let kinds = ["拉杆箱", "双肩包", "手提包", "斜挎包", "旅行袋", "其他"]
}

enum Kind: String, Codable, CaseIterable, Identifiable {
    case purchase = "进货", sale = "销售", refund = "退货", count = "盘点"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .purchase: "shippingbox.fill"
        case .sale: "bag.fill"
        case .refund: "arrow.uturn.backward.circle.fill"
        case .count: "checklist"
        }
    }
}

struct Entry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    let product: UUID
    let label: String
    let kind: Kind
    let delta: Int
    let price: Int
    let valueChange: Int
    let staff: String
    let note: String
    let original: UUID?
    var voidBy: String?
    var voidDate: Date?
    var net: Int { (kind == .sale || kind == .refund) ? -delta * price : 0 }
    var profit: Int { (kind == .sale || kind == .refund) ? net + valueChange : 0 }
    var cash: Int { kind == .purchase ? -delta * price : net }
}

struct Stock: Equatable {
    var units = 0
    var value = 0
    var average: Int { units > 0 ? (value + units / 2) / units : 0 }
    func cost(of n: Int) -> Int {
        guard units > 0 else { return 0 }
        // Apportion the remainder in cents without multiplying the whole stock value.
        return value / units * n + (value % units * n + units / 2) / units
    }
}

struct Ledger: Codable {
    var products: [Product] = []
    var entries: [Entry] = []
    var active: [Product] { products.filter { !$0.archived } }
    var live: [Entry] { entries.filter { $0.voidBy == nil } }
    func product(_ id: UUID) -> Product? { products.first { $0.id == id } }
    var stocks: [UUID:Stock] {
        var map = [UUID:Stock]()
        for e in entries where e.voidBy == nil {
            map[e.product, default: Stock()].units += e.delta
            map[e.product, default: Stock()].value += e.valueChange
        }
        return map
    }
    func stock(_ p: Product) -> Stock { stocks[p.id] ?? Stock() }
    var low: [Product] {
        let counts = stocks
        return active.filter { (counts[$0.id]?.units ?? 0) <= $0.threshold }
            .sorted { (counts[$0.id]?.units ?? 0) < (counts[$1.id]?.units ?? 0) }
    }
    func remaining(_ sale: Entry) -> Int {
        -sale.delta - live.filter { $0.original == sale.id }.reduce(0) { $0 + $1.delta }
    }

    mutating func save(_ p: Product) throws {
        guard !p.name.clean.isEmpty, !p.code.clean.isEmpty else { throw Notice("请填写品名和款号。") }
        guard !products.contains(where: { $0.id != p.id && $0.key == p.key }) else {
            throw Notice("已有相同款号、颜色和尺寸，请直接进货或在已停用列表中恢复。")
        }
        if let i = products.firstIndex(where: { $0.id == p.id }) {
            guard !p.archived || stock(p).units == 0 else { throw Notice("库存清零后才能停用。") }
            products[i] = p
        } else { products.insert(p, at: 0) }
    }

    mutating func post(_ kind: Kind, _ p: Product, quantity n: Int, price: Int,
                       staff: String, note: String, sale: Entry? = nil) throws {
        guard let index = products.firstIndex(where: { $0 == p && !$0.archived }),
              (0...99999).contains(n), n > 0 || kind == .count,
              (0...99999999).contains(price) else { throw Notice("请检查商品、数量和单价。") }
        let old = stock(p)
        let delta: Int, value: Int
        switch kind {
        case .purchase:
            guard old.units + n <= 99999 else { throw Notice("该规格库存最多为 99999 件。") }
            delta = n
            value = n * price
            products[index].buy = price
        case .sale:
            guard n <= old.units else { throw Notice("库存不足，目前只剩 \(old.units) 件。") }
            delta = -n
            value = -old.cost(of: n)
        case .refund:
            guard let sale, sale.kind == .sale, sale.product == p.id,
                  live.contains(sale), n <= remaining(sale), price == sale.price, old.units + n <= 99999
            else { throw Notice("请核对原销售记录、可退数量和库存。") }
            let returned = live.filter { $0.original == sale.id }.reduce(0) { $0 + $1.valueChange }
            delta = n
            value = Stock(units: remaining(sale), value: -sale.valueChange - returned).cost(of: n)
        case .count:
            guard n != old.units, !note.clean.isEmpty else { throw Notice("请填写变动后的实际库存和盘点原因。") }
            delta = n - old.units
            value = delta < 0 ? -old.cost(of: -delta) : delta * (old.units > 0 ? old.average : p.buy)
        }
        entries.insert(Entry(product: p.id, label: p.label, kind: kind, delta: delta, price: price,
                             valueChange: value, staff: staff, note: note.clean, original: sale?.id), at: 0)
    }

    func canVoid(_ e: Entry) -> Bool {
        e.voidBy == nil && product(e.product)?.archived == false &&
        entries.first(where: { $0.product == e.product && $0.voidBy == nil })?.id == e.id
    }

    mutating func void(_ e: Entry, staff: String) throws {
        guard canVoid(e), let i = entries.firstIndex(of: e) else { throw Notice("只能撤销该规格最后一笔有效流水。") }
        entries[i].voidBy = staff
        entries[i].voidDate = Date()
        if e.kind == .purchase, let j = products.firstIndex(where: { $0.id == e.product }),
           let prior = live.first(where: { $0.product == e.product && $0.kind == .purchase }) {
            products[j].buy = prior.price
        }
    }
}

extension Ledger {
    var csv: String {
        func row(_ values: [String]) -> String {
            values.map { s in
                let safe = s.clean.first.map { "=+-@".contains($0) } == true && Int(s) == nil && Double(s) == nil ? "'" + s : s
                return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }.joined(separator: ",") + "\r\n"
        }
        let map = stocks
        var result = "\u{FEFF}" + row(["款号","品名","颜色","尺寸","分类","供货商","库存","库存成本","售价","预警数量"])
        for p in products {
            let s = map[p.id] ?? Stock()
            result += row([p.code,p.name,p.color,p.size,p.category,p.supplier,String(s.units),amount(s.value),amount(p.price),String(p.threshold)])
        }
        result += "\r\n" + row(["时间","业务","商品","数量变化","单价","收支","毛利","经手人","备注","状态","单号","退货原单"])
        for e in entries {
            result += row([e.date.ISO8601Format(),e.kind.rawValue,e.label,String(e.delta),amount(e.price),amount(e.cash),amount(e.profit),e.staff,e.note,e.voidBy.map { "已撤销 · " + $0 } ?? "正常",e.id.uuidString,e.original?.uuidString ?? ""])
        }
        return result
    }

    static func restore(_ data: Data) throws -> Ledger {
        let invalid = Notice("备份不完整或账目不一致，无法恢复。")
        guard data.count <= 40_000_000 else { throw invalid }
        let b = try JSONDecoder().decode(Self.self, from: data)
        let ids = Set(b.products.map(\.id))
        guard ids.count == b.products.count, Set(b.products.map(\.key)).count == ids.count,
              Set(b.entries.map(\.id)).count == b.entries.count else { throw invalid }
        for p in b.products {
            guard !p.name.clean.isEmpty, !p.code.clean.isEmpty, (0...99999999).contains(p.buy),
                  (0...99999999).contains(p.price), (0...99999).contains(p.threshold) else { throw invalid }
        }
        var map = [UUID:Stock]()
        var sales = [UUID:Entry]()
        var remaining = [UUID:Stock]()
        for e in b.entries.reversed() {
            guard ids.contains(e.product), (-99999...99999).contains(e.delta), e.delta != 0,
                  (0...99999999).contains(e.price), (-9999900000000...9999900000000).contains(e.valueChange) else { throw invalid }
            if e.voidBy != nil { continue }
            var s = map[e.product] ?? Stock()
            if e.kind != .refund && e.original != nil { throw invalid }
            switch e.kind {
            case .sale:
                guard e.delta < 0, e.valueChange == -s.cost(of: -e.delta) else { throw invalid }
                sales[e.id] = e
                remaining[e.id] = Stock(units: -e.delta, value: -e.valueChange)
            case .purchase:
                guard e.delta > 0, e.valueChange == e.delta * e.price else { throw invalid }
            case .refund:
                guard let id = e.original, let original = sales[id], var r = remaining[id],
                      original.product == e.product, original.price == e.price,
                      e.delta > 0, e.delta <= r.units, e.valueChange == r.cost(of: e.delta) else { throw invalid }
                r.value -= e.valueChange
                r.units -= e.delta
                remaining[id] = r
            case .count:
                guard e.delta > 0 ? e.valueChange >= 0 : e.valueChange == -s.cost(of: -e.delta) else { throw invalid }
            }
            s.units += e.delta
            s.value += e.valueChange
            guard (0...99999).contains(s.units), (0...99999999 * s.units).contains(s.value) else { throw invalid }
            map[e.product] = s
        }
        guard b.products.allSatisfy({ !$0.archived || map[$0.id, default: Stock()].units == 0 }) else { throw invalid }
        return b
    }

    static var sample: Ledger {
        var b = Ledger()
        let items = [
            ("云朵旅行箱","L208","奶油白","20 寸","拉杆箱",175,299,8,3),
            ("轻旅双肩包","B106","松石绿","大号","双肩包",76,139,6,1),
            ("复古手提包","H302","焦糖棕","中号","手提包",110,199,3,2),
            ("云朵旅行箱","L208","深海蓝","24 寸","拉杆箱",230,399,4,2),
            ("城市斜挎包","C210","岩灰","小号","斜挎包",55,99,6,0)
        ]
        for (name,code,color,size,type,buy,price,n,sold) in items {
            let p = Product(name: name, code: code, color: color, size: size, category: type,
                            supplier: "示例供货商", price: price * 100, buy: buy * 100)
            b.products.append(p)
            try? b.post(.purchase,p,quantity:n,price:p.buy,staff:"妈妈",note:"")
            b.entries[0].date = Calendar.current.date(byAdding:.day,value:-2,to:Date()) ?? Date()
            if sold > 0 {
                try? b.post(.sale,p,quantity:sold,price:p.price,staff:sold == 2 ? "爸爸" : "妈妈",note:"")
                let now = Date()
                let start = Calendar.current.startOfDay(for: now)
                let interval = min(300, now.timeIntervalSince(start) / 5)
                b.entries[0].date = now.addingTimeInterval(-Double(5 - b.products.count) * interval)
            }
        }
        b.entries.sort { $0.date > $1.date }
        return b
    }
}
