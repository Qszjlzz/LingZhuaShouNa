import AVFoundation
import Foundation
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Old arrangements remain editable with their original controls.
struct OrganizingEntryView: View {
    let photo: CaptureRecord
    var target: OrganizingTarget? = nil
    var reference: InspirationRecord? = nil

    var body: some View {
        if forceLegacy || photo.sortingData.flatMap({ try? JSONDecoder().decode(SortingPlan.self, from: $0) }) != nil {
            SortingView(photo: photo)
        } else {
            OrganizingJourneyView(photo: photo, initialTarget: target, reference: reference)
        }
    }

    private var forceLegacy: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--ui-testing") && (arguments.contains("--legacy-sorting") || arguments.contains("--guide-screens"))
        #else
        return false
        #endif
    }
}

struct OrganizingStartView: View {
    var target: OrganizingTarget? = nil
    var reference: InspirationRecord? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var photos: [CaptureRecord]
    @State private var selected: CaptureRecord?
    @State private var conditions = OrganizingConditions()
    @State private var expanded = false
    @State private var error: String?

    private var drafts: [CaptureRecord] {
        photos.filter { photo in
            guard let session = OrganizingSession.read(photo.sortingData), session.isActive else { return false }
            if let target { return session.target?.id == target.id }
            if let reference { return session.reference?.collectionID == reference.id }
            return false
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(reference?.title ?? target?.title ?? "从照片开始")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                        Text(reference == nil
                             ? "拍全要整理的地方，让物品和周围的空位都入镜。"
                             : "拍下想整理的地方，看看这份摆法怎么用。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let picture = reference?.imageData {
                        OrganizingMarkedPhoto(data: picture, label: "收藏参考图", maxHeight: 230)
                    }
                    OrganizingPhotoControls(subject: target?.kind.rawValue ?? "空间",
                        role: reference == nil ? .initial : .reuse, action: create)
                    DisclosureGroup("整理偏好与其他要求", isExpanded: $expanded) {
                        ConditionFields(value: $conditions).padding(.top, 16)
                    }.padding(16).nestPaperSurface().accessibilityIdentifier("start-conditions")
                    if !drafts.isEmpty {
                        Text("继续整理").font(.headline)
                        ForEach(drafts) { photo in
                            Button { selected = photo } label: {
                                OrganizingRecordRow(photo: photo)
                            }.buttonStyle(.plain).accessibilityIdentifier("organizing-continue-draft")
                        }
                    }
                }.padding(22)
            }
            .background { NestWarmBackdrop() }
            .navigationTitle(reference == nil ? "整理这里" : "用到我的空间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .sheet(item: $selected) { photo in
                OrganizingEntryView(photo: photo, target: target, reference: reference)
            }
            .alert("没有保存照片", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    private func create(_ data: Data) {
        do { selected = try CaptureRecord.insertPhoto(data, in: context, target: target, reference: reference, conditions: conditions) }
        catch { self.error = "照片没有保存，请重试。你的其他记录还在。" }
    }
}

extension CaptureRecord {
    @MainActor static func insertPhoto(_ data: Data, in context: ModelContext, target: OrganizingTarget? = nil,
                                       reference: InspirationRecord? = nil, conditions: OrganizingConditions? = nil) throws -> CaptureRecord {
        let record = CaptureRecord(imageData: data)
        var draft = OrganizingSession(target: target, kind: target?.kind ?? .corner,
                                      kindConfirmed: target?.furnitureID != nil,
                                      reference: reference.map { OrganizingReference(collection: $0) })
        if let conditions, !conditions.isEmpty { draft.setConditions(conditions) }
        record.sortingData = try JSONEncoder().encode(draft)
        context.insert(record)
        do {
            try context.save()
            return record
        } catch {
            context.rollback()
            throw error
        }
    }
}

struct OrganizingPhotoControls: View {
    enum Role: String { case initial = "INITIAL", reuse = "REUSE", after = "AFTER", supplement = "SUPPLEMENT" }
    var subject = "空间"
    var captureTitle = "拍一张"
    var albumTitle = "从相册选"
    var role: Role = .initial
    let action: (Data) -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selected: PhotosPickerItem?
    @State private var choosingFile = false
    @State private var importedURL: URL?
    @State private var showCamera = false
    @State private var showPermission = false
    @State private var loading = false
    @State private var readError = false
    @State private var cameraResult: Data?
    private var hasCamera: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if simulatedDenial { return true }
        #endif
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }
    #if DEBUG && targetEnvironment(simulator)
    private var simulatedDenial: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--ui-testing") && arguments.contains("--test-camera-denied")
    }
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                if hasCamera {
                    Button(action: requestCamera) {
                        Label(captureTitle, systemImage: "camera.fill")
                    }.buttonStyle(NestPrimaryButton()).disabled(loading)
                        .accessibilityIdentifier("take-photo")
                }
                if hasCamera { album.buttonStyle(NestSecondaryButton()) }
                else { album.buttonStyle(NestPrimaryButton()) }
            }
            Button("从文件选图", systemImage: "folder") { choosingFile = true }
                .font(.subheadline.weight(.medium)).frame(minHeight: 44).disabled(loading)
                .accessibilityIdentifier("organizing-import-file")
            #if DEBUG
            if let data = testPhoto {
                Button("使用测试照片") {
                    if let processed = LibraryImageData.downsample(data) { action(processed) }
                    else { readError = true }
                }.buttonStyle(.bordered).accessibilityIdentifier("organizing-test-photo")
            }
            #endif
            if !hasCamera {
                Text("这台设备没有可用相机，可以从相册选择。").font(.caption).foregroundStyle(.secondary)
            }
            if loading { ProgressView("正在读取照片…") }
        }
        .fullScreenCover(isPresented: $showCamera, onDismiss: acceptCameraResult) {
            GuidedCamera(subject: subject) { image in
                if let image {
                    cameraResult = image.jpegData(compressionQuality: 0.91).flatMap(LibraryImageData.downsample)
                    if cameraResult == nil { readError = true }
                }
                showCamera = false
            }.ignoresSafeArea()
        }
        .alert("需要相机权限", isPresented: $showPermission) {
            Button("打开设置") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            Button("取消", role: .cancel) {}
        } message: { Text("可以在设置里允许相机，也可以直接从相册选择。") }
        .alert("没有读到照片", isPresented: $readError) {
            Button("知道了", role: .cancel) {}
        } message: { Text("请选一张能打开的图片。如果原图在 iCloud，请先联网下载，或从文件选一张本机照片。") }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url): importedURL = url
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled { readError = true }
            }
        }
        .task(id: importedURL) {
            guard let url = importedURL else { return }
            loading = true
            defer { importingFinished() }
            let photo = await LibraryImageData.readFile(url)
            guard !Task.isCancelled else { return }
            if let photo { action(photo) } else { readError = true }
        }
        .task(id: selected) {
            guard let item = selected else { return }
            loading = true
            defer { loading = false }
            do {
                guard let raw = try await item.loadTransferable(type: Data.self),
                      let data = LibraryImageData.downsample(raw) else {
                    readError = true
                    selected = nil
                    return
                }
                try Task.checkCancellation()
                selected = nil
                action(data)
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { readError = true; selected = nil }
            }
        }
    }

    private var album: some View {
        PhotosPicker(selection: $selected, matching: .images) {
            Label(albumTitle, systemImage: "photo.on.rectangle").frame(maxWidth: .infinity, minHeight: 44)
        }.disabled(loading).accessibilityIdentifier("import-photo")
    }

    private func importingFinished() {
        loading = false
        importedURL = nil
    }

    #if DEBUG
    private var testPhoto: Data? {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("--ui-testing"), process.arguments.contains("--organizing-photo-fixtures") else { return nil }
        return process.environment["ORGANIZING_TEST_\(role.rawValue)"].flatMap { Data(base64Encoded: $0) }
    }

    #endif

    private func acceptCameraResult() {
        guard let data = cameraResult else { return }
        cameraResult = nil
        action(data)
    }

    private func requestCamera() {
        #if DEBUG && targetEnvironment(simulator)
        if simulatedDenial { showPermission = true; return }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: showCamera = true
        case .notDetermined:
            Task {
                if await AVCaptureDevice.requestAccess(for: .video) { showCamera = true }
                else { showPermission = true }
            }
        case .denied, .restricted: showPermission = true
        @unknown default: showPermission = true
        }
    }
}

struct OrganizingRecordRow: View {
    let photo: CaptureRecord
    var session: OrganizingSession? { OrganizingSession.read(photo.sortingData) }

    var body: some View {
        HStack(spacing: 12) {
            if let image = UIImage(data: photo.imageData) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 58, height: 56)
                    .clipShape(.rect(cornerRadius: 12)).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(session?.spaceName ?? "空间照片").font(.subheadline.weight(.semibold)).foregroundStyle(NestStyle.ink)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }.padding(12).nestPaperSurface(cornerRadius: 18)
            .accessibilityElement(children: .combine)
    }

    private var detail: String {
        guard let session else { return photo.createdAt.formatted(.dateTime.month().day().hour().minute()) }
        if session.isPaused { return "已暂停 · \(session.completed) / \(session.stages.count) \(session.unitName)" }
        if session.isFinished { return "已完成 · \(session.completed) \(session.unitName)" }
        if !session.analyzed { return "照片已保存 · 继续生成方案" }
        if session.phase == .preview { return "查看方案" }
        return "已整理 \(session.completed) / \(session.stages.count) \(session.unitName)"
    }
}
