import SwiftUI
import CloudKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting scene: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: scene.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let m = options.cloudKitShareMetadata { Store.shared.invitation = m }
    }
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        Store.shared.invitation = metadata
    }
}

@main
struct BagLedgerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store.shared
    @Environment(\.scenePhase) var phase
    @State private var tab = 0
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 0) {
                if store.demo {
                    HStack {
                        Label("演示中 · 不计入真账", systemImage: "play.circle.fill")
                        Spacer()
                        Button("退出演示") { store.toggleDemo(); tab = 0 }
                            .frame(minHeight: 44).disabled(store.busy)
                    }.font(.subheadline.bold()).padding(.horizontal).background(Color.honey)
                } else if store.onlineBook && store.status != "已同步" {
                    Button("共享账本 · \(store.status) · 点此刷新") { Task { await store.refresh(manual: true) } }
                        .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(6).background(Color.honey)
                }
                TabView(selection: $tab) {
                    NavigationStack { Overview(tab: $tab) }.tabItem { Label("店铺", systemImage: "storefront.fill") }.tag(0)
                    NavigationStack { Products() }.tabItem { Label("库存", systemImage: "shippingbox.fill") }.tag(1)
                    NavigationStack { History() }.tabItem { Label("流水", systemImage: "list.bullet.rectangle") }.tag(2)
                    NavigationStack { Reports() }.tabItem { Label("报表", systemImage: "chart.bar.fill") }.tag(3)
                    NavigationStack { Settings() }.tabItem { Label("账本", systemImage: "person.2.fill") }.tag(4)
                }
                .id(store.demo ? "demo" : store.onlineBook ? "cloud" : "local")
            }
            .onChange(of: store.demo) { tab = 0 }
            .disabled(store.onlineBook && store.synced == nil && store.busy)
            .environmentObject(store)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .tint(.pine)
            .preferredColorScheme(.light)
            .errors(store)
            .sheet(item: $store.shareSheet) { $0 }
            .alert("加入家人的账本", isPresented: Binding(get: { store.invitation != nil }, set: { if !$0 { store.invitation = nil } }), presenting: store.invitation) { m in
                if !store.onlineBook && !store.demo && Store.supportsCloud {
                    Button("加入") {
                        Task { await store.connect(m) }
                    }.disabled(store.busy)
                }
                Button("取消", role: .cancel) {}
            } message: { _ in
                Text(store.onlineBook || store.demo ? "请先切回本机账本，再打开邀请。" : "加入后两个人可共同修改库存。本机账本单独保留。")
            }
            .task(id: phase) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    await store.refresh()
                    do { try await Task.sleep(for: .seconds(20)) } catch { break }
                }
            }
        }
    }
}

extension View {
    func errors(_ store: Store) -> some View {
        alert("提示", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button("知道了", role: .cancel) {}
        } message: { Text(store.message ?? "") }
    }
}

struct Settings: View {
    @EnvironmentObject var store: Store
    @State private var confirming = ""
    @State private var importing = false
    @State private var file: URL?
    @State private var incoming: Ledger?
    var body: some View {
        Form {
            Section {
                Button { store.toggleDemo() } label: {
                    Label(store.demo ? "退出演示" : "进入演示账本", systemImage:store.demo ? "arrow.uturn.backward" : "play.circle.fill")
                }.disabled(store.busy)
            } footer: {
                Text("用示例商品练习卖货、进货、退货和盘点。退出后练习内容自动清空。")
            }
            if !store.demo {
            Section("经手人") {
                TextField("这部手机的使用人，如妈妈", text: $store.staff)
            }
            Section {
                LabeledContent("当前账本", value: store.onlineBook ? "iCloud 共享" : store.status)
                if store.onlineBook {
                    if let date = store.synced { LabeledContent("最后同步", value: date.formatted(date: .omitted, time: .standard)) }
                    Button("立即刷新") { Task { await store.refresh(manual: true) } }
                    if store.owner {
                        Button("邀请家人或管理共享") {
                            Task { do { try await store.invite() } catch { store.message = error.localizedDescription } }
                        }
                    }
                    Button("切回本机账本") { confirming = "切回本机账本？云端数据将保留。" }
                } else if !store.demo {
                    if Store.supportsCloud {
                        Button("开启或找回 iCloud 账本") { confirming = "首次开启将上传本机账本。已有云端账本会直接打开，本机数据单独保留。" }
                    } else {
                        Label("此版本仅保存在本机", systemImage: "iphone")
                    }
                }
            } header: { Text("和家人一起记账") } footer: {
                Text(store.onlineBook ? "共享记账需要联网。另一部手机打开邀请即可加入。请在同一本账里记账。" :
                     Store.supportsCloud ? "只在一部手机上开启共享，另一部通过邀请加入。两个已有账本不会自动合并。" : "两部手机共用库存需要安装启用 iCloud 共享的版本。请勿在两部手机上分别录入同一批货。")
            }
            }
            Section {
                Button("导出库存和流水表格") { export(true) }.disabled(!store.canWrite)
                Button("备份整个账本（含照片）") { export(false) }.disabled(!store.canWrite)
                if !store.demo && !store.onlineBook {
                    Button("从备份恢复本机账本") { importing = true }
                }
                if let file { ShareLink(item: file) { Label("分享或存储「\(file.lastPathComponent)」", systemImage: "square.and.arrow.up") } }
            } header: { Text("数据安全") } footer: {
                Text("导出后点分享，选择「存储到文件」。请定期把备份存到手机以外的位置。表格只供查阅，恢复请选择 JSON 备份。")
            }
        }
        .navigationTitle("账本")
        .onChange(of: store.revision) { file = nil; incoming = nil; confirming = "" }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                incoming = try Ledger.restore(Data(contentsOf: url))
                confirming = "将用备份中的 \(incoming?.products.count ?? 0) 个规格和 \(incoming?.entries.count ?? 0) 笔流水替换本机账本。请先备份现有数据。"
            } catch { store.message = "恢复失败。\(error.localizedDescription)" }
        }
        .confirmationDialog(confirming, isPresented: Binding(get: { !confirming.isEmpty }, set: { if !$0 { confirming = "" } }), titleVisibility: .visible) {
            if let b = incoming {
                Button("替换本机账本", role: .destructive) {
                    incoming = nil
                    guard !store.onlineBook && !store.demo else { return }
                    Task { _ = await store.change { $0 = b } }
                }
            } else if store.onlineBook {
                Button("切回本机") { store.disconnect() }
            } else {
                Button("继续") { Task { await store.connect() } }
            }
            Button("取消", role: .cancel) { incoming = nil }
        }
    }
    private func export(_ csv: Bool) {
        do { file = try store.export(csv: csv) } catch { store.message = error.localizedDescription }
    }
}
