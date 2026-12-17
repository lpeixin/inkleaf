import SwiftUI
import WebKit
import AppKit

/// Custom WKWebView subclass supporting native macOS trackpad horizontal swipes and keyboard page turns.
final class InkLeafWKWebView: WKWebView {
    var readingMode: ReadingMode = .paginated
    var onSwipeNextPage: (() -> Void)?
    var onSwipePrevPage: (() -> Void)?

    private var accumulatedHorizontalDelta: CGFloat = 0
    private var didTriggerSwipeInGesture = false
    private var lastSwipeTimestamp: TimeInterval = 0

    override var acceptsFirstResponder: Bool { true }

    override func scrollWheel(with event: NSEvent) {
        guard readingMode == .paginated else {
            super.scrollWheel(with: event)
            return
        }

        // Ignore momentum phase so a single flick never turns multiple pages
        if event.momentumPhase != [] {
            return
        }

        if event.phase == .began || event.phase == .mayBegin {
            accumulatedHorizontalDelta = 0
            didTriggerSwipeInGesture = false
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        // Only handle predominantly horizontal swipes (or discrete mouse wheel tilts)
        if abs(dx) > abs(dy) && abs(dx) > 0.5 {
            if event.hasPreciseScrollingDeltas {
                guard !didTriggerSwipeInGesture else { return }
                accumulatedHorizontalDelta += dx
                let threshold: CGFloat = 45
                if accumulatedHorizontalDelta <= -threshold {
                    didTriggerSwipeInGesture = true
                    onSwipeNextPage?()
                } else if accumulatedHorizontalDelta >= threshold {
                    didTriggerSwipeInGesture = true
                    onSwipePrevPage?()
                }
            } else {
                let now = Date().timeIntervalSinceReferenceDate
                guard now - lastSwipeTimestamp > 0.25 else { return }
                lastSwipeTimestamp = now
                if dx < 0 {
                    onSwipeNextPage?()
                } else {
                    onSwipePrevPage?()
                }
            }
        }

        if event.phase == .ended || event.phase == .cancelled {
            accumulatedHorizontalDelta = 0
            didTriggerSwipeInGesture = false
        }
    }
}

public struct EPUBWebView: NSViewRepresentable {
    public let chapterURL: URL
    public let readAccessRootURL: URL
    public let chapterLoadToken: UUID
    public let initialPosition: InitialChapterPosition
    public let config: ReaderInjectionScript.Configuration
    public let command: ReaderCommand?

    public let onProgress: (Int, Int, Double) -> Void
    public let onToggleChrome: () -> Void
    public let onNextChapter: () -> Void
    public let onPrevChapter: (Bool) -> Void
    public let onInternalLink: (URL) -> Bool

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> WKWebView {
        let userContentController = WKUserContentController()
        let script = WKUserScript(
            source: ReaderInjectionScript.bootstrapJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        userContentController.addUserScript(script)
        userContentController.add(context.coordinator, name: "inkleaf")

        let webConfig = WKWebViewConfiguration()
        webConfig.userContentController = userContentController
        webConfig.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        let webView = InkLeafWKWebView(frame: .zero, configuration: webConfig)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        webView.wantsLayer = true
        webView.layer?.backgroundColor = InkTheme.nsPaperBackground.cgColor
        webView.readingMode = config.mode

        webView.onSwipeNextPage = { [weak webView] in
            webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.nextPage();")
        }
        webView.onSwipePrevPage = { [weak webView] in
            webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.prevPage();")
        }

        context.coordinator.webView = webView
        context.coordinator.loadChapterIfNeeded(
            url: chapterURL,
            accessRoot: readAccessRootURL,
            token: chapterLoadToken,
            initialPosition: initialPosition
        )
        return webView
    }

    public func updateNSView(_ nsView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if let customWebView = nsView as? InkLeafWKWebView {
            customWebView.readingMode = config.mode
        }

        let didLoadNewChapter = context.coordinator.loadChapterIfNeeded(
            url: chapterURL,
            accessRoot: readAccessRootURL,
            token: chapterLoadToken,
            initialPosition: initialPosition
        )

        if !didLoadNewChapter {
            context.coordinator.applyConfigIfChanged(config)
        }

        if let command, command.id != context.coordinator.lastExecutedCommandID {
            context.coordinator.lastExecutedCommandID = command.id
            context.coordinator.execute(command: command)
        }
    }

    public static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "inkleaf")
        nsView.navigationDelegate = nil
    }

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: EPUBWebView
        weak var webView: WKWebView?

