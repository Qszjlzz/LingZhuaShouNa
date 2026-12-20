import SwiftUI
import SwiftData

@main
struct SmartPawNestApp: App {
    @AppStorage(NestLocal.theme) private var preferredTheme = "system"
    @State private var container: ModelContainer?
    @State private var replayCapture: CaptureRecord?
    @State private var showingDemo = false
    @State private var activityRoute = OrganizingActivityRoute()
    private let arguments = ProcessInfo.processInfo.arguments

    init() {
        if RoomPreviewScene.requested(in: arguments) != nil { return }
        do {
            let storage = try Self.makeStorage()
            storage.mainContext.autosaveEnabled = false
            #if DEBUG && targetEnvironment(simulator)
            if arguments.contains("--ui-testing"), arguments.contains("--replay-plan") {
                let folder = URL.documentsDirectory.appending(path: "PlanReplay")
                let current = try Data(contentsOf: folder.appending(path: "current.jpg"))
                let sample = try Data(contentsOf: folder.appending(path: "reference.jpg"))
                let response = try Data(contentsOf: folder.appending(path: "response.json"))
                let plan = try OrganizingPlanService.decode(response, kind: .desk, hasReference: true)
                var journey = OrganizingSession(kind: .desk, kindConfirmed: true)
                journey.setReference(.init(image: sample))
                journey.applyService(plan.scan, advice: plan.advice)
                if arguments.contains("--replay-working") { journey.phase = .working }
                let capture = CaptureRecord(imageData: current)
                capture.sortingData = try JSONEncoder().encode(journey)
                storage.mainContext.insert(capture)
                try storage.mainContext.save()
                _replayCapture = State(initialValue: capture)
            }
            #endif
            #if DEBUG
            if arguments.contains("--ui-testing"), arguments.contains("--reset-ui-testing-store"), arguments.contains("--seed-desk-room") {
                try Self.seedDeskRoom(in: storage.mainContext)
                if arguments.contains("--sorting-test"), let bytes = Data(base64Encoded:ProcessInfo.processInfo.environment["SORT_IMAGE"] ?? ""), !bytes.isEmpty {
                    storage.mainContext.insert(CaptureRecord(imageData:bytes))
                    if arguments.contains("--guide-screens"),let ref=Data(base64Encoded:ProcessInfo.processInfo.environment["DESK_REFERENCE"] ?? ""),!ref.isEmpty {
                        storage.mainContext.insert(InspirationRecord(title:"窗边的书桌",sourceURL:"",imageData:ref))
                    }
                    try storage.mainContext.save()
                }
            }
            if arguments.contains("--ui-testing"), arguments.contains("--reset-ui-testing-store"), arguments.contains("--seed-frontend") {
                try Self.seedFrontend(in: storage.mainContext)
            }
            if arguments.contains("--ui-testing"), arguments.contains("--reset-ui-testing-store"), arguments.contains("--seed-activity-routing") {
                try Self.seedActivityRouting(in: storage.mainContext)
            }
            #endif
            _container = State(initialValue: storage)
        } catch { }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let scene = RoomPreviewScene.requested(in: arguments) {
                    RoomPreviewView(initialScene: scene, showsCloseButton: false)
                } else if let container, let replayCapture {
                    OrganizingJourneyView(photo: replayCapture, initialTarget: nil, reference: nil)
                        .modelContainer(container)
                } else if let container {
                    NestRootView(activityRoute: activityRoute).modelContainer(container)
                        #if DEBUG && targetEnvironment(simulator)
                        .environment(\.startsInRoomDirectory, SpaceDirectoryPreview.requested)
                        #endif
                        .environment(\.openDemo, { showingDemo = true })
                        .fullScreenCover(isPresented: $showingDemo) { DemoAccountView() }
                        .onOpenURL { url in
                            guard let captureID = OrganizingActivityAttributes.captureID(for: url),
                                  activityRoute.visiblePhoto != captureID else { return }
                            showingDemo = false
                            activityRoute.requestedPhoto = captureID
                        }
                } else {
                    StorageRecovery(retry: retryStorage)
                        .fullScreenCover(isPresented: $showingDemo) { DemoAccountView() }
                        .environment(\.openDemo, { showingDemo = true })
                }
            }
            .tint(NestStyle.accent)
            .preferredColorScheme(colorScheme)
            .modifier(NestTestTypeSize(enabled: arguments.contains("--ui-testing") && arguments.contains("--ui-testing-large-type")))
        }
    }

    private var colorScheme: ColorScheme? {
        if NestLocal.testing, arguments.contains("--ui-testing-dark") { return .dark }
        return preferredTheme == "dark" ? .dark : preferredTheme == "light" ? .light : nil
    }

    private func retryStorage() -> Bool {
        do {
            let storage = try Self.makeStorage(resetTestStore: false, simulateFailure: false)
            storage.mainContext.autosaveEnabled = false
            container = storage
            return true
        } catch { return false }
    }

    private static func makeStorage(resetTestStore: Bool = true, simulateFailure: Bool = true) throws -> ModelContainer {
        let arguments = ProcessInfo.processInfo.arguments
        #if DEBUG
        if simulateFailure, arguments.contains("--ui-testing"), arguments.contains("--ui-testing-force-storage-failure") {
            throw StorageStartupTestError.simulated
        }
        #endif
        #if DEBUG && targetEnvironment(simulator)
        if SpaceDirectoryPreview.requested {
            UserDefaults.standard.removeObject(forKey: "native-onboarding-draft-preview-v1")
            return try SpaceDirectoryPreview.makeContainer()
        }
        #endif
        let configuration: ModelConfiguration
        if NestLocal.testing {
            let directory = NestLocal.directory
            if resetTestStore && arguments.contains("--reset-ui-testing-store") {
                for key in [NestLocal.key("nest.walkthrough.signedIn"), NestLocal.key("nest.walkthrough.nickname"), NestLocal.theme, NestLocal.avatar, NestLocal.nickname, NestLocal.categories, "native-onboarding-draft-test-v1", "nest.active.space.test", NestLocal.key("nest.space.lighting")] {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            }
            if resetTestStore && arguments.contains("--reset-ui-testing-store") && FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            configuration = ModelConfiguration("UITesting", url: directory.appending(path: "SmartPawNest.store"), cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration("SmartPawNest", cloudKitDatabase: .none)
        }
        return try ModelContainer(for: HabitatRecord.self, CaptureRecord.self, InspirationRecord.self, InventoryRecord.self, configurations: configuration)
    }

    #if DEBUG
    private static func seedDeskRoom(in context: ModelContext) throws {
        let floor = FloorUnit(name: "一层")
        let room = RoomUnit(name: "主卧", kind: .bedroom, floorID: floor.id, x: 0, y: 0, width: 6, depth: 5)
        let desk = FurniturePlacement(roomID: room.id, kind: .desk, x: 3.85, z: 1.25)
        let template = SpaceTemplate(id: "ui-test-desk", title: "我的家", subtitle: "", kind: .home, homeStyle: .apartment,
            layout: HabitatLayout(rooms: [room], floors: [floor], furniture: [desk]))
        let habitat = HabitatRecord(name: template.title, template: template)
        context.insert(habitat)
        if ProcessInfo.processInfo.arguments.contains("--seed-linked-item"), let layout = try? habitat.decodedLayout(),
           let storedDesk = layout.furniture?.first {
            let item = InventoryRecord(name: "Pending Notebook", habitatID: habitat.id, roomID: storedDesk.roomID, furnitureID: storedDesk.id)
            item.storageSlot = .deskUpper; context.insert(item)
        }
        try context.save()
    }

    private static func seedFrontend(in context: ModelContext) throws {
        let environment = ProcessInfo.processInfo.environment
        guard let before = Data(base64Encoded: environment["FRONTEND_BEFORE"] ?? ""), !before.isEmpty,
              let after = Data(base64Encoded: environment["FRONTEND_AFTER"] ?? ""), !after.isEmpty else { return }
        let home = HabitatRecord(name: "我的小家", template: SetupPlan().template(for: QuickHomeRecipe()))
        context.insert(home)
        let inspiration = InspirationRecord(title: "把桌面中间留给书本", sourceURL: "", imageData: after)
        context.insert(inspiration)
        let record = CaptureRecord(imageData: before)
        var finished = OrganizingSession(kind: .desk, kindConfirmed: true, phase: .working, source: .manual, analyzed: true)
        finished.add(group: .study)
        if let first = finished.stages.first { finished.setStatus(.done, for: first.id) }
        finished.after = after
        finished.phase = .review
        record.sortingData = try JSONEncoder().encode(finished)
        context.insert(record)
        GrowthBalance.reward(record.id, for: finished, in: [home])
        let pending = CaptureRecord(imageData: before)
        var session = OrganizingSession(kind: .desk, kindConfirmed: true, phase: .preview, source: .manual, analyzed: true)
        session.add(group: .daily)
        session.add(group: .study)
        pending.sortingData = try JSONEncoder().encode(session)
        context.insert(pending)
        try context.save()
    }

    private static func seedActivityRouting(in context: ModelContext) throws {
        if let id = UUID(uuidString: "41A9311D-229E-4784-B5FC-8EC37A6AEABB") {
            var session = OrganizingSession(kind: .desk, kindConfirmed: true, phase: .working, source: .manual, analyzed: true)
            session.add(group: .study)
            session.add(group: .daily)
            if let first = session.stages.first { session.setStatus(.done, for: first.id) }
            // Only the requested record has a photo. A newer draft below is deliberately different.
            let photo = ProcessInfo.processInfo.environment["ORGANIZING_TEST_INITIAL"].flatMap { Data(base64Encoded: $0) }
            let capture = CaptureRecord(imageData: photo ?? Data())
            capture.id = id
            capture.sortingData = try JSONEncoder().encode(session)
            context.insert(capture)
        }
        var other = OrganizingSession(kind: .desk, kindConfirmed: true, phase: .working, source: .manual, analyzed: true)
        other.add(group: .care)
        let mostRecent = CaptureRecord(imageData: Data())
        mostRecent.sortingData = try JSONEncoder().encode(other)
        context.insert(mostRecent)
        try context.save()
    }
    #endif
}

#if DEBUG
private enum StorageStartupTestError: Error {
    case simulated
}
#endif

private struct NestTestTypeSize: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.environment(\.dynamicTypeSize, .accessibility2) }
        else { content }
    }
}

