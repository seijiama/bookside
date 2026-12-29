import SwiftUI
import WebKit

enum ArtifactNavigationPolicy {
    static func allows(_ url: URL?, renderer: URL?, mainFrame: Bool) -> Bool {
        let ownFile = url?.isFileURL == true && (url?.host == nil || url?.host == "localhost") && url?.resolvingSymlinksInPath().standardizedFileURL.path == renderer?.resolvingSymlinksInPath().standardizedFileURL.path
        return ownFile || (!mainFrame && url?.scheme == "about")
    }
}

struct ChatArtifactView: View {
    let kind: String
    let source: String
    @State private var showSource = false
    @State private var expanded = false
    @State private var height: CGFloat = 260
    @State private var renderError: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Label(kind == "mermaid" ? "Diagram" : kind == "svg" ? "Figure" : "Interactive", systemImage: "rectangle.3.group")
                    .font(.system(size: ReaderTokens.detailFont, weight: .medium))
                Spacer()
                Button(showSource ? "Preview" : "Code") { showSource.toggle() }.buttonStyle(.borderless)
                Button { expanded = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.borderless).accessibilityLabel("Enlarge visual").help("Enlarge visual")
            }.font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary).padding(10)
            ReaderHairline()
            if showSource {
                ScrollView([.horizontal, .vertical]) { Text(source).font(.system(size: ReaderTokens.detailFont, design: .monospaced)).textSelection(.enabled).padding(12) }
                    .frame(height: min(height, 320))
            } else {
                ArtifactWebView(kind: kind, source: source, height: $height, error: $renderError)
                    .frame(height: height)
                if renderError != nil {
                    Text("This visual couldn't be shown. Choose Code to see its source.")
                        .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary).padding(12)
                }
            }
        }.background(ReaderStyle.canvas, in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .modifier(ReaderSurfaceBorder(radius: 10))
            .sheet(isPresented: $expanded) {
                ArtifactExpandedView(kind: kind, source: source)
            }
    }
}

private struct ArtifactExpandedView: View {
    let kind: String
    let source: String
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 600
    @State private var error: String?
    @State private var zoom: Double = 1
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Visual").font(.headline)
                Spacer()
                Button { zoom = max(0.5, zoom - 0.25) } label: { Image(systemName: "minus.magnifyingglass") }.accessibilityLabel("Zoom out")
                Text("\(Int(zoom * 100))%").font(.system(size: ReaderTokens.captionFont)).monospacedDigit().frame(width: 45)
                Button { zoom = min(3, zoom + 0.25) } label: { Image(systemName: "plus.magnifyingglass") }.accessibilityLabel("Zoom in")
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(16)
            ReaderHairline()
            ArtifactWebView(kind: kind, source: source, height: $height, error: $error, zoom: zoom)
            if error != nil { Text("Check the format of this visual.").font(.callout).padding() }
        }.frame(minWidth: 760, idealWidth: 960, minHeight: 560, idealHeight: 720)
    }
}

struct ArtifactWebView: NSViewRepresentable {
    let kind: String
    let source: String
    @Binding var height: CGFloat
    @Binding var error: String?
    var zoom: Double = 1
    @Environment(\.colorScheme) private var colorScheme
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.userContentController.add(context.coordinator, name: "artifact")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.underPageBackgroundColor = .textBackgroundColor
        view.navigationDelegate = context.coordinator; view.allowsMagnification = true
        view.setAccessibilityLabel("Visual preview")
        if let file = Bundle.main.resourceURL?.appendingPathComponent("Agent/renderer.html"), FileManager.default.fileExists(atPath: file.path) {
            context.coordinator.rendererURL = file
            view.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
        } else { DispatchQueue.main.async { error = "Run a build of the app that includes the renderer." } }
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.parent = self
        view.magnification = zoom
        context.coordinator.render(view)
    }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading(); view.configuration.userContentController.removeScriptMessageHandler(forName: "artifact")
        view.navigationDelegate = nil
    }
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: ArtifactWebView
        var rendererURL: URL?
        private var loaded = false
        private var lastSource: String?
        private var lastKind: String?
        private var lastDark: Bool?
        init(_ parent: ArtifactWebView) { self.parent = parent }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded = true; render(webView) }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let url = action.request.url
            // Only the bundled host and its opaque srcdoc child may navigate here.
            // Bundle URLs can have a base URL and /var aliases, unlike WebKit's absolute request URL.
            let allowed = ArtifactNavigationPolicy.allows(url, renderer: rendererURL, mainFrame: action.targetFrame?.isMainFrame != false)
            if !allowed && action.targetFrame?.isMainFrame == true { parent.error = "The preview file path couldn't be verified." }
            decisionHandler(allowed ? .allow : .cancel)
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { parent.error = error.localizedDescription }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { parent.error = error.localizedDescription }
        func render(_ view: WKWebView) {
            let dark = parent.colorScheme == .dark
            guard loaded, lastSource != parent.source || lastKind != parent.kind || lastDark != dark else { return }
            lastSource = parent.source; lastKind = parent.kind; lastDark = dark
            view.callAsyncJavaScript("return await window.renderArtifact(kind, source, dark)", arguments: ["kind": parent.kind, "source": parent.source, "dark": dark], in: nil, in: .page) { [weak self] result in
                if case .failure(let error) = result { self?.parent.error = error.localizedDescription }
            }
        }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, message.name == "artifact", let value = message.body as? [String: Any] else { return }
            if let height = value["height"] as? Double, height.isFinite {
                let next = CGFloat(min(480, max(180, height)))
                if abs(parent.height - next) > 1 { parent.height = next }
            }
            if value["state"] as? String == "error" { parent.error = value["error"] as? String ?? "Display error" }
            if value["state"] as? String == "ready" { parent.error = nil }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { parent.error = "The preview stopped." }
    }
}
