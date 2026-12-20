import SwiftUI
import PhotosUI

struct LibraryThumbnail: View {
    let data: Data?
    let symbol: String
    var size: CGFloat = 68
    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() }
            else { Image(systemName: symbol).font(.title2).foregroundStyle(NestStyle.accent).frame(maxWidth: .infinity, maxHeight: .infinity).background(NestStyle.accent.opacity(0.09)) }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: min(18, size * 0.30))).accessibilityHidden(true)
    }
}

struct LibraryPhotoPicker: View {
    @Binding var data: Data?
    @Binding var loading: Bool
    @Binding var errorMessage: String?
    @State private var selectedPhoto: PhotosPickerItem?

    var body: some View {
        HStack(spacing: 14) {
            LibraryThumbnail(data: data, symbol: "photo")
            VStack(alignment: .leading, spacing: 8) {
                PhotosPicker(selection: $selectedPhoto, matching: .images) { Label(data == nil ? "从相册添加" : "更换图片", systemImage: "photo.on.rectangle") }
                    .disabled(loading)
                if loading { ProgressView("正在读取") }
                else if data != nil { Button("移除图片", role: .destructive) { data = nil; selectedPhoto = nil }.font(.caption) }
            }
        }.padding(.vertical, 4)
        .task(id: selectedPhoto) {
            guard let selectedPhoto else { return }
            loading = true
            defer { loading = false }
            do {
                guard let original = try await selectedPhoto.loadTransferable(type: Data.self),
                      let resized = LibraryImageData.downsample(original) else {
                    errorMessage = "无法读取这张图片，请换一张试试。"; return
                }
                guard !Task.isCancelled else { return }
                data = resized
            } catch { if !Task.isCancelled { errorMessage = "图片还没导入，请重试。" } }
        }
    }
}
