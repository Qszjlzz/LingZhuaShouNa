import SwiftData
import SwiftUI

/// Item capture is deliberately separate from an organizing session. Opening a preview never creates an item.
struct CaptureLibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var photos: [CaptureRecord]
    @State private var errorMessage: String?
    @State private var previewPhoto: CaptureRecord?
    @State private var selected: ItemPhoto?
    @State private var purpose: Bool = ProcessInfo.processInfo.arguments.contains("--sorting-test")
    @State private var manual = false
    @State private var placement = InventoryPlacement()
    @State private var choosingPosition = false
    @State private var showLibrary = false
    @State private var help = false
    @Binding var startOrganizing: Bool

    init(startOrganizing: Binding<Bool> = .constant(false)) { _startOrganizing = startOrganizing }

    private var organizingRecords: [CaptureRecord] {
        photos.filter { $0.sortingData != nil || ProcessInfo.processInfo.arguments.contains("--legacy-sorting") }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { bounds in
                ScrollView {
                    VStack(spacing: 16) {
                        Picker("拍照用途", selection: $purpose) {
                            Text("记物品").tag(false)
                            Text("整理空间").tag(true)
                        }.pickerStyle(.segmented).accessibilityIdentifier("capture-purpose")
                        if !purpose {
                            Button { choosingPosition = true } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "mappin.and.ellipse").foregroundStyle(NestStyle.berry)
                                    Text(placement.isEmpty ? "暂未绑定位置" : placement.location)
                                    Image(systemName: "chevron.right").font(.caption)
                                }.font(.subheadline).frame(maxWidth: .infinity, minHeight: 44).nestPaperSurface()
                            }.buttonStyle(NestSpringButton()).accessibilityIdentifier("capture-position")
                        }
                        if purpose && !organizingRecords.isEmpty {
                            Text("今天想整理哪里？").font(NestStyle.title).frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            illustration(height: bounds.size.height)
                        }
                        OrganizingPhotoControls(subject: purpose ? "空间" : "单件", action: accept)
                        if purpose { recent }
                        else {
                            Button("手动录入", systemImage: "pencil") { manual = true }
                                .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("capture-manual")
                        }
                    }.foregroundStyle(NestStyle.ink)
                        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 28)
                        .frame(maxWidth: 580).frame(maxWidth: .infinity)
                }.scrollBounceBehavior(.basedOnSize)
            }
            .background { NestWarmBackdrop() }
            .navigationTitle("拍照").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("照片库", systemImage: "photo.stack") { showLibrary = true }
                        .accessibilityIdentifier("photo-library")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("拍照提示", systemImage: "info.circle") { help = true }
                }
            }
            .navigationDestination(isPresented: $showLibrary) { PhotoArchive() }
            .sheet(isPresented: $manual) {
                ItemEditorView(habitatID: placement.habitat, roomID: placement.room, furnitureID: placement.furniture,
                               storageSlot: placement.slot, location: placement.location)
            }
            .sheet(isPresented: $choosingPosition) { PlacementPicker(original: placement) { placement = $0 } }
            .sheet(item: $selected) { input in PhotoToItem(input: input, placement: placement) }
            .sheet(item: $previewPhoto) { photo in OrganizingEntryView(photo: photo) }
            .alert("拍照提示", isPresented: $help) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(purpose ? "拍全桌面、柜子或抽屉，尽量让收纳位置和物品同时入镜。" : "让一件物品完整入镜，背景尽量简单。可以先选位置，识别后再核对名称。")
            }
            .alert("照片没有保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
            .onChange(of: startOrganizing, initial: true) { _, requested in
                if requested { purpose = true; showLibrary = false; startOrganizing = false }
            }
            .task {
                #if DEBUG
                let arguments = ProcessInfo.processInfo.arguments
                if arguments.contains("--ui-testing") && arguments.contains("--guide-screens") { previewPhoto = photos.first }
                #endif
            }
        }
    }

    private func illustration(height: CGFloat) -> some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 30).fill(RadialGradient(colors: [NestStyle.paper, NestStyle.sand], center: .center, startRadius: 20, endRadius: 260))
                ModelIllustration(name: purpose ? "Model-workspace" : "Item-headphones").padding(22)
                Image(systemName: "viewfinder").resizable().foregroundStyle(NestStyle.honey.opacity(0.38))
                    .fontWeight(.ultraLight).padding(14).accessibilityHidden(true)
            }.frame(height: max(154, min(purpose ? 330 : 292, height - (purpose ? 355 : 485))))
            if purpose {
                Text("拍全这一处，先从一张桌面或一层柜子开始。").font(.subheadline).foregroundStyle(NestStyle.muted)
            } else {
                Button("用示例图试一试", systemImage: "sparkles") {
                    if let data = UIImage(named: "Item-headphones")?.pngData() {
                        selected = ItemPhoto(data: data, example: true)
                    }
                }.buttonStyle(NestSpringButton()).font(.subheadline).foregroundStyle(NestStyle.honey)
                    .frame(minHeight: 44).accessibilityIdentifier("try-item-photo")
            }
        }
    }

    @ViewBuilder private var recent: some View {
        if !organizingRecords.isEmpty {
            Text("我的整理").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            LazyVStack(spacing: 9) {
                ForEach(organizingRecords) { photo in
                    Button { previewPhoto = photo } label: { OrganizingRecordRow(photo: photo) }
                        .buttonStyle(.plain).accessibilityIdentifier("sort-photo")
                }
            }
        }
    }

    private func accept(_ data: Data) {
        if !purpose { selected = ItemPhoto(data: data); return }
        do { previewPhoto = try CaptureRecord.insertPhoto(data, in: context) }
        catch { errorMessage = "照片还没存好，请重试。" }
    }
}

