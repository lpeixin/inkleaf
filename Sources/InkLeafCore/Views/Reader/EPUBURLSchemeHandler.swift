import Foundation
import WebKit

/// Serves extracted EPUB files to WKWebView via a custom `inkleaf://` URL scheme,
/// guaranteeing accurate MIME types even for extensionless XHTML chapters (e.g. `EPUB/xhtml/Chapter1`).
public final class EPUBURLSchemeHandler: NSObject, WKURLSchemeHandler {
    public static let scheme = "inkleaf"
    public static let host = "book"

    private var rootDirectory: URL
    private let lock = NSLock()

    public init(rootDirectory: URL) {
        self.rootDirectory = rootDirectory.standardizedFileURL
        super.init()
    }

    public func updateRootDirectory(_ newRoot: URL) {
        lock.lock()
        rootDirectory = newRoot.standardizedFileURL
        lock.unlock()
    }

    /// Constructs an `inkleaf://book/<relativeHref>` URL from an extracted relative chapter path.
    public static func makeURL(relativeHref: String, fragment: String? = nil) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        let cleaned = relativeHref.hasPrefix("/") ? relativeHref : "/" + relativeHref
        components.path = cleaned
        if let fragment, !fragment.isEmpty {
            components.fragment = fragment
        }
        return components.url
    }

    /// Extracts the normalized relative path inside the extracted EPUB folder from an `inkleaf://` URL.
    public static func relativePath(from url: URL) -> String? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        var path = url.path
        if path.hasPrefix("/") {
            path.removeFirst()
        }
        return normalizeRelativePath(href: path, baseDir: "")
    }

    public func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        lock.lock()
        let root = rootDirectory
        lock.unlock()

        guard let relPath = Self.relativePath(from: requestURL) else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        let fileURL = root.appendingPathComponent(relPath).standardizedFileURL
        let rootPath = root.path
        guard fileURL.path == rootPath || fileURL.path.hasPrefix(rootPath + "/") else {
            urlSchemeTask.didFailWithError(URLError(.noPermissionsToReadFile))
            return
        }

        guard let data = try? Data(contentsOf: fileURL) else {
            let notFound = HTTPURLResponse(
                url: requestURL,
                statusCode: 404,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/plain; charset=utf-8"]
            )!
            urlSchemeTask.didReceive(notFound)
            urlSchemeTask.didReceive(Data())
            urlSchemeTask.didFinish()
            return
        }

        let (mimeType, isText) = Self.detectMIMEType(for: fileURL, data: data)
        let contentType = isText ? "\(mimeType); charset=utf-8" : mimeType
        let response = HTTPURLResponse(
            url: requestURL,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": contentType,
                "Content-Length": "\(data.count)",
                "Cache-Control": "no-cache"
            ]
        )!

        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    public func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        // Synchronous local disk responses complete immediately; nothing to cancel.
    }

    // MARK: - MIME Detection (Extension + Magic-Byte / Content Sniffing)

    public static func detectMIMEType(for fileURL: URL, data: Data) -> (mimeType: String, isText: Bool) {
        let ext = fileURL.pathExtension.lowercased()
        switch ext {
        case "xhtml", "xht":
            return ("application/xhtml+xml", true)
        case "html", "htm":
            return ("text/html", true)
        case "css":
            return ("text/css", true)
        case "js", "mjs":
            return ("application/javascript", true)
        case "svg":
            return ("image/svg+xml", true)
        case "xml", "opf", "ncx":
            return ("application/xml", true)
        case "jpg", "jpeg":
            return ("image/jpeg", false)
        case "png":
            return ("image/png", false)
        case "gif":
            return ("image/gif", false)
        case "webp":
            return ("image/webp", false)
        case "woff":
            return ("font/woff", false)
        case "woff2":
            return ("font/woff2", false)
        case "ttf":
            return ("font/ttf", false)
        case "otf":
            return ("font/otf", false)
        default:
            break
        }

        // Magic-byte sniffing for extensionless binary resources
        if data.count >= 4 {
            let bytes = [UInt8](data.prefix(12))
            if bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47 {
                return ("image/png", false)
            }
            if bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF {
                return ("image/jpeg", false)
            }
            if bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 {
                return ("image/gif", false)
            }
            if bytes.count >= 12 && bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46
                && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50 {
                return ("image/webp", false)
            }
        }

        // Content sniffing for extensionless XHTML / HTML chapters (e.g. `EPUB/xhtml/Chapter1`)
        let prefixData = data.prefix(1024)
        if let head = String(data: prefixData, encoding: .utf8)?.lowercased() {
            if head.contains("http://www.w3.org/1999/xhtml") || (head.contains("<?xml") && head.contains("<html")) {
                return ("application/xhtml+xml", true)
            }
            if head.contains("<!doctype html") || head.contains("<html") || head.contains("<body") {
                return ("text/html", true)
            }
            if head.contains("<svg") {
                return ("image/svg+xml", true)
            }
        }

        // Default fallback for unknown extensionless spine documents in EPUB
        return ("text/html", true)
    }
}
