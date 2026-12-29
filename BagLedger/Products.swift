import SwiftUI
import PhotosUI

struct Thumbnail: View {
    let p: Product
    var body: some View {
        Group {
            if let data = p.image, let photo = UIImage(data: data) {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                let icon = ["拉杆箱":"suitcase.rolling.fill","双肩包":"backpack.fill","手提包":"handbag.fill","旅行袋":"suitcase.fill"]
                Image(systemName: icon[p.category] ?? "bag.fill").font(.title2).foregroundStyle(Color.pine)
                    .frame(maxWidth:.infinity,maxHeight:.infinity).background(Color.pine.opacity(0.08))
            }
        }.frame(width: 54,height: 54).clipShape(RoundedRectangle(cornerRadius: 13))
    }
}

struct ProductRow: View {
    let p: Product
    let units: Int
    var showPrice = false
    var body: some View {
        HStack(spacing: 12) {
            Thumbnail(p:p)
            VStack(alignment:.leading,spacing:5) {
                Text(p.name).font(.headline).foregroundStyle(Color.ink)
                Text(p.variant).font(.subheadline).foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 3)
            VStack(alignment:.trailing, spacing: 4) {
                Text(units == 0 ? "缺货" : "\(units) 件").font(.headline).foregroundStyle(units <= p.threshold ? Color.clay : Color.pine)
                if showPrice { Text(money(p.price)).font(.subheadline).foregroundStyle(Color.secondary) }
            }.layoutPriority(1)
        }.multilineTextAlignment(.leading).contentShape(Rectangle())
    }
}

struct Products: View {
    @EnvironmentObject var store: Store
    var action: Kind?
    @State var filter = "全部"
    @State private var search = ""
    @State private var add = false
    @State private var chosen: Product?
    var body: some View {
        let b = store.book
        let counts = b.stocks
        let items = b.products.filter { p in
            let n = counts[p.id]?.units ?? 0
            return p.archived == (filter == "已停用") && p.matches(search)
            && (filter != "需补货" || n <= p.threshold) && (filter != "有货" || n > 0)
        }
        List {
            Section {
                Picker("筛选",selection:$filter) {
                    ForEach(action == nil ? ["全部","有货","需补货","已停用"] : ["全部","有货","需补货"],id:\.self) { Text($0) }
                }.pickerStyle(.segmented)
            }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            Section("\(items.count) 个规格 · 共 \(items.reduce(0) { $0 + (counts[$1.id]?.units ?? 0) }) 件") {
                ForEach(items) { p in
                    let n = counts[p.id]?.units ?? 0
                    if let action {
                        Button { chosen = p } label: { ProductRow(p:p,units:n,showPrice:true) }
                            .disabled(action == .sale && n == 0)
                    } else {
                        NavigationLink { Detail(id:p.id) } label: { ProductRow(p:p,units:n,showPrice:true) }
                    }
                }
                if items.isEmpty {
                    ContentUnavailableView("没有符合条件的商品",systemImage:"shippingbox",description:Text("可以换个关键词，或点右上角新增商品。"))
                }
            }
        }
        .scrollContentBackground(.hidden).background(Color.paper)
        .navigationTitle(action.map { "\($0.rawValue) · 选商品" } ?? "库存")
        .searchable(text:$search, placement:.navigationBarDrawer(displayMode:.always),prompt:"款号、品名、颜色或尺寸")
        .toolbar { Button { add = true } label: { Label("新增商品",systemImage:"plus") }.disabled(!store.canWrite) }
        .sheet(isPresented:$add) { ProductForm() }
        .sheet(item:$chosen) { p in MovementForm(p:p,kind:action ?? .sale) }
        .refreshable { await store.refresh(manual:true) }
    }
}