struct ItemPhoto: Identifiable {
    var id = UUID()
    let data: Data
    var example = false
    var savedID: UUID?
}

struct PhotoToItem: View {
    let input: ItemPhoto
    var placement = InventoryPlacement()
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var inspecting = false
    @State private var editing = false
    @State private var candidates: [Sighting] = []
    @State private var note: String?
    @State private var selected: Sighting?
    @State private var manualName = ""
    @State private var sticker = false
    @State private var data: Data?
    @State private var analyzing = false
    @State private var attempt = 0
    @State private var recognitionOptions = false
    @State private var stickerResult: StickerResult?
    @State private var saved = false
    @State private var failure = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    preview(input.data)
                    if analyzing {
                        ProgressView("正在本机识别")
                    } else {
                        Button("识别并核对", systemImage: "viewfinder") { inspecting = true }
                            .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("photo-recognize")
                        Text(input.example ? "示例图片 · 已提供物品名称" : "本机识别 · 原照不上传")
                            .font(.footnote).foregroundStyle(NestStyle.muted)
                        Button("手动录入", systemImage: "pencil") { editing = true }
                            .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("photo-manual")
                        if input.savedID == nil {
                            Button("只保留照片", systemImage: "photo") { keep() }
                                .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("photo-keep")
                        }
                    }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("照片预览").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(input.savedID == nil ? "重拍" : "取消") { dismiss() } } }
                .navigationDestination(isPresented: $inspecting) { review }
                .alert("照片没有保存，请重试", isPresented: $failure) { Button("知道了", role: .cancel) {} }
        }
        .sheet(isPresented: $editing, onDismiss: { if saved { dismiss() } }) {
            ItemEditorView(habitatID: placement.habitat, roomID: placement.room, furnitureID: placement.furniture,
                           storageSlot: placement.slot, location: placement.location, imageData: data ?? input.data,
                           suggestedName: manualName, sourceCapture: input.savedID ?? input.id,
                           originalPhoto: input.savedID == nil ? input.data : nil, onSaved: { saved = true })
        }
    }

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                preview(data ?? input.data)
                if analyzing { ProgressView("正在本机识别") }
                if let note { Text(note).font(.subheadline).foregroundStyle(NestStyle.muted) }
                ForEach(candidates) { candidate in
                    Button {
                        selected = candidate; manualName = candidate.name; data = nil
                    } label: {
                        HStack {
                            Text(candidate.name)
                            Spacer()
                            if selected?.id == candidate.id { Image(systemName: "checkmark.circle.fill") }
                        }.padding(16).nestPaperSurface()
                    }.buttonStyle(NestSpringButton())
                }
                TextField("请核对物品名称", text: $manualName).padding(16).nestPaperSurface()
                    .accessibilityIdentifier("recognized-name")
                Button("调整贴纸", systemImage: "wand.and.stars") { sticker = true }
                    .buttonStyle(NestPrimaryButton()).disabled(analyzing).accessibilityIdentifier("sticker-open")
                Button("使用原图") { useOriginal() }
                    .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("use-original")
                    .disabled(analyzing)
                PhotoRecoveryButton(title: "识别有误", identifier: "photo-recovery", presented: $recognitionOptions,
                                    retry: retryRecognition, manual: useOriginal, keep: keep)
                    .disabled(analyzing)
            }.padding(20).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }.navigationTitle("识别结果").navigationBarTitleDisplayMode(.inline)
            .task(id: attempt) { await recognize() }
            .sheet(isPresented: $sticker, onDismiss: completeSticker) {
                StickerStudio(input: input, box: selected?.box) { stickerResult = $0 }
            }
    }

    private func useOriginal() {
        data = nil
        editing = true
    }

    private func retryRecognition() {
        candidates = []
        selected = nil
        note = nil
        attempt += 1
    }

    // Wait until the sticker sheet has closed before presenting the editor.
    private func completeSticker() {
        defer { stickerResult = nil }
        switch stickerResult {
        case .apply(let bytes): data = bytes; editing = true
        case .keepOriginal: keep()
        case nil: break
        }
    }

    private func preview(_ bytes: Data) -> some View {
        RoundedRectangle(cornerRadius: 26).fill(NestStyle.sand)
            .aspectRatio(1.14, contentMode: .fit)
            .overlay {
                if let image = UIImage(data: bytes) {
                    Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 20))
                }
            }.clipShape(.rect(cornerRadius: 26))
    }

    private func keep() {
        guard input.savedID == nil else { dismiss(); return }
        let value = CaptureRecord(imageData: input.data)
        context.insert(value)
        do { try context.save(); dismiss() }
        catch { context.rollback(); failure = true }
    }
    private func recognize() async {
        guard candidates.isEmpty && note == nil else { return }
        if input.example {
            if manualName.isEmpty { manualName = "无线耳机" }
            note = "这是示例图，名称可以修改。"
            return
        }
        analyzing = true
        defer { analyzing = false }
        do {
            let scan = try await RoomLens.shared.analyze(input.data)
            guard !Task.isCancelled else { return }
            candidates = scan.objects
            selected = scan.objects.first
            if manualName.isEmpty { manualName = selected?.name ?? "" }
            if candidates.isEmpty {
                note = "没能确定物品名称，可以手动填写。"
                recognitionOptions = true
            }
        } catch {
            guard !Task.isCancelled else { return }
            note = "暂时无法识别，可以用原图继续填写。"
            recognitionOptions = true
        }
    }
}