        private var loadedURL: URL?
        private var loadedToken: UUID?
        private var appliedConfig: ReaderInjectionScript.Configuration?
        private var pendingInitialPosition: InitialChapterPosition?
        private var isPageReady = false
        var lastExecutedCommandID: UUID?

        init(parent: EPUBWebView) {
            self.parent = parent
        }

        @discardableResult
        func loadChapterIfNeeded(
            url: URL,
            accessRoot: URL,
            token: UUID,
            initialPosition: InitialChapterPosition
        ) -> Bool {
            guard loadedURL != url || loadedToken != token else { return false }
            loadedURL = url
            loadedToken = token
            pendingInitialPosition = initialPosition
            isPageReady = false
            appliedConfig = nil
            webView?.loadFileURL(url, allowingReadAccessTo: accessRoot)
            return true
        }

        func applyConfigIfChanged(_ config: ReaderInjectionScript.Configuration) {
            guard isPageReady, appliedConfig != config else { return }
            appliedConfig = config
            let js = ReaderInjectionScript.configureCallJS(config: config)
            webView?.evaluateJavaScript(js)
        }

        func execute(command: ReaderCommand) {
            guard isPageReady else { return }
            switch command.action {
            case .nextPage:
                webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.nextPage();")
            case .prevPage:
                webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.prevPage();")
            case .goToFragment(let fragment):
                if let encoded = try? JSONSerialization.data(withJSONObject: [fragment]),
                   let arr = String(data: encoded, encoding: .utf8) {
                    webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.goToFragment(\(arr)[0]);")
                }
            }
        }

        private func injectInitialConfiguration() {
            let config = parent.config
            appliedConfig = config
            isPageReady = true

            let pos = pendingInitialPosition ?? .start
            pendingInitialPosition = nil

            let js: String
            switch pos {
            case .start:
                js = ReaderInjectionScript.configureCallJS(config: config, initialPosition: "start")
            case .end:
                js = ReaderInjectionScript.configureCallJS(config: config, initialPosition: "end")
            case .fraction(let value):
                js = ReaderInjectionScript.configureCallJS(config: config, initialFraction: value)
            case .fragment(let frag):
                js = ReaderInjectionScript.configureCallJS(config: config, initialFragment: frag)
            }
            webView?.evaluateJavaScript(js)
        }

        // MARK: - WKNavigationDelegate

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if !isPageReady {
                injectInitialConfiguration()
            }
            DispatchQueue.main.async {
                webView.window?.makeFirstResponder(webView)
            }
        }

        public func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard navigationAction.navigationType == .linkActivated,
                  let targetURL = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            if targetURL.isFileURL {
                if parent.onInternalLink(targetURL) {
                    decisionHandler(.cancel)
                    return
                }
            } else if let scheme = targetURL.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                NSWorkspace.shared.open(targetURL)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        // MARK: - WKScriptMessageHandler

        public func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "inkleaf",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String else {
                return
            }

            switch type {
            case "ready":
                if !isPageReady {
                    injectInitialConfiguration()
                }
            case "progress":
                let currentPage = (body["currentPage"] as? Int) ?? 1
                let totalPages = (body["totalPages"] as? Int) ?? 1
                let fraction = (body["fraction"] as? Double) ?? 0
                parent.onProgress(currentPage, totalPages, fraction)
            case "toggleChrome":
                parent.onToggleChrome()
            case "nextChapter":
                parent.onNextChapter()
            case "prevChapter":
                parent.onPrevChapter(false)
            case "prevChapterAtEnd":
                parent.onPrevChapter(true)
            default:
                break
            }
        }
    }
}