struct Detail: View {
    let id: UUID
    @EnvironmentObject var store: Store
    @State private var kind: Kind?
    @State private var edit = false
    @State private var copy = false
    @State private var archive = false
    var body: some View {
        if let p = store.book.product(id) {
            let stock = store.book.stock(p)
            List {
                Section {
                    ProductRow(p:p,units:stock.units)
                    LabeledContent("分类",value:p.category)
                    LabeledContent("零售价",value:money(p.price))
                    LabeledContent("参考进价",value:money(p.buy))
                    LabeledContent("平均成本",value:money(stock.average))
                    LabeledContent("补货提醒",value:"≤ \(p.threshold) 件")
                    if !p.supplier.isEmpty { LabeledContent("供货商",value:p.supplier) }
                }
                if !p.archived {
                    Section {
                        Button("卖货") { kind = .sale }.disabled(stock.units == 0)
                        Button("进货") { kind = .purchase }
                        Button("盘点库存") { kind = .count }
                        Button("复制为新颜色或尺寸") { copy = true }
                    }.disabled(!store.canWrite)
                }
                Section("该规格流水 · 点销售单可退货") {
                    ForEach(store.book.entries.filter { $0.product == id }) { e in
                        NavigationLink { Receipt(id:e.id) } label: { EntryRow(e:e) }
                    }
                }
                if stock.units == 0 {
                    Button(p.archived ? "恢复使用" : "停用商品", role: p.archived ? nil : .destructive) { archive = true }
                        .disabled(!store.canWrite)
                }
            }.navigationTitle(p.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("编辑") { edit = true }.disabled(!store.canWrite) }
            .sheet(isPresented:$edit) { ProductForm(existing:p) }
            .sheet(isPresented:$copy) { ProductForm(existing:p,copy:true) }
            .sheet(item:$kind) { MovementForm(p:p,kind:$0) }
            .confirmationDialog(p.archived ? "恢复使用？" : "停用后保留流水，可随时恢复。",isPresented:$archive,titleVisibility:.visible) {
                Button("确认") { Task { _ = await store.change { b in var next = p; next.archived.toggle(); try b.save(next) } } }
            }
        } else { ContentUnavailableView("找不到该商品",systemImage:"bag") }
    }
}

struct Camera: UIViewControllerRepresentable {
    let receive: (UIImage) -> Void
    func makeCoordinator() -> Delegate { Delegate(self) }
    class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let camera: Camera
        init(_ camera: Camera) { self.camera = camera }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey:Any]) {
            if let image = info[.originalImage] as? UIImage { camera.receive(image) }
            picker.dismiss(animated:true)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated:true) }
    }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
}

/// Select the existing number on first focus. A second tap still positions
/// the caret for editing an individual digit.
struct NumberEntry: UIViewRepresentable {
    let label: String
    @Binding var value: String
    var decimal = false
    var centered = false

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.keyboardType = decimal ? .decimalPad : .numberPad
        field.textAlignment = centered ? .center : .right
        field.accessibilityLabel = label
        field.placeholder = decimal ? "0.00" : (centered ? "件" : "0")
        field.font = .preferredFont(forTextStyle: centered ? .title2 : .body)
        field.adjustsFontForContentSizeCategory = true
        field.adjustsFontSizeToFitWidth = true
        field.minimumFontSize = 15
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        let bar = UIToolbar()
        bar.items = [
            UIBarButtonItem(systemItem: .flexibleSpace),
            UIBarButtonItem(title: "完成", style: .done, target: field, action: #selector(UIResponder.resignFirstResponder))
        ]
        bar.sizeToFit()
        field.inputAccessoryView = bar
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.entry = self
        if field.text != value { field.text = value }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var entry: NumberEntry
        init(_ entry: NumberEntry) { self.entry = entry }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            DispatchQueue.main.async {
                guard textField.isFirstResponder, textField.hasText else { return }
                textField.selectAll(nil)
            }
        }

        @objc func changed(_ field: UITextField) {
            guard field.markedTextRange == nil, let raw = field.text else { return }
            var input = raw.clean.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? raw.clean
            if entry.decimal {
                input = input.replacingOccurrences(of: "。", with: ".").replacingOccurrences(of: ",", with: ".")
                if input.hasPrefix(".") { input = "0" + input }
            }
            // Keep the zero before a decimal point, and leave an empty edit empty.
            let zeros = input.prefix(while: { $0 == "0" }).count
            if zeros > 0 {
                let rest = input.dropFirst(zeros)
                input = (rest.first?.isNumber == true ? "" : "0") + String(rest)
            }
            if raw != input { field.text = input }
            entry.value = input
        }
    }
}