private struct PhotoRecoveryButton: View {
    let title: String
    let identifier: String
    @Binding var presented: Bool
    let retry: () -> Void
    let manual: () -> Void
    let keep: () -> Void

    var body: some View {
        Button { presented = true } label: {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.honey)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(NestSpringButton())
        .accessibilityIdentifier(identifier)
        .confirmationDialog(title, isPresented: $presented, titleVisibility: .visible) {
            Button("再试一次", action: retry)
            Button("手动继续", action: manual)
            Button("保留原图，稍后处理", action: keep)
            Button("取消", role: .cancel) {}
        } message: {
            Text("可以用原图继续填写，或把原图存到照片库。")
        }
    }
}

private enum StickerResult {
    case apply(Data)
    case keepOriginal
}

private struct StickerStudio: View {
    let input: ItemPhoto
    let box: CGRect?
    let finish: (StickerResult) -> Void
    @State private var attempt = 0
    @State private var imageOptions = false
    @Environment(\.dismiss) private var dismiss
    @State private var cutout: Data?
    @State private var scale = 1.0
    @State private var original = false
    @State private var loading = true
    @State private var error = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    ZStack {
                        Canvas { graphics, size in
                            for row in 0...Int(size.height / 15) {
                                for col in 0...Int(size.width / 15) where (row + col).isMultiple(of: 2) {
                                    let rect = CGRect(x: col * 15, y: row * 15, width: 15, height: 15)
                                    graphics.fill(Path(rect), with: .color(NestStyle.border))
                                }
                            }
                        }.background(NestStyle.paper)
                        if let image = UIImage(data: original ? input.data : cutout ?? input.data) {
                            Image(uiImage: image).resizable().scaledToFit().scaleEffect(original ? 1 : scale * 0.88)
                        }
                        if loading { ProgressView("正在提取主体").padding(16).nestPaperSurface() }
                    }.aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 24))
                    if error {
                        Text("没有分离出主体，可以保留原图或换一张照片。").foregroundStyle(NestStyle.muted)
                    } else {
                        HStack {
                            Text("缩放")
                            Slider(value: $scale, in: 0.5...1.8).accessibilityLabel("贴纸缩放")
                            Text(scale, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                        }.disabled(original || loading)
                        Picker("图片形式", selection: $original) {
                            Text("贴纸预览").tag(false)
                            Text("保留原图").tag(true)
                        }.pickerStyle(.segmented)
                    }
                    Button("使用图片") { save() }.buttonStyle(NestPrimaryButton())
                        .disabled(loading).accessibilityIdentifier("sticker-apply")
                    PhotoRecoveryButton(title: "图片有误", identifier: "sticker-recovery", presented: $imageOptions, retry: {
                        attempt += 1
                    }, manual: {
                        finish(.apply(input.data)); dismiss()
                    }, keep: {
                        finish(.keepOriginal); dismiss()
                    }).disabled(loading)
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("调整贴纸").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .task(id: attempt) {
                    loading = true
                    error = false
                    original = false
                    defer { loading = false }
                    if input.example { cutout = input.data; return }
                    do {
                        let result = try await RoomLens.shared.sticker(input.data, box: box ?? CGRect(x: 0, y: 0, width: 1, height: 1))
                        guard !Task.isCancelled else { return }
                        cutout = result
                    } catch {
                        guard !Task.isCancelled else { return }
                        original = true
                        self.error = true
                        imageOptions = true
                    }
                }
        }
    }

    private func save() {
        if original { finish(.apply(input.data)); dismiss(); return }
        guard let cutout, let image = UIImage(data: cutout) else { error = true; original = true; return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let edge: CGFloat = 1000
        let ratio = edge / max(image.size.width, image.size.height) * 0.88 * scale
        let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        let frame = CGRect(x: (edge-size.width)/2, y: (edge-size.height)/2, width: size.width, height: size.height)
        let output = UIGraphicsImageRenderer(size: CGSize(width: edge, height: edge), format: format).pngData { _ in image.draw(in: frame) }
        finish(.apply(output))
        dismiss()
    }
}

