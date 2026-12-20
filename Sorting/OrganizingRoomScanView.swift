import AVFoundation
import RoomPlan
import SwiftUI

struct OrganizingRoomScanView: View {
    let kind: OrganizingKind
    let onSelect: (OrganizingSurfaceMeasurement) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var scan = OrganizingRoomScanner()
    @State private var requestingCamera = false
    @State private var cameraDenied = false

    var body: some View {
        NavigationStack {
            Group {
                if scan.phase == .scanning || scan.phase == .processing {
                    RoomCaptureSurface(scanner: scan)
                        .overlay(alignment: .bottom) {
                            VStack(spacing: 10) {
                                if scan.phase == .processing {
                                    ProgressView("正在读取家具尺寸…")
                                } else {
                                    Text("缓慢沿家具和相邻墙面移动。").font(.footnote)
                                    Button("完成扫描", systemImage: "checkmark") { scan.finish() }
                                        .buttonStyle(NestPrimaryButton())
                                }
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity)
                            .nestPaperSurface(cornerRadius: 20)
                            .padding(16)
                        }
                        .task(id: scan.phase == .processing) {
                            guard scan.phase == .processing else { return }
                            do { try await Task.sleep(for: .seconds(35)) }
                            catch { return }
                            scan.processingTimedOut()
                        }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            switch scan.phase {
                            case .ready:
                                if RoomCaptureSession.isSupported {
                                    introduction
                                } else {
                                    ContentUnavailableView("这台设备无法扫描房间", systemImage: "viewfinder",
                                        description: Text("实景扫描需要支持 RoomPlan 的激光雷达设备。可以继续用照片和手动确认空位。"))
                                        .accessibilityIdentifier("room-scan-unavailable")
                                    returnToPhoto
                                }
                            case .result(let surfaces):
                                scanResults(surfaces)
                            case .failed(let explanation):
                                ContentUnavailableView("没有完成扫描", systemImage: "viewfinder",
                                                       description: Text(explanation))
                                retryScan.buttonStyle(NestPrimaryButton())
                                returnToPhoto
                            case .scanning, .processing:
                                EmptyView()
                            }
                        }.padding(22)
                    }
                }
            }
            .background { NestWarmBackdrop() }
            .navigationTitle("实景测量").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { scan.cancel(); dismiss() }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { scan.interrupt() }
            }
            .onDisappear { scan.cancel() }
            .alert("实景扫描需要相机权限", isPresented: $cameraDenied) {
                Button("打开设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("取消", role: .cancel) { }
            } message: {
                Text("你也可以回到照片整理，手动确认可用位置。")
            }
        }.tint(NestStyle.actionTint)
    }

    private var returnToPhoto: some View {
        Button("返回照片整理") { dismiss() }
            .buttonStyle(NestSecondaryButton())
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("room-scan-return-to-photo")
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "viewfinder").font(.system(.largeTitle)).foregroundStyle(NestStyle.moss)
            Text("量一下要整理的家具").font(.title2.weight(.semibold)).foregroundStyle(NestStyle.ink)
            Text("环绕拍摄桌子或收纳柜，选中你正在整理的那件。灵爪收纳会把估测尺寸存进本次整理，复用摆法时可以对比。")
            Text("请关好抽屉和柜门。扫描结果只提供家具外部尺寸。")
                .font(.footnote)
            Button("开始扫描", systemImage: "viewfinder") { requestCamera() }
                .buttonStyle(NestPrimaryButton()).disabled(requestingCamera)
                .accessibilityIdentifier("room-scan-start")
        }.foregroundStyle(NestStyle.muted)
    }

    private func scanResults(_ surfaces: [OrganizingSurfaceMeasurement]) -> some View {
        let compatible = surfaces.filter { $0.supports(kind) }
        return VStack(alignment: .leading, spacing: 12) {
            if compatible.isEmpty {
                ContentUnavailableView("没扫描到可用的家具", systemImage: "ruler",
                    description: Text("保持光线明亮，让家具轮廓完整入镜。"))
            } else {
                if let room = compatible.first?.room { Text(room.summary).font(.footnote) }
                Text("选择这次整理的家具").font(.title2.weight(.semibold)).foregroundStyle(NestStyle.ink)
                Text("尺寸为宽 × 深的估测值，使用前请核对实际空位。")
                    .font(.footnote).foregroundStyle(NestStyle.muted)
                ForEach(compatible) { surface in
                    Button { onSelect(surface); dismiss() } label: {
                        HStack {
                            Label(surface.category.title, systemImage: "ruler")
                            Spacer()
                            Text(surface.formatted).monospacedDigit()
                        }.padding(14).frame(minHeight: 48)
                            .foregroundStyle(NestStyle.ink)
                            .nestPaperSurface(cornerRadius: 16)
                            .contentShape(.rect)
                    }.buttonStyle(.plain)
                }
            }
            if compatible.isEmpty {
                retryScan.buttonStyle(NestPrimaryButton())
            } else {
                retryScan.buttonStyle(NestSecondaryButton())
            }
            returnToPhoto
        }
    }

    private var retryScan: some View {
        Button("重新扫描", systemImage: "arrow.clockwise") { requestCamera() }
            .disabled(requestingCamera)
    }

    private func requestCamera() {
        guard RoomCaptureSession.isSupported, !requestingCamera else { return }
        requestingCamera = true
        Task { @MainActor in
            defer { requestingCamera = false }
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                scan.start()
            case .notDetermined:
                if await AVCaptureDevice.requestAccess(for: .video) { scan.start() }
                else { cameraDenied = true }
            default:
                cameraDenied = true
            }
        }
    }
}