struct ProductForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let editing: Bool
    @State private var p: Product
    @State private var buy: String
    @State private var retail: String
    @State private var threshold: String
    @State private var opening = ""
    @State private var picked: PhotosPickerItem?
    @State private var camera = false
    @State private var version: UUID?
    @State private var saving = false
    init(existing: Product? = nil, copy: Bool = false) {
        editing = existing != nil && !copy
        var item = existing ?? Product()
        if copy { item.id = UUID(); item.color = ""; item.size = ""; item.image = nil }
        _p = State(initialValue:item)
        _buy = State(initialValue:existing == nil ? "" : amount(item.buy))
        _retail = State(initialValue:existing == nil ? "" : amount(item.price))
        _threshold = State(initialValue:String(item.threshold))
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("商品资料") {
                    HStack(spacing:16) {
                        Thumbnail(p:p)
                        PhotosPicker("相册", selection:$picked,matching:.images).buttonStyle(.borderless)
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button("拍照") { camera = true }.buttonStyle(.borderless)
                        }
                        if p.image != nil { Button("移除",role:.destructive) { p.image = nil; picked = nil }.buttonStyle(.borderless) }
                    }
                    TextField("品名，如轻便旅行箱",text:$p.name)
                    TextField("款号，如 A108",text:$p.code)
                    Picker("分类",selection:$p.category) { ForEach(Product.kinds,id:\.self) { Text($0) } }
                    TextField("颜色，如米白",text:$p.color)
                    TextField("尺寸，如 20 寸",text:$p.size)
                    TextField("供货商（选填）",text:$p.supplier)
                }
                Section {
                    LabeledContent("进价（元）") { NumberEntry(label:"进价", value:$buy, decimal:true) }
                    LabeledContent("零售价（元）") { NumberEntry(label:"零售价", value:$retail, decimal:true) }
                    if !editing {
                        LabeledContent("现有库存（件）") { NumberEntry(label:"现有库存", value:$opening) }
                        if let units = Int(opening), (1...99999).contains(units), let cost = buy.cents {
                            LabeledContent("期初进货金额", value: money(units * cost))
                        }
                    }
                    LabeledContent("补货提醒（件）") { NumberEntry(label:"补货提醒", value:$threshold) }
                } footer: {
                    Text(editing ? "改价只影响以后的默认单价。库存请通过进货、卖货或盘点调整。" : "现有库存会按进价生成一笔期初进货。每种颜色和尺寸分别建档。")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editing ? "编辑商品" : "新增商品").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() }.disabled(saving) }
                ToolbarItem(placement:.confirmationAction) { Button("保存") { save() }.disabled(saving || !store.canWrite) }
            }
            .onAppear { if version == nil { version = store.revision } }
            .onChange(of:picked) { _, item in
                guard let item else { return }
                Task {
                    guard let data = try? await item.loadTransferable(type:Data.self), let photo = UIImage(data:data) else {
                        store.message = "照片加载失败，请重新选择。"; return
                    }
                    if picked == item { select(photo) }
                }
            }
            .fullScreenCover(isPresented:$camera) { Camera(receive:select).ignoresSafeArea() }
            .errors(store)
        }.interactiveDismissDisabled(saving)
    }

    func select(_ image: UIImage) {
        let factor = 400 / max(image.size.width,image.size.height,1)
        let size = CGSize(width:image.size.width * factor,height:image.size.height * factor)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        p.image = UIGraphicsImageRenderer(size:size,format:format).image { _ in
            image.draw(in:CGRect(origin:.zero,size:size))
        }.jpegData(compressionQuality:0.66)
    }
    func save() {
        guard !p.name.clean.isEmpty, !p.code.clean.isEmpty else { store.message = "请填写品名和款号。"; return }
        guard let cost = buy.cents else { store.message = "请填写进价，最多 6 位整数、2 位小数。"; return }
        guard let price = retail.cents else { store.message = "请填写零售价，最多 6 位整数、2 位小数。"; return }
        guard let n = Int(opening.isEmpty ? "0" : opening), (0...99999).contains(n) else {
            store.message = "现有库存请填 0 至 99999 的整数。"; return
        }
        guard let limit = Int(threshold), (0...99999).contains(limit) else {
            store.message = "补货提醒请填 0 至 99999 的整数。"; return
        }
        p.buy = cost
        p.price = price
        p.threshold = limit
        p.name = p.name.clean
        p.code = p.code.clean
        p.color = p.color.clean
        p.size = p.size.clean
        let item = p
        saving = true
        Task {
            let ok = await store.change(expected:version) { b in
                try b.save(item)
                if !editing && n > 0 {
                    try b.post(.purchase,item,quantity:n,price:cost,staff:store.operatorName,note:"期初进货")
                }
            }
            saving = false
            if ok { dismiss() }
        }
    }
}
