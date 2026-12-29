import CloudKit
import SwiftUI

// The book is the unit of concurrency. Both phones must save against the
// exact server version they read. Never retry a stale stock adjustment blindly.
struct Address: Codable {
    let owner: String
    let zone: String
    let record: String
    init(_ id: CKRecord.ID) {
        owner = id.zoneID.ownerName
        zone = id.zoneID.zoneName
        record = id.recordName
    }
    var id: CKRecord.ID {
        CKRecord.ID(recordName: record, zoneID: .init(zoneName: zone, ownerName: owner))
    }
    var mine: Bool { owner == CKCurrentUserDefaultName }
}

struct ShareSheet: UIViewControllerRepresentable, Identifiable {
    let id = UUID()
    let share: CKShare
    let container: CKContainer
    let failure: (String) -> Void
    class Delegate: NSObject, UICloudSharingControllerDelegate {
        let parent: ShareSheet
        init(_ sheet: ShareSheet) { parent = sheet }
        func itemTitle(for csc: UICloudSharingController) -> String? { "箱包小账" }
        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
            parent.failure(error.localizedDescription)
        }
    }
    func makeCoordinator() -> Delegate { Delegate(self) }
    func makeUIViewController(context: Context) -> UICloudSharingController {
        let view = UICloudSharingController(share: share, container: container)
        view.availablePermissions = [.allowPrivate, .allowReadWrite]
        view.delegate = context.coordinator
        return view
    }
    func updateUIViewController(_ uiViewController: UICloudSharingController, context: Context) {}
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    #if STORE_CLOUD
    static let supportsCloud = true
    #else
    static let supportsCloud = false
    #endif
    @Published private var realBook = Ledger()
    @Published private var practice: Ledger?
    var demo: Bool { practice != nil }
    var book: Ledger { practice ?? realBook }
    @Published private(set) var busy = false
    @Published private(set) var status = "本机账本"
    @Published private(set) var revision = UUID()
    @Published private(set) var synced: Date?
    @Published var message: String?
    @Published var shareSheet: ShareSheet?
    @Published var invitation: CKShare.Metadata?
    @Published var staff = UserDefaults.standard.string(forKey: "staff") ?? "" {
        didSet { UserDefaults.standard.set(staff, forKey: "staff") }
    }
    private let folder = URL.applicationSupportDirectory.appending(path: "Bags")
    private var localURL: URL { folder.appending(path: "local.json") }
    private var addressURL: URL { folder.appending(path: "address.json") }
    private var address: Address?
    private var serverRecord: CKRecord?
    private var damaged = false
    var onlineBook: Bool { address != nil && !demo }
    var owner: Bool { address?.mine == true }
    var canWrite: Bool { !busy && (demo || (!damaged && (!onlineBook || serverRecord != nil))) }
    var operatorName: String { demo ? "练习" : staff.clean.isEmpty ? "店主" : staff.clean }
    private var container: CKContainer { CKContainer.default() }
    private func db(_ a: Address) -> CKDatabase { a.mine ? container.privateCloudDatabase : container.sharedCloudDatabase }
    private let fm = FileManager.default

    private init() {
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try loadLocal()
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-PreviewShop"), address == nil { toggleDemo() }
            #endif
        } catch { damaged = true; message = "读取账本失败，已暂停写入。\(error.localizedDescription)" }
    }

    private func loadLocal() throws {
        if fm.fileExists(atPath: addressURL.path) {
            address = try JSONDecoder().decode(Address.self, from: Data(contentsOf: addressURL))
            realBook = Ledger()
            status = "等待连接共享账本"
        } else {
            realBook = fm.fileExists(atPath: localURL.path) ? try Ledger.restore(Data(contentsOf: localURL)) : Ledger()
            status = "本机账本"
        }
        revision = UUID()
    }

    func toggleDemo() {
        guard !busy else { return }
        practice = demo ? nil : .sample
        revision = UUID()
        if onlineBook { Task { await refresh() } }
    }

    func restartPractice() {
        guard demo, !busy else { return }
        practice = .sample
        revision = UUID()
    }

    private func encode(_ ledger: Ledger) throws -> Data {
        let data = try JSONEncoder().encode(ledger)
        guard data.count <= 40_000_000 else { throw Notice("账本超过 40 MB，请先备份并减少商品照片。") }
        return data
    }

    private func upload(_ ledger: Ledger, record: CKRecord, to database: CKDatabase) async throws -> CKRecord {
        let url = fm.temporaryDirectory.appending(path: UUID().uuidString)
        try encode(ledger).write(to: url, options: .atomic)
        defer { try? fm.removeItem(at: url) }
        record["ledger"] = CKAsset(fileURL: url)
        record["version"] = UUID().uuidString as CKRecordValue
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
        guard let item = result.saveResults[record.recordID] else { throw Notice("未收到保存结果，请刷新核对。") }
        return try item.get()
    }

    func change(expected: UUID? = nil, _ edit: (inout Ledger) throws -> Void) async -> Bool {
        guard canWrite else { message = "正在同步或账本尚未加载，请稍后再试。"; return false }
        guard expected == nil || expected == revision else { message = "账本已有新记录，请返回并重新核对后记账。"; return false }
        busy = true
        defer { busy = false }
        var updated = book
        do {
            try edit(&updated)
            if demo {
                practice = updated
                revision = UUID()
                return true
            }
            if let a = address, let record = serverRecord {
                do {
                    serverRecord = try await upload(updated, record: record, to: db(a))
                    synced = Date()
                    status = "已同步"
                } catch {
                    serverRecord = nil
                    status = "待核对"
                    try? await download(a)
                    throw Notice("未确认保存，可能另一部手机刚刚记了账。请先刷新并核对流水，避免重复记账。\n\(error.localizedDescription)")
                }
            } else {
                try encode(updated).write(to: localURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            realBook = updated
            revision = UUID()
            return true
        } catch { message = error.localizedDescription; return false }
    }

    private func download(_ a: Address) async throws {
        let record = try await db(a).record(for: a.id)
        guard let file = (record["ledger"] as? CKAsset)?.fileURL else { throw Notice("无法读取共享账本附件。") }
        let loaded = try Ledger.restore(Data(contentsOf: file))
        if record.recordChangeTag != serverRecord?.recordChangeTag { revision = UUID() }
        realBook = loaded
        serverRecord = record
        status = "已同步"
        synced = Date()
    }

    func refresh(manual: Bool = false) async {
        guard let a = address, !busy, !demo else { return }
        guard Self.supportsCloud else { status = "需安装共享版"; return }
        busy = true
        defer { busy = false }
        do {
            if !manual, let tag = serverRecord?.recordChangeTag {
                let result = try await db(a).records(for: [a.id], desiredKeys: ["version"])
                if try result[a.id]?.get().recordChangeTag == tag {
                    status = "已同步"
                    synced = Date()
                    return
                }
            }
            try await download(a)
        } catch {
            status = "同步失败"
            if manual { message = error.localizedDescription }
        }
    }

    func connect(_ metadata: CKShare.Metadata? = nil) async {
        guard Self.supportsCloud, !busy, !demo, !damaged, address == nil else { return }
        busy = true
        defer { busy = false }
        do {
            guard try await container.accountStatus() == .available else { throw Notice("请在系统设置中登录 iCloud。") }
            let a: Address
            if let metadata {
                guard let root = metadata.hierarchicalRootRecordID, root.zoneID.zoneName == "BagShop",
                      root.recordName == "main", metadata.containerIdentifier == container.containerIdentifier
                else { throw Notice("邀请不属于箱包小账。") }
                if metadata.participantStatus != .accepted { _ = try await container.accept(metadata) }
                a = Address(root)
            } else {
                let zone = CKRecordZone(zoneName: "BagShop")
                _ = try await container.privateCloudDatabase.save(zone)
                a = Address(.init(recordName: "main", zoneID: zone.zoneID))
                do { _ = try await db(a).record(for: a.id) }
                catch let error as CKError where error.code == .unknownItem {
                    let record = CKRecord(recordType: "BagBook", recordID: a.id)
                    _ = try await upload(book, record: record, to: db(a))
                }
            }
            try await download(a)
            try JSONEncoder().encode(a).write(to: addressURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            address = a
            invitation = nil
            if a.mine { try await prepareInvite() }
        } catch {
            if address == nil { serverRecord = nil; synced = nil; try? loadLocal() }
            message = error.localizedDescription
        }
    }

    func invite() async throws {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        try await prepareInvite()
    }

    private func prepareInvite() async throws {
        guard let a = address, a.mine else { return }
        let database = db(a)
        let record = try await database.record(for: a.id)
        let share: CKShare
        if let id = record.share?.recordID, let current = try await database.record(for: id) as? CKShare {
            share = current
        } else {
            let new = CKShare(rootRecord: record)
            new[CKShare.SystemFieldKey.title] = "箱包小账" as CKRecordValue
            new.publicPermission = .none
            let result = try await database.modifyRecords(saving: [record, new], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
            guard let saved = try result.saveResults[new.recordID]?.get() as? CKShare else { throw Notice("邀请创建失败。") }
            share = saved
            try await download(a)
        }
        shareSheet = ShareSheet(share: share, container: container) { [weak self] in self?.message = $0 }
    }

    func disconnect() {
        guard !busy else { return }
        do {
            try fm.removeItem(at: addressURL)
            address = nil
            serverRecord = nil
            synced = nil
            realBook = Ledger()
            try loadLocal()
        } catch { message = error.localizedDescription }
    }

    func export(csv: Bool) throws -> URL {
        let title = (demo ? "演示" : "") + "箱包小账-" + Date().formatted(.iso8601.year().month().day()) + "-" + String(UUID().uuidString.prefix(6))
        let path = fm.temporaryDirectory.appending(path: title + (csv ? ".csv" : ".json"))
        let data = csv ? Data(book.csv.utf8) : try JSONEncoder().encode(book)
        try data.write(to: path, options: [.atomic, .completeFileProtection])
        return path
    }
}