struct PhotoArchive: View {
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var photos: [CaptureRecord]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var preview: ItemPhoto?
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                OrganizingPhotoControls(subject: "单件") { preview = ItemPhoto(data: $0) }
                if photos.isEmpty {
                    NestLibraryEmptyState(title: "还没有保留的照片", detail: "拍照后可以只保留照片，稍后再录物品。", symbol: "photo", actionTitle: "返回拍照", embedded: true) { dismiss() }
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: type.isAccessibilitySize ? 1 : 2), spacing: 12) {
                        ForEach(photos) { photo in
                            NavigationLink { PhotoRecordDetail(photo: photo) } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Color.clear.aspectRatio(1, contentMode: .fit).overlay {
                                        if let image = LibraryImageData.thumbnail(photo.imageData, maxPixel: 530) {
                                            Image(uiImage: image).resizable().scaledToFit()
                                        } else { Image(systemName: "photo") }
                                    }.background(NestStyle.sand, in: .rect(cornerRadius: 14)).clipShape(.rect(cornerRadius: 14))
                                    Text(photo.sortingData == nil ? "物品照片" : "空间整理").font(.headline)
                                    Text(photo.createdAt, format: .dateTime.month().day().hour().minute())
                                        .font(.caption).foregroundStyle(NestStyle.muted)
                                }.padding(10).nestPaperSurface()
                            }.buttonStyle(NestSpringButton()).accessibilityIdentifier("photo-record-\(photo.id)")
                        }
                    }
                }
            }.padding(20).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }.navigationTitle("照片库").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $preview) { PhotoToItem(input: $0) }
    }
}

struct PhotoRecordDetail: View {
    let photo: CaptureRecord
    @Query private var items: [InventoryRecord]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var converting = false
    @State private var organizing = false
    @State private var failed = false
    private var linked: [InventoryRecord] { items.filter { $0.sourceCaptureID == photo.id } }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let image = UIImage(data: photo.imageData) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 350).frame(maxWidth: .infinity)
                        .background(NestStyle.sand).clipShape(.rect(cornerRadius: 24))
                }
                Text(photo.createdAt, format: .dateTime.year().month().day().hour().minute()).font(.subheadline)
                if photo.sortingData != nil {
                    Button("打开整理记录", systemImage: "sparkles") { organizing = true }.buttonStyle(NestPrimaryButton())
                }
                ForEach(linked) { item in
                    NavigationLink { ItemDetailView(record: item) } label: {
                        HStack {
                            LibraryThumbnail(data: item.imageData, symbol: "shippingbox")
                            Text(item.name).font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }.padding(12).nestPaperSurface()
                    }.buttonStyle(NestSpringButton()).accessibilityIdentifier("photo-linked-\(item.id)")
                }
                Button("转为物品", systemImage: "shippingbox") { converting = true }
                    .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("photo-convert")
                Button("删除照片", role: .destructive) { confirmDelete = true }.frame(minHeight: 44)
            }.padding(20)
        }.background { NestWarmBackdrop() }.navigationTitle("照片详情").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $converting) { PhotoToItem(input: ItemPhoto(data: photo.imageData, savedID: photo.id)) }
            .sheet(isPresented: $organizing) { OrganizingEntryView(photo: photo) }
            .confirmationDialog("删除这张照片？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("确认删除", role: .destructive) {
                    let id = photo.id
                    for item in linked { item.sourceCaptureID = nil }
                    context.delete(photo)
                    do { try context.save(); OrganizingLiveActivity.hide(id); dismiss() }
                    catch { context.rollback(); failed = true }
                }
            } message: {
                Text(photo.sortingData == nil ? "已录入的物品和物品图片会保留。" : "与照片一起保存的整理进度也将删除。已录入的物品和收藏会保留。")
            }
            .alert("删除没有完成，原记录仍在", isPresented: $failed) { Button("知道了", role: .cancel) {} }
    }
}