private struct DemoModeKey: EnvironmentKey { static let defaultValue = false }
private struct OpenDemoKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    var isDemoAccount: Bool { get { self[DemoModeKey.self] } set { self[DemoModeKey.self] = newValue } }
    var openDemo: () -> Void { get { self[OpenDemoKey.self] } set { self[OpenDemoKey.self] = newValue } }
}
private struct DemoAccountView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var container: ModelContainer?
    @State private var failure: String?
    @State private var demoPreferences = DemoPreferences()

    // Isolate @AppStorage used by nested views, including lighting and profile defaults.
    private final class DemoPreferences {
        let name = "nest.temporaryDemo." + UUID().uuidString
        let store: UserDefaults
        init() { store = UserDefaults(suiteName: name)! }
        deinit { store.removePersistentDomain(forName: name) }
    }
    var body: some View {
        Group {
            if let container {
                NestRootView().modelContainer(container).environment(\.isDemoAccount, true)
                    .defaultAppStorage(demoPreferences.store)
                    .safeAreaInset(edge: .top) {
                        HStack { Text("演示账号 · 与个人数据隔离").font(.caption); Spacer(); Button("退出演示") { dismiss() }.accessibilityIdentifier("exit-demo") }.padding(10).background(.regularMaterial)
                    }
            } else if let failure {
                ContentUnavailableView {
                    Label("演示暂不可用", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: { Button("退出演示") { dismiss() } }
            }
            else { ProgressView("正在准备演示") }
        }.task {
            guard container == nil else { return }
            do {
                let store = try ModelContainer(for: HabitatRecord.self, CaptureRecord.self, InspirationRecord.self, InventoryRecord.self,
                    configurations: ModelConfiguration(isStoredInMemoryOnly: true))
                let context = store.mainContext; context.autosaveEnabled = false
                let home = HabitatRecord(name: "栖栖的小家", template: QuickHomeRecipe().makeTemplate())
                var layout = try home.decodedLayout()
                if let room = layout.rooms.first(where: { $0.kind == .bedroom }) {
                    let desk = FurniturePlacement(roomID: room.id, kind: .desk, name: "窗边书桌", x: 1.2, z: 1.0)
                    let wardrobe = FurniturePlacement(roomID: room.id, kind: .wardrobe, name: "原木衣柜", x: 1.2, z: 3.0)
                    layout.furniture = [desk, wardrobe]; try home.updateLayout(layout)
                    for (index, name) in ["无线耳机", "工作笔记", "充电器", "棉衬衫", "换季围巾", "备用毛巾"].enumerated() {
                        let f = index < 3 ? desk : wardrobe
                        let item = InventoryRecord(name: name, category: index < 3 ? "电子与文具" : "衣物", habitatID: home.id, roomID: room.id, furnitureID: f.id)
                        item.storageSlot = index < 3 ? (index == 2 ? .deskLower : .deskUpper) : (index == 3 ? .wardrobeHanging : .wardrobeShelf1)
                        let art = ["headphones", "notebook", "box", "shirt", "shirt", "box"][index]
                        item.imageData = UIImage(named: "Item-" + art)?.pngData()
                        context.insert(item)
                    }
                    let inspiration = InspirationRecord(title: "桌面只留下常用的", sourceURL: "", note: "每天结束后，给桌面留一点空白。")
                    inspiration.imageData = UIImage(named: "Model-workspace")?.pngData()
                    inspiration.tagsText = "桌面,收纳"; inspiration.organizingHabitatID = home.id; inspiration.organizingFurnitureID = desk.id
                    inspiration.organizingSteps = [OrganizingStep(title: "清出常用物品", completed: true), OrganizingStep(title: "把线材分类放回")]
                    context.insert(inspiration)
                }
                context.insert(home); try context.save(); container = store
            } catch { failure = error.localizedDescription }
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
/// The simulator and Xcode canvas use the same empty home as normal setup.
/// No seed is inserted into either the persistent app store or the UI test store.
@MainActor
enum SpaceDirectoryPreview {
    static var requested: Bool { NestLocal.roomPreview }

    static func makeContainer() throws -> ModelContainer {
        let store = try ModelContainer(for: HabitatRecord.self, CaptureRecord.self, InspirationRecord.self,
                                       InventoryRecord.self, configurations: ModelConfiguration(
                                           isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = store.mainContext
        context.autosaveEnabled = false
        context.insert(HabitatRecord(name: "我的小家", template: QuickHomeRecipe().makeTemplate()))
        try context.save()
        return store
    }
}

extension EnvironmentValues {
    @Entry var startsInRoomDirectory = false
}

#Preview("房间与布局") {
    if let store = try? SpaceDirectoryPreview.makeContainer() {
        NestRootView()
            .modelContainer(store)
            .environment(\.isDemoAccount, true)
            .environment(\.startsInRoomDirectory, true)
            .tint(NestStyle.accent)
    } else {
        ContentUnavailableView("无法打开预览", systemImage: "house")
    }
}
#endif
