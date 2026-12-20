import UIKit
import SwiftUI
import UniformTypeIdentifiers
import ImageIO

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let content = ShareImportView(context: extensionContext)
        let host = UIHostingController(rootView: content)
        addChild(host); host.view.translatesAutoresizingMaskIntoConstraints = false; self.view.addSubview(host.view)
        NSLayoutConstraint.activate([host.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor), host.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor), host.view.topAnchor.constraint(equalTo: self.view.topAnchor), host.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)])
        host.didMove(toParent: self)
    }
}

private struct SharePhoto: Identifiable { let id = UUID(); let data: Data }

private struct ShareImportView: View {
    let context: NSExtensionContext?
    @State private var text = ""
    @State private var images: [SharePhoto] = []
    @State private var loading = true
    @State private var saving = false
    @State private var message = ""
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("收藏到灵爪收纳", systemImage: "bookmark.fill").font(.title2.bold())
                    Text("先存入待处理，打开灵爪收纳后补标题、标签和喜欢之处。").font(.subheadline).foregroundStyle(.secondary)
                }
                if loading { ProgressView("正在接收分享内容") }
                Section("分享文字或链接") { TextEditor(text: $text).frame(minHeight: 100).accessibilityIdentifier("share-import-text") }
                if !images.isEmpty {
                    Section("已接收 \(images.count) 张图片") {
                        ScrollView(.horizontal) { HStack { ForEach(images) { photo in
                            if let image = UIImage(data: photo.data) { Image(uiImage: image).resizable().scaledToFit().frame(width: 100, height: 120) }
                        } } }
                    }
                }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { context?.completeRequest(returningItems: nil) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("存入待处理") { save() }.disabled(loading || saving || (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty)).accessibilityIdentifier("share-save")
                }
            }
            .tint(Color(red: 0.98, green: 0.53, blue: 0.23))
        }.task { await receive() }
    }
    @MainActor private func receive() async {
        defer { loading = false }
        let items = context?.inputItems as? [NSExtensionItem] ?? []
        var texts: [String] = items.compactMap { $0.attributedContentText?.string }.filter { !$0.isEmpty }
        for provider in items.flatMap({ $0.attachments ?? [] }).prefix(24) {
            do {
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier), images.count < 20 {
                    let data = try await loadData(provider, type: UTType.image.identifier)
                    guard data.count <= 20_000_000, let source = CGImageSourceCreateWithData(data as CFData, nil),
                          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1600] as CFDictionary),
                          let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.8) else { message = "部分图片太大或无法读取，可在灵爪收纳中补充。"; continue }
                    images.append(SharePhoto(data: jpeg))
                }
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    let value = try await loadItem(provider, type: UTType.url.identifier)
                    if let url = value as? URL, ["https", "http"].contains(url.scheme?.lowercased() ?? "") { texts.append(url.absoluteString) }
                }
                if provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                    let value = try await loadItem(provider, type: UTType.text.identifier)
                    if let value = value as? String { texts.append(value) }
                }
            } catch { message = "有内容未能读取，已收到的文字和图片仍可保存。" }
        }
        text = Array(NSOrderedSet(array: texts)) .compactMap { $0 as? String }.joined(separator: "\n")
        if text.isEmpty && images.isEmpty { message = "没有收到支持的文字、链接或图片，请回原 App 复制文字，或选择图片再分享。" }
    }
    private func loadData(_ provider: NSItemProvider, type: String) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in provider.loadDataRepresentation(forTypeIdentifier: type) { value, error in
            if let value { continuation.resume(returning: value) } else { continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown)) }
        } }
    }
    private func loadItem(_ provider: NSItemProvider, type: String) async throws -> NSSecureCoding {
        try await withCheckedThrowingContinuation { continuation in provider.loadItem(forTypeIdentifier: type, options: nil) { value, error in
            if let value { continuation.resume(returning: value) } else { continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown)) }
        } }
    }
    @MainActor private func save() {
        saving = true
        do {
            try CollectionInbox.save(CollectionImport(text: String(text.prefix(20000)), images: images.map(\.data), warning: message.isEmpty ? nil : message), to: CollectionInbox.directory())
            context?.completeRequest(returningItems: nil)
        } catch { saving = false; message = error.localizedDescription }
    }
}
