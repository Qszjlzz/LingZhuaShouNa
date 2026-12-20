import SwiftUI
import WebKit

enum RoomPreviewScene: String, CaseIterable, Identifiable {
    case atelier, bedroom

    var id: String { rawValue }
    var title: String { self == .atelier ? "暖光书房" : "我的卧室" }

    var indexURL: URL? {
        Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "RoomPreview/\(rawValue)")
    }

    /// Direct launch is a Debug-only visual check and does not open a data store.
    static func requested(in arguments: [String]) -> Self? {
        #if DEBUG
        guard arguments.contains("--room-preview") else { return nil }
        if let flagIndex = arguments.firstIndex(of: "--room-preview-scene"),
           arguments.indices.contains(flagIndex + 1),
           let scene = Self(rawValue: arguments[flagIndex + 1]) {
            return scene
        }
        return .atelier
        #else
        return nil
        #endif
    }
}

/// Offline reuse of the web sample's Three.js renderer, not a RealityKit port.
/// The fixed sample furniture is isolated from the native records and layouts.
struct RoomPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var scene: RoomPreviewScene
    @State private var status: RoomPreviewStatus = .loading
    @State private var reloadID = UUID()
    private let showsCloseButton: Bool

    init(initialScene: RoomPreviewScene = .atelier, showsCloseButton: Bool = true) {
        _scene = State(initialValue: initialScene)
        self.showsCloseButton = showsCloseButton
    }

    var body: some View {
        NavigationStack {
            RoomPreviewWebView(scene: scene, onSceneChange: { scene = $0 }) { status = $0 }
                .id("\(scene.rawValue)-\(reloadID)")
                .overlay {
                    switch status {
                    case .loading:
                        ProgressView("正在打开三维样板")
                            .padding(22)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                            .accessibilityIdentifier("room-preview-loading")
                    case .ready:
                        EmptyView()
                    case .failed(let message):
                        ContentUnavailableView {
                            Label("三维样板暂时无法打开", systemImage: "cube.transparent")
                        } description: {
                            Text(message)
                        } actions: {
                            Button("重新打开") {
                                status = .loading
                                reloadID = UUID()
                            }
                            .buttonStyle(NestPrimaryButton()).padding(.horizontal, 22)
                        }
                        .background(NestStyle.canvas)
                        .accessibilityIdentifier("room-preview-error")
                    }
                }
                .background(NestStyle.canvas)
                .navigationTitle("三维样板")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Picker("房间样板", selection: $scene) {
                            ForEach(RoomPreviewScene.allCases.filter { $0.indexURL != nil }) { option in
                                Text(option.title).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 224)
                        .accessibilityIdentifier("room-preview-scene")
                    }
                    if showsCloseButton {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成", systemImage: "xmark") { dismiss() }
                                .labelStyle(.iconOnly)
                                .accessibilityIdentifier("room-preview-close")
                        }
                    }
                }
                .onChange(of: scene) { _, _ in status = .loading }
        }
    }
}

private enum RoomPreviewStatus {
    case loading, ready, failed(String)
}

private struct RoomPreviewWebView: UIViewRepresentable {
    let scene: RoomPreviewScene
    let onSceneChange: (RoomPreviewScene) -> Void
    let onStatusChange: (RoomPreviewStatus) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSceneChange: onSceneChange, onStatusChange: onStatusChange) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(context.coordinator, name: "roomPreview")
        configuration.userContentController.addUserScript(WKUserScript(source: """
            (() => {
                const report = message => window.webkit.messageHandlers.roomPreview.postMessage({type: 'error', message});
                window.addEventListener('error', event => report(event.message || '本地页面资源未能载入'));
                window.addEventListener('unhandledrejection', event => report(String(event.reason || '三维渲染未能完成')));
            })();
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = UIColor(NestStyle.canvas)
        webView.scrollView.backgroundColor = webView.backgroundColor
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        webView.scrollView.isScrollEnabled = false
        webView.accessibilityIdentifier = "room-preview-webview"

        if let indexURL = scene.indexURL,
           let resourceRoot = Bundle.main.resourceURL?.appending(path: "RoomPreview", directoryHint: .isDirectory) {
            context.coordinator.resourceRoot = resourceRoot.standardizedFileURL
            webView.loadFileURL(indexURL, allowingReadAccessTo: resourceRoot)
        } else {
            DispatchQueue.main.async {
                onStatusChange(.failed("没有找到本地样板资源，请重新打包并构建 App。"))
            }
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) { }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "roomPreview")
        webView.configuration.userContentController.removeAllUserScripts()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var resourceRoot: URL?
        private let onSceneChange: (RoomPreviewScene) -> Void
        private let onStatusChange: (RoomPreviewStatus) -> Void

        init(onSceneChange: @escaping (RoomPreviewScene) -> Void, onStatusChange: @escaping (RoomPreviewStatus) -> Void) {
            self.onSceneChange = onSceneChange
            self.onStatusChange = onStatusChange
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            if type == "ready" { onStatusChange(.ready) }
            else if type == "error" { onStatusChange(.failed(body["message"] as? String ?? "本地三维画面载入失败。")) }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url, url.isFileURL, let resourceRoot else {
                decisionHandler(.cancel)
                return
            }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(resourceRoot.path + "/") else {
                decisionHandler(.cancel)
                return
            }
            if navigationAction.navigationType == .linkActivated,
               let destination = RoomPreviewScene(rawValue: url.deletingLastPathComponent().lastPathComponent) {
                onSceneChange(destination)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onStatusChange(.failed(error.localizedDescription))
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onStatusChange(.failed(error.localizedDescription))
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            onStatusChange(.failed("三维画面已暂停，请重新打开。"))
        }
    }
}