@MainActor @Observable final class OrganizingRoomScanner: NSObject, RoomCaptureViewDelegate {
    enum Phase: Equatable {
        case ready, scanning, processing
        case result([OrganizingSurfaceMeasurement])
        case failed(String)
    }

    var phase: Phase = .ready
    weak var view: RoomCaptureView?
    var receivingResults = false

    override init() { super.init() }
    nonisolated required init?(coder: NSCoder) { return nil }
    nonisolated func encode(with coder: NSCoder) {}

    func start() { phase = .scanning }

    func attach(_ view: RoomCaptureView) {
        self.view = view
        view.delegate = self
        var configuration = RoomCaptureSession.Configuration()
        configuration.isCoachingEnabled = true
        view.captureSession.run(configuration: configuration)
    }

    func finish() {
        guard phase == .scanning, let view else { return }
        receivingResults = true
        phase = .processing
        view.captureSession.stop(pauseARSession: true)
    }

    func detach(_ removing: RoomCaptureView) {
        removing.delegate = nil
        if view === removing { view = nil }
        if phase == .scanning { removing.captureSession.stop(pauseARSession: true) }
    }

    func interrupt() {
        guard phase == .scanning || phase == .processing else { return }
        cancel()
        phase = .failed("扫描已暂停。回来后可以重新扫描，已保存的整理进度仍保留。")
    }

    func processingTimedOut() {
        guard phase == .processing else { return }
        cancel()
        phase = .failed("等了一会儿还没有读到尺寸。可以重试，也可以回到照片继续整理。")
    }

    func cancel() {
        receivingResults = false
        if let view { detach(view) }
    }

    nonisolated func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        if error != nil {
            Task { @MainActor [weak self] in self?.fail() }
            return false
        }
        return true
    }

    nonisolated func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        let objects = processedResult.objects.filter { $0.confidence != .low }
        let summary = RoomStructureSummary(walls: processedResult.walls.count, doors: processedResult.doors.count,
            windows: processedResult.windows.count, openings: processedResult.openings.count,
            tables: objects.filter { if case .table = $0.category { return true }; return false }.count,
            storage: objects.filter { if case .storage = $0.category { return true }; return false }.count)
        let applicable = objects.compactMap { object -> OrganizingSurfaceMeasurement? in
            let category: OrganizingSurfaceMeasurement.Category
            switch object.category {
            case .table: category = .table
            case .storage: category = .storage
            default: return nil
            }
            return .init(id: object.identifier, category: category, width: Double(object.dimensions.x), depth: Double(object.dimensions.z),
                         height: Double(object.dimensions.y), room: summary)
        }.sorted { $0.area > $1.area }
        let didFail = error != nil
        Task { @MainActor [weak self] in
            guard let self, receivingResults else { return }
            receivingResults = false
            if didFail { phase = .failed("换个角度，确保家具和墙面完整入镜，然后重试。") }
            else { phase = .result(applicable) }
        }
    }

    private func fail() {
        guard phase == .processing || phase == .scanning else { return }
        receivingResults = false
        phase = .failed("换个角度，确保家具和墙面完整入镜，然后重试。")
    }
}

private struct RoomCaptureSurface: UIViewRepresentable {
    let scanner: OrganizingRoomScanner
    func makeCoordinator() -> OrganizingRoomScanner { scanner }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        scanner.attach(view)
        return view
    }

    func updateUIView(_ view: RoomCaptureView, context: Context) { }

    static func dismantleUIView(_ uiView: RoomCaptureView, coordinator: OrganizingRoomScanner) {
        coordinator.detach(uiView)
    }
}
