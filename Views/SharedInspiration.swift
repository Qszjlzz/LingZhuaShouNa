import SwiftUI
import PhotosUI

enum InspirationMedia: String, CaseIterable, Identifiable, Codable {
    case still = "图片", gallery = "轮播图", video = "视频", live = "Live Photo", text = "文字"
    var id: Self { self }
}

struct MediaOptions: View {
    @Binding var selection: InspirationMedia?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("内容形式", selection: $selection) {
                Text("自动").tag(Optional<InspirationMedia>.none)
                ForEach(InspirationMedia.allCases) { value in Text(value.rawValue).tag(Optional(value)) }
            }.accessibilityIdentifier("collection-format")
            if selection == .video || selection == .live {
                Text("保存原帖链接和静态封面。动态内容请在原帖查看。").font(.footnote).foregroundStyle(NestStyle.muted)
            }
        }
    }
}

struct SharedInspiration: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft = InspirationDraft()
    @State private var images: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var prepare = false
    @State private var failure = false
    @State private var discard = false
    @State private var continuing = false
    private var empty: Bool {
        draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            draft.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.photos.isEmpty
    }
    private var valid: Bool {
        draft.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || LibraryLink.normalizedURL(draft.source) != nil
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    Label("来源链接（选填）", systemImage: "link").font(.subheadline.weight(.medium))
                    TextField("粘贴一条链接", text: $draft.source)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("share-url").padding(15).nestPaperSurface()
                    if !valid { Text("请检查链接，或把分享内容放到下方文字里。").font(.caption).foregroundStyle(NestStyle.berry) }
                    HStack {
                        Text("分享文字").font(.subheadline.weight(.medium))
                        Spacer()
                        PasteButton(payloadType: String.self) { values in
                            if let text = values.first { draft.body = text }
                        }.accessibilityLabel("粘贴分享文字")
                    }
                    TextField("标题、正文或备注", text: $draft.body, axis: .vertical)
                        .lineLimit(3...10).padding(15).nestPaperSurface().accessibilityIdentifier("share-text")
                    if !draft.photos.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(draft.photos) { photo in
                                    Button { draft.photos.removeAll { $0.id == photo.id } } label: {
                                        LibraryThumbnail(data: photo.data, symbol: "photo")
                                            .overlay(alignment: .topTrailing) { Image(systemName: "xmark.circle.fill").symbolRenderingMode(.multicolor) }
                                    }.accessibilityLabel("移除图片")
                                }
                            }
                        }
                    }
                    PhotosPicker(selection: $images, maxSelectionCount: max(1, 20 - draft.photos.count), matching: .images) {
                        Label(loading ? "读取图片中" : "添加图片或封面", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }.disabled(loading || draft.photos.count >= 20).padding(10).nestPaperSurface()
                    MediaOptions(selection: $draft.media).padding(.horizontal, 14).padding(.vertical, 8).nestPaperSurface()
                    Text("先在本机提取链接和文字，确认时可按需获取公开网页预览。").font(.footnote).foregroundStyle(NestStyle.muted)
                    Button("解析并预览", systemImage: "doc.text.magnifyingglass") {
                        draft.parseSharedText()
                        prepare = true
                    }.buttonStyle(NestPrimaryButton()).disabled(empty || !valid || loading).accessibilityIdentifier("parse-share")
                    Button("手动填写", systemImage: "pencil") { prepare = true }
                        .buttonStyle(NestSecondaryButton()).disabled(loading)
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.scrollDismissesKeyboard(.interactively).background { NestWarmBackdrop() }
                .navigationTitle("分享导入").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { if empty { dismiss() } else { discard = true } }
                    }
                }
                .sheet(isPresented: $prepare, onDismiss: { if continuing { dismiss() } }) {
                    InspirationEditorView(startingDraft: draft) { continuing = true }
                }
                .task(id: images) {
                    guard !images.isEmpty else { return }
                    loading = true
                    defer { loading = false }
                    do {
                        for image in images where draft.photos.count < 20 {
                            guard let data = try await image.loadTransferable(type: Data.self), let bytes = LibraryImageData.downsample(data)
                            else { failure = true; continue }
                            try Task.checkCancellation()
                            draft.photos.append(.init(data: bytes))
                        }
                    } catch is CancellationError { } catch { failure = true }
                    images = []
                }
                .alert("部分图片无法读取，已添加的图片仍保留", isPresented: $failure) { Button("知道了", role: .cancel) {} }
                .confirmationDialog("放弃这次导入？", isPresented: $discard, titleVisibility: .visible) {
                    Button("放弃导入", role: .destructive) { dismiss() }
                    Button("继续填写", role: .cancel) {}
                }
        }.interactiveDismissDisabled(!empty || loading)
    }
}

extension InspirationDraft {
    mutating func parseSharedText() {
        if source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            source = InspirationInput.firstURL(in: body)?.absoluteString ?? ""
        }
        if let shared = InspirationInput.sharedNote(in: body) {
            if title.isEmpty { title = shared.title }
            if author.isEmpty { author = shared.author }
        } else if title.isEmpty {
            let words = body.replacingOccurrences(of: source, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            title = String((words.split(whereSeparator: \.isNewline).first ?? "").prefix(42))
        }
        if media == nil {
            media = photos.isEmpty ? (source.isEmpty ? .text : nil) : (photos.count > 1 ? .gallery : .still)
        }
        status = "已在本机整理分享内容，请核对后保存。"
    }
}
