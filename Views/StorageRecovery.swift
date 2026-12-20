import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Raw files from this app's own store. The regular JSON restore path must never consume this archive.
enum RawStorageSnapshot {
    static func storeURL() -> URL {
        if NestLocal.testing { return NestLocal.directory.appending(path: "SmartPawNest.store") }
        return ModelConfiguration("SmartPawNest", cloudKitDatabase: .none).url
    }

    static func members(of store: URL) throws -> [URL] {
        let base = store.deletingLastPathComponent()
        let name = store.lastPathComponent
        let stem = store.deletingPathExtension().lastPathComponent
        let allowed: Set<String> = [name, name + "-wal", name + "-shm", name + "-journal",
                                    "." + stem + "_SUPPORT", "." + name + "_SUPPORT", stem + "_SUPPORT", name + "_SUPPORT"]
        let candidates = try FileManager.default.contentsOfDirectory(at: base,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey])
        return try candidates.filter { url in
            guard allowed.contains(url.lastPathComponent) else { return false }
            let attrs = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey])
            return attrs.isSymbolicLink != true && (attrs.isRegularFile == true || attrs.isDirectory == true)
        }
    }

    nonisolated static func archive(_ files: [URL]) throws -> Data {
        guard !files.isEmpty else { throw CocoaError(.fileReadNoSuchFile) }
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        defer { try? FileManager.default.removeItem(at: temp) }
        for source in files {
            try FileManager.default.copyItem(at: source, to: temp.appending(path: source.lastPathComponent))
        }
        var coordinationError: NSError?
        var output: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: temp, options: .forUploading, error: &coordinationError) { url in
            output = Result { try Data(contentsOf: url, options: .mappedIfSafe) }
        }
        if let coordinationError { throw coordinationError }
        guard let output else { throw CocoaError(.fileReadUnknown) }
        return try output.get()
    }
}

private struct RecoveryArchive: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }
    let bytes: Data
    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let value = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        bytes = value
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

struct StorageRecovery: View {
    let retry: () -> Bool
    @Environment(\.openDemo) private var openDemo
    @State private var showDemoNotice = false
    @State private var busy = false
    @State private var exporting = false
    @State private var archive: RecoveryArchive?
    @State private var message: String?
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ModelIllustration(name: "Item-box").frame(maxWidth: .infinity).frame(height: 202)
                Text("暂时无法打开空间").font(NestStyle.title)
                Text("原有内容仍保留在本机。请重试，不会重置你的布局。")
                    .foregroundStyle(NestStyle.muted)
                Button("重新打开", systemImage: "arrow.clockwise") {
                    if !retry() { message = "仍然无法打开。请确认本机有足够储存空间，或先导出原始副本。" }
                }.buttonStyle(NestPrimaryButton()).accessibilityIdentifier("retry-storage").disabled(busy || exporting)
                Button("导出原始副本", systemImage: "square.and.arrow.up", action: export)
                    .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("export-raw-store").disabled(busy || exporting)
                Button("先体验演示空间", systemImage: "house") { showDemoNotice = true }
                    .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("recover-demo")
                    .disabled(busy || exporting)
                    .confirmationDialog("只打开临时演示空间", isPresented: $showDemoNotice, titleVisibility: .visible) {
                        Button("进入演示", action: openDemo)
                        Button("取消", role: .cancel) {}
                    } message: { Text("演示内容退出后清除。原有空间和物品会保留。") }
                if busy { ProgressView("正在准备副本") }
                Text("原始副本可能包含照片等私人内容，请妥善保管。它供排查与修复使用，无法直接作为换机备份导入。")
                    .font(.footnote).foregroundStyle(NestStyle.muted)
                if let message { Text(message).foregroundStyle(NestStyle.berry).font(.subheadline) }
            }.frame(maxWidth: 490).padding(24).frame(maxWidth: .infinity)
                .multilineTextAlignment(.center).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }
            .fileExporter(isPresented: $exporting, document: archive, contentTypes: [.zip], defaultFilename: "灵爪收纳原始副本") { result in
                archive = nil
                if case .failure = result { message = "副本未能导出，请检查可用空间并重试。" }
            } onCancellation: { archive = nil }
    }
    private func export() {
        guard !busy else { return }
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                let files = try RawStorageSnapshot.members(of: RawStorageSnapshot.storeURL())
                let bytes = try await Task.detached(priority: .utility) { try RawStorageSnapshot.archive(files) }.value
                archive = RecoveryArchive(bytes: bytes)
                exporting = true
            } catch { message = "未能读取原始文件。请稍后重试，原文件不会被清除。" }
        }
    }
}
