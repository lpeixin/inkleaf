import SwiftUI
import WebKit
import AppKit

/// Custom WKWebView subclass owning paginated keyboard shortcuts, trackpad horizontal swipes,
/// and discrete mouse-wheel page turns without double-firing or breaking Scroll mode.
final class InkLeafWKWebView: WKWebView {
    var readingMode: ReadingMode = .paginated
    var isOverlayPresented: Bool = false
    var onSwipeNextPage: (() -> Void)?
    var onSwipePrevPage: (() -> Void)?

    private var accumulatedHorizontalDelta: CGFloat = 0
    private var didTriggerSwipeInGesture = false
    private var lastWheelTurnTimestamp: TimeInterval = 0

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if handlePaginatedKeyEvent(event) {
            return
        }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handlePaginatedKeyEvent(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    private func handlePaginatedKeyEvent(_ event: NSEvent) -> Bool {
        guard readingMode == .paginated, !isOverlayPresented else { return false }
        let mods = event.modifierFlags.intersection([.command, .control, .option])
        guard mods.isEmpty else { return false }

        switch event.keyCode {
        case 124, 121: // Right Arrow, Page Down
            onSwipeNextPage?()
            return true
        case 123, 116: // Left Arrow, Page Up
            onSwipePrevPage?()
            return true
        case 49: // Space
            if event.modifierFlags.contains(.shift) {
                onSwipePrevPage?()
            } else {
                onSwipeNextPage?()
            }
            return true
        default:
            return false
        }
    }

    override func scrollWheel(with event: NSEvent) {
        guard readingMode == .paginated else {
            super.scrollWheel(with: event)
            return
        }

        // Ignore momentum phase so a single trackpad flick turns exactly one page
        if event.momentumPhase != [] {
            return
        }

        if event.phase == .began || event.phase == .mayBegin {
            accumulatedHorizontalDelta = 0
            didTriggerSwipeInGesture = false
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        if event.hasPreciseScrollingDeltas {
            // Trackpad two-finger horizontal swipe
            if abs(dx) > abs(dy) && abs(dx) > 0.5 {
                guard !didTriggerSwipeInGesture else { return }
                // Respect macOS Natural Scrolling direction setting
                let normalizedDX = event.isDirectionInvertedFromDevice ? dx : -dx
                accumulatedHorizontalDelta += normalizedDX
                let threshold: CGFloat = 45
                if accumulatedHorizontalDelta <= -threshold {
                    didTriggerSwipeInGesture = true
                    onSwipeNextPage?()
                } else if accumulatedHorizontalDelta >= threshold {
                    didTriggerSwipeInGesture = true
                    onSwipePrevPage?()
                }
            }
        } else {
            // Discrete external mouse wheel (supports both vertical scroll wheel & horizontal tilt)
            let primaryDelta = abs(dx) > abs(dy) ? dx : dy
            if abs(primaryDelta) > 0.1 {
                let now = Date().timeIntervalSinceReferenceDate
                guard now - lastWheelTurnTimestamp > 0.22 else { return }
                lastWheelTurnTimestamp = now
                if primaryDelta < 0 {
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
    public let chapterHref: String
    public let readAccessRootURL: URL
    public let chapterLoadToken: UUID
    public let initialPosition: InitialChapterPosition
    public let config: ReaderInjectionScript.Configuration
    public let isOverlayPresented: Bool
    public let command: ReaderCommand?

    public let onProgress: (Int, Int, Double) -> Void
    public let onToggleChrome: () -> Void
    public let onNextChapter: () -> Void
    public let onPrevChapter: (Bool) -> Void
    public let onInternalLink: (URL) -> Bool

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self, rootDirectory: readAccessRootURL)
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
        webConfig.setURLSchemeHandler(context.coordinator.schemeHandler, forURLScheme: EPUBURLSchemeHandler.scheme)

        let webView = InkLeafWKWebView(frame: .zero, configuration: webConfig)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        webView.wantsLayer = true
        webView.layer?.backgroundColor = InkTheme.nsPaperBackground.cgColor
        webView.readingMode = config.mode
        webView.isOverlayPresented = isOverlayPresented

        webView.onSwipeNextPage = { [weak webView] in
            webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.nextPage();")
        }
        webView.onSwipePrevPage = { [weak webView] in
            webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.prevPage();")
        }

        context.coordinator.webView = webView
        context.coordinator.loadChapterIfNeeded(
            href: chapterHref,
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
            customWebView.isOverlayPresented = isOverlayPresented
        }

        let didLoadNewChapter = context.coordinator.loadChapterIfNeeded(
            href: chapterHref,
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
        let schemeHandler: EPUBURLSchemeHandler
        weak var webView: WKWebView?

        private var loadedHref: String?
        private var loadedRoot: URL?
        private var loadedToken: UUID?
        private var appliedConfig: ReaderInjectionScript.Configuration?
        private var pendingInitialPosition: InitialChapterPosition?
        private var isPageReady = false
        var lastExecutedCommandID: UUID?

        init(parent: EPUBWebView, rootDirectory: URL) {
            self.parent = parent
            self.schemeHandler = EPUBURLSchemeHandler(rootDirectory: rootDirectory)
        }

        @discardableResult
        func loadChapterIfNeeded(
            href: String,
            accessRoot: URL,
            token: UUID,
            initialPosition: InitialChapterPosition
        ) -> Bool {
            if loadedRoot != accessRoot {
                loadedRoot = accessRoot
                schemeHandler.updateRootDirectory(accessRoot)
            }
            guard loadedHref != href || loadedToken != token else { return false }
            loadedHref = href
            loadedToken = token
            pendingInitialPosition = initialPosition
            isPageReady = false
            appliedConfig = nil

            if let schemeURL = EPUBURLSchemeHandler.makeURL(relativeHref: href) {
                webView?.load(URLRequest(url: schemeURL))
            }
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
            case .goToFraction(let fraction):
                let clamped = min(max(fraction, 0), 1)
                webView?.evaluateJavaScript("window.__inkleaf && window.__inkleaf.goToFraction(\(clamped));")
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

            let scheme = targetURL.scheme?.lowercased() ?? ""
            if scheme == EPUBURLSchemeHandler.scheme || targetURL.isFileURL {
                if parent.onInternalLink(targetURL) {
                    decisionHandler(.cancel)
                    return
                }
            } else if scheme == "http" || scheme == "https" {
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
                let currentPage = (body["currentPage"] as? NSNumber)?.intValue ?? 1
                let totalPages = (body["totalPages"] as? NSNumber)?.intValue ?? 1
                let fraction = (body["fraction"] as? NSNumber)?.doubleValue ?? 0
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
