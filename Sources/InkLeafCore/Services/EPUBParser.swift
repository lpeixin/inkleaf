import Foundation
import AppKit

public enum EPUBParserError: LocalizedError {
    case fileNotFound
    case unsupportedExtension
    case missingContainerXML
    case missingOPF
    case invalidOPF
    case emptySpine

    public var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "The selected EPUB file could not be found."
        case .unsupportedExtension:
            return "Only .epub files are supported."
        case .missingContainerXML:
            return "Missing META-INF/container.xml in EPUB archive."
        case .missingOPF:
            return "Could not locate OPF package document in EPUB."
        case .invalidOPF:
            return "Failed to parse EPUB OPF metadata."
        case .emptySpine:
            return "This EPUB contains no readable chapters."
        }
    }
}

public final class EPUBParser: Sendable {
    private let storage: StorageService

    public init(storage: StorageService) {
        self.storage = storage
    }

    /// Imports an `.epub` file into app storage, parses metadata/cover/spine/TOC, and returns a `Book`.
    public func importEPUB(from sourceURL: URL) throws -> Book {
        let fileManager = FileManager.default
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        guard fileManager.fileExists(atPath: sourceURL.path) else {
            throw EPUBParserError.fileNotFound
        }
        guard sourceURL.pathExtension.lowercased() == "epub" else {
            throw EPUBParserError.unsupportedExtension
        }

        let bookID = UUID()
        let folderName = bookID.uuidString
        let bookDir = storage.bookDirectory(for: folderName)
        let extractedDir = bookDir.appendingPathComponent("extracted", isDirectory: true)
        let copiedSourceURL = bookDir.appendingPathComponent("source.epub")

        do {
            try fileManager.createDirectory(at: bookDir, withIntermediateDirectories: true)
            try fileManager.copyItem(at: sourceURL, to: copiedSourceURL)
            try ZIPArchive.extract(from: copiedSourceURL, to: extractedDir)

            let opfRelativePath = try resolveOPFPath(in: extractedDir)
            let opfURL = extractedDir.appendingPathComponent(opfRelativePath)
            guard fileManager.fileExists(atPath: opfURL.path) else {
                throw EPUBParserError.missingOPF
            }

            let opfData = try Data(contentsOf: opfURL)
            let opf = try OPFXMLParser.parse(data: opfData)

            let opfBaseDir = (opfRelativePath as NSString).deletingLastPathComponent

            // Resolve Cover
            let coverRelativePath = extractCover(
                opf: opf,
                opfBaseDir: opfBaseDir,
                extractedDir: extractedDir,
                bookDir: bookDir
            )

            // Parse Table of Contents (EPUB 3 nav preferred, fallback to EPUB 2 NCX)
            var tocItems = parseTOC(opf: opf, opfBaseDir: opfBaseDir, extractedDir: extractedDir)

            // Build Spine Chapters
            let tocTitleMap = buildHrefTitleMap(from: tocItems)
            var spineChapters: [SpineChapter] = []

            for (index, itemRef) in opf.spineItemRefs.enumerated() {
                guard let manifestItem = opf.manifest[itemRef.idref] else { continue }
                let resolvedHref = normalizeRelativePath(href: manifestItem.href, baseDir: opfBaseDir)
                let fileURL = extractedDir.appendingPathComponent(resolvedHref)
                guard fileManager.fileExists(atPath: fileURL.path) else { continue }

                let rawHTML = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
                let extractedTitle = tocTitleMap[resolvedHref.lowercased()]
                    ?? extractTitleFromHTML(rawHTML)
                    ?? "Chapter \(index + 1)"

                let textWeight = estimateTextWeight(html: rawHTML, fileURL: fileURL)
                spineChapters.append(
                    SpineChapter(
                        id: manifestItem.id,
                        href: resolvedHref,
                        title: extractedTitle,
                        byteWeight: textWeight
                    )
                )
            }

            guard !spineChapters.isEmpty else {
                throw EPUBParserError.emptySpine
            }

            // Fallback TOC from spine if nav & ncx produced nothing
            if tocItems.isEmpty {
                tocItems = spineChapters.map { chapter in
                    TOCItem(title: chapter.title, href: chapter.href, fragment: nil, children: [])
                }
            }

            let fallbackTitle = sourceURL.deletingPathExtension().lastPathComponent
            let cleanTitle = opf.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanAuthor = opf.authors
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: ", ")

            return Book(
                id: bookID,
                title: cleanTitle.isEmpty ? fallbackTitle : cleanTitle,
                author: cleanAuthor,
                languageCode: opf.language,
                publisher: opf.publisher,
                summary: opf.summary,
                folderName: folderName,
                opfRelativePath: opfRelativePath,
                coverRelativePath: coverRelativePath,
                spine: spineChapters,
                toc: tocItems,
                shelfIDs: [],
                progress: ReadingProgress(),
                addedAt: Date(),
                lastReadAt: nil
            )
        } catch {
            try? fileManager.removeItem(at: bookDir)
            throw error
        }
    }

    // MARK: - Container & OPF Location

    private func resolveOPFPath(in extractedDir: URL) throws -> String {
        let containerURL = extractedDir
            .appendingPathComponent("META-INF", isDirectory: true)
            .appendingPathComponent("container.xml")

        if let data = try? Data(contentsOf: containerURL),
           let rootPath = ContainerXMLParser.parse(data: data),
           !rootPath.isEmpty {
            return normalizeRelativePath(href: rootPath, baseDir: "")
        }

        // Fallback: search for first .opf file inside extracted directory
        if let enumerator = FileManager.default.enumerator(at: extractedDir, includingPropertiesForKeys: nil) {
            for case let fileURL as URL in enumerator {
                if fileURL.pathExtension.lowercased() == "opf" {
                    let rel = fileURL.path.replacingOccurrences(of: extractedDir.path + "/", with: "")
                    return rel
                }
            }
        }

        throw EPUBParserError.missingContainerXML
    }

    // MARK: - Cover Extraction

    private func extractCover(
        opf: ParsedOPF,
        opfBaseDir: String,
        extractedDir: URL,
        bookDir: URL
    ) -> String? {
        var candidateItem: OPFManifestItem?

        // 1. EPUB 3 cover-image property
        if let epub3Cover = opf.manifest.values.first(where: {
            $0.properties.split(separator: " ").contains("cover-image")
        }) {
            candidateItem = epub3Cover
        }

        // 2. EPUB 2 <meta name="cover" content="id"/>
        if candidateItem == nil, let coverID = opf.coverMetaID {
            if let byID = opf.manifest[coverID] {
                candidateItem = byID
            } else if let byHref = opf.manifest.values.first(where: { $0.href == coverID }) {
                candidateItem = byHref
            }
        }

        // 3. Heuristic: image item containing "cover" in id or href
        if candidateItem == nil {
            candidateItem = opf.manifest.values.first(where: {
                $0.mediaType.lowercased().hasPrefix("image/")
                    && ($0.id.lowercased().contains("cover") || $0.href.lowercased().contains("cover"))
            })
        }

        guard let item = candidateItem else { return nil }
        let resolvedPath = normalizeRelativePath(href: item.href, baseDir: opfBaseDir)
        var sourceCoverURL = extractedDir.appendingPathComponent(resolvedPath)

        // If cover item is an XHTML wrapper page, find first <img> / <image> inside it
        if !item.mediaType.lowercased().hasPrefix("image/"),
           let html = try? String(contentsOf: sourceCoverURL, encoding: .utf8),
           let imageHref = extractFirstImageSrc(from: html) {
            let wrapperBase = (resolvedPath as NSString).deletingLastPathComponent
            let imageRelPath = normalizeRelativePath(href: imageHref, baseDir: wrapperBase)
            sourceCoverURL = extractedDir.appendingPathComponent(imageRelPath)
        }

        guard FileManager.default.fileExists(atPath: sourceCoverURL.path),
              NSImage(contentsOf: sourceCoverURL) != nil else {
            return nil
        }

        let ext = sourceCoverURL.pathExtension.isEmpty ? "jpg" : sourceCoverURL.pathExtension.lowercased()
        let destFileName = "cover.\(ext)"
        let destURL = bookDir.appendingPathComponent(destFileName)
        do {
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: sourceCoverURL, to: destURL)
            return destFileName
        } catch {
            return nil
        }
    }

    // MARK: - TOC Parsing (EPUB 3 Nav + EPUB 2 NCX)

    private func parseTOC(opf: ParsedOPF, opfBaseDir: String, extractedDir: URL) -> [TOCItem] {
        // 1. Try EPUB 3 Nav Document
        if let navItem = opf.manifest.values.first(where: {
            $0.properties.split(separator: " ").contains("nav")
        }) {
            let navRelPath = normalizeRelativePath(href: navItem.href, baseDir: opfBaseDir)
            let navURL = extractedDir.appendingPathComponent(navRelPath)
            let navBaseDir = (navRelPath as NSString).deletingLastPathComponent
            if let data = try? Data(contentsOf: navURL) {
                let items = NavXHTMLParser.parse(data: data, baseDir: navBaseDir)
                if !items.isEmpty {
                    return items
                }
                if let html = String(data: data, encoding: .utf8) {
                    let regexItems = NavXHTMLParser.parseFallbackHTML(html, baseDir: navBaseDir)
                    if !regexItems.isEmpty {
                        return regexItems
                    }
                }
            }
        }

        // 2. Try EPUB 2 NCX
        var ncxItem: OPFManifestItem?
        if let tocID = opf.spineTOCId {
            ncxItem = opf.manifest[tocID]
        }
        if ncxItem == nil {
            ncxItem = opf.manifest.values.first(where: {
                $0.mediaType.lowercased() == "application/x-dtbncx+xml"
                    || $0.href.lowercased().hasSuffix(".ncx")
            })
        }

        if let ncx = ncxItem {
            let ncxRelPath = normalizeRelativePath(href: ncx.href, baseDir: opfBaseDir)
            let ncxURL = extractedDir.appendingPathComponent(ncxRelPath)
            let ncxBaseDir = (ncxRelPath as NSString).deletingLastPathComponent
            if let data = try? Data(contentsOf: ncxURL) {
                let items = NCXXMLParser.parse(data: data, baseDir: ncxBaseDir)
                if !items.isEmpty {
                    return items
                }
            }
        }

        return []
    }

    // MARK: - Utilities

    private func buildHrefTitleMap(from items: [TOCItem]) -> [String: String] {
        var map: [String: String] = [:]
        func walk(_ list: [TOCItem]) {
            for item in list {
                let key = item.href.lowercased()
                if map[key] == nil && !item.title.isEmpty {
                    map[key] = item.title
                }
                walk(item.children)
            }
        }
        walk(items)
        return map
    }

    private func extractTitleFromHTML(_ html: String) -> String? {
        let patterns = [
            "<h1[^>]*>([\\s\\S]*?)</h1>",
            "<h2[^>]*>([\\s\\S]*?)</h2>",
            "<title[^>]*>([\\s\\S]*?)</title>"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let range = Range(match.range(at: 1), in: html) {
                let raw = String(html[range])
                let stripped = stripHTMLTags(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                if !stripped.isEmpty {
                    return stripped
                }
            }
        }
        return nil
    }

    private func extractFirstImageSrc(from html: String) -> String? {
        let patterns = [
            "<img[^>]+src\\s*=\\s*[\"']([^\"']+)[\"']",
            "<image[^>]+(?:xlink:)?href\\s*=\\s*[\"']([^\"']+)[\"']"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let range = Range(match.range(at: 1), in: html) {
                return String(html[range])
            }
        }
        return nil
    }

    private func stripHTMLTags(_ input: String) -> String {
        let noTags = input.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let decoded = noTags
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
        return decoded.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    private func estimateTextWeight(html: String, fileURL: URL) -> Int {
        if !html.isEmpty {
            let textOnly = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            let trimmedCount = textOnly.trimmingCharacters(in: .whitespacesAndNewlines).utf8.count
            return max(100, trimmedCount)
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileSize = (attrs?[.size] as? NSNumber)?.intValue ?? 500
        return max(100, fileSize)
    }
}

// MARK: - Path Normalization Helper

func normalizeRelativePath(href: String, baseDir: String) -> String {
    let decoded = href.removingPercentEncoding ?? href
    let cleanedHref = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
    let combined: String
    if cleanedHref.hasPrefix("/") {
        combined = String(cleanedHref.dropFirst())
    } else if baseDir.isEmpty {
        combined = cleanedHref
    } else {
        combined = baseDir + "/" + cleanedHref
    }

    var stack: [String] = []
    for part in combined.split(separator: "/") {
        let token = String(part)
        if token == "." || token.isEmpty {
            continue
        } else if token == ".." {
            if !stack.isEmpty {
                stack.removeLast()
            }
        } else {
            stack.append(token)
        }
    }
    return stack.joined(separator: "/")
}

func splitHrefAndFragment(_ rawHref: String, baseDir: String) -> (href: String, fragment: String?) {
    let parts = rawHref.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
    let pathPart = String(parts[0])
    let fragmentPart: String? = parts.count > 1 ? String(parts[1]).removingPercentEncoding ?? String(parts[1]) : nil
    let normalized = normalizeRelativePath(href: pathPart, baseDir: baseDir)
    return (normalized, fragmentPart?.isEmpty == true ? nil : fragmentPart)
}

// MARK: - XML Sub-Parsers

private final class ContainerXMLParser: NSObject, XMLParserDelegate {
    private var rootPath: String?

    static func parse(data: Data) -> String? {
        let delegate = ContainerXMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.rootPath
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let local = elementName.split(separator: ":").last.map(String.init)?.lowercased() ?? elementName.lowercased()
        if local == "rootfile", let fullPath = attributeDict["full-path"], !fullPath.isEmpty {
            rootPath = fullPath
            parser.abortParsing()
        }
    }
}

private struct OPFManifestItem {
    let id: String
    let href: String
    let mediaType: String
    let properties: String
}

private struct OPFSpineRef {
    let idref: String
    let linear: Bool
}

private struct ParsedOPF {
    var title: String = ""
    var authors: [String] = []
    var language: String?
    var publisher: String?
    var summary: String?
    var coverMetaID: String?
    var manifest: [String: OPFManifestItem] = [:]
    var spineTOCId: String?
    var spineItemRefs: [OPFSpineRef] = []
}

private final class OPFXMLParser: NSObject, XMLParserDelegate {
    private var result = ParsedOPF()
    private var currentElement: String = ""
    private var currentText: String = ""
    private var insideMetadata = false

    static func parse(data: Data) throws -> ParsedOPF {
        let delegate = OPFXMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        if delegate.result.manifest.isEmpty && delegate.result.spineItemRefs.isEmpty {
            throw EPUBParserError.invalidOPF
        }
        return delegate.result
    }

    private func localName(_ elementName: String) -> String {
        elementName.split(separator: ":").last.map(String.init)?.lowercased() ?? elementName.lowercased()
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let local = localName(elementName)
        currentElement = local
        currentText = ""

        switch local {
        case "metadata":
            insideMetadata = true
        case "meta":
            if insideMetadata {
                let nameAttr = attributeDict["name"]?.lowercased()
                let contentAttr = attributeDict["content"]
                if nameAttr == "cover", let content = contentAttr, !content.isEmpty {
                    result.coverMetaID = content
                }
            }
        case "item":
            if let id = attributeDict["id"], let href = attributeDict["href"] {
                let mediaType = attributeDict["media-type"] ?? ""
                let properties = attributeDict["properties"] ?? ""
                result.manifest[id] = OPFManifestItem(
                    id: id,
                    href: href,
                    mediaType: mediaType,
                    properties: properties
                )
            }
        case "spine":
            result.spineTOCId = attributeDict["toc"]
        case "itemref":
            if let idref = attributeDict["idref"] {
                let linear = (attributeDict["linear"]?.lowercased() ?? "yes") != "no"
                result.spineItemRefs.append(OPFSpineRef(idref: idref, linear: linear))
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText.append(string)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let local = localName(elementName)
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if insideMetadata {
            switch local {
            case "title":
                if result.title.isEmpty && !trimmed.isEmpty {
                    result.title = trimmed
                }
            case "creator":
                if !trimmed.isEmpty {
                    result.authors.append(trimmed)
                }
            case "language":
                if result.language == nil && !trimmed.isEmpty {
                    result.language = trimmed
                }
            case "publisher":
                if result.publisher == nil && !trimmed.isEmpty {
                    result.publisher = trimmed
                }
            case "description":
                if result.summary == nil && !trimmed.isEmpty {
                    result.summary = trimmed
                }
            case "metadata":
                insideMetadata = false
            default:
                break
            }
        }
        currentText = ""
    }
}

// MARK: - EPUB 2 NCX Parser

private final class NCXXMLParser: NSObject, XMLParserDelegate {
    private final class MutableNavNode {
        var title: String = ""
        var rawSrc: String = ""
        var children: [MutableNavNode] = []
    }

    private let baseDir: String
    private var rootNodes: [MutableNavNode] = []
    private var stack: [MutableNavNode] = []
    private var insideNavLabel = false
    private var insideText = false
    private var currentText = ""

    init(baseDir: String) {
        self.baseDir = baseDir
    }

    static func parse(data: Data, baseDir: String) -> [TOCItem] {
        let delegate = NCXXMLParser(baseDir: baseDir)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.buildTOCItems(from: delegate.rootNodes)
    }

    private func localName(_ elementName: String) -> String {
        elementName.split(separator: ":").last.map(String.init)?.lowercased() ?? elementName.lowercased()
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let local = localName(elementName)
        switch local {
        case "navpoint":
            let node = MutableNavNode()
            if let parent = stack.last {
                parent.children.append(node)
            } else {
                rootNodes.append(node)
            }
            stack.append(node)
        case "navlabel":
            insideNavLabel = true
        case "text":
            if insideNavLabel {
                insideText = true
                currentText = ""
            }
        case "content":
            if let src = attributeDict["src"], let current = stack.last {
                current.rawSrc = src
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if insideText {
            currentText.append(string)
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let local = localName(elementName)
        switch local {
        case "text":
            if insideText, let current = stack.last {
                current.title = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            insideText = false
            currentText = ""
        case "navlabel":
            insideNavLabel = false
        case "navpoint":
            if !stack.isEmpty {
                stack.removeLast()
            }
        default:
            break
        }
    }

    private func buildTOCItems(from nodes: [MutableNavNode]) -> [TOCItem] {
        nodes.compactMap { node in
            let children = buildTOCItems(from: node.children)
            let split = splitHrefAndFragment(node.rawSrc, baseDir: baseDir)
            if node.title.isEmpty && children.isEmpty {
                return nil
            }
            return TOCItem(
                title: node.title.isEmpty ? split.href : node.title,
                href: split.href,
                fragment: split.fragment,
                children: children
            )
        }
    }
}

// MARK: - EPUB 3 Nav XHTML Parser

private final class NavXHTMLParser: NSObject, XMLParserDelegate {
    private final class MutableLI {
        var title: String = ""
        var rawHref: String = ""
        var children: [MutableLI] = []
    }

    private let baseDir: String
    private var inTargetNav = false
    private var navDepth = 0
    private var foundExplicitTOCNav = false
    private var rootItems: [MutableLI] = []
    private var liStack: [MutableLI] = []
    private var insideAnchor = false
    private var anchorText = ""

    init(baseDir: String) {
        self.baseDir = baseDir
    }

    static func parse(data: Data, baseDir: String) -> [TOCItem] {
        let delegate = NavXHTMLParser(baseDir: baseDir)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.buildTOCItems(from: delegate.rootItems)
    }

    static func parseFallbackHTML(_ html: String, baseDir: String) -> [TOCItem] {
        // Extract <nav ... epub:type="toc" ...>...</nav> or first <nav>...</nav>
        let navRegex = try? NSRegularExpression(
            pattern: "<nav[^>]*>([\\s\\S]*?)</nav>",
            options: [.caseInsensitive]
        )
        let matches = navRegex?.matches(in: html, range: NSRange(html.startIndex..., in: html)) ?? []
        var targetHTML = html
        for match in matches {
            if let fullRange = Range(match.range(at: 0), in: html) {
                let fullStr = String(html[fullRange])
                if fullStr.lowercased().contains("toc") {
                    targetHTML = fullStr
                    break
                } else if targetHTML == html {
                    targetHTML = fullStr
                }
            }
        }

        let linkRegex = try? NSRegularExpression(
            pattern: "<a[^>]+href\\s*=\\s*[\"']([^\"']+)[\"'][^>]*>([\\s\\S]*?)</a>",
            options: [.caseInsensitive]
        )
        let linkMatches = linkRegex?.matches(in: targetHTML, range: NSRange(targetHTML.startIndex..., in: targetHTML)) ?? []

        return linkMatches.compactMap { match in
            guard let hrefRange = Range(match.range(at: 1), in: targetHTML),
                  let titleRange = Range(match.range(at: 2), in: targetHTML) else {
                return nil
            }
            let rawHref = String(targetHTML[hrefRange])
            let rawTitle = String(targetHTML[titleRange])
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTitle.isEmpty else { return nil }
            let split = splitHrefAndFragment(rawHref, baseDir: baseDir)
            return TOCItem(title: rawTitle, href: split.href, fragment: split.fragment, children: [])
        }
    }

    private func localName(_ elementName: String) -> String {
        elementName.split(separator: ":").last.map(String.init)?.lowercased() ?? elementName.lowercased()
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let local = localName(elementName)
        if local == "nav" {
            let epubType = (attributeDict["epub:type"] ?? attributeDict["type"] ?? attributeDict["role"] ?? "").lowercased()
            let isExplicitTOC = epubType.split(separator: " ").contains("toc") || epubType == "doc-toc"
            if isExplicitTOC {
                // Reset if we previously parsed a non-toc nav
                if !foundExplicitTOCNav {
                    rootItems.removeAll()
                    liStack.removeAll()
                }
                foundExplicitTOCNav = true
                inTargetNav = true
                navDepth = 1
            } else if !foundExplicitTOCNav && rootItems.isEmpty {
                inTargetNav = true
                navDepth = 1
            } else if inTargetNav {
                navDepth += 1
            }
            return
        }

        guard inTargetNav else { return }

        switch local {
        case "li":
            let item = MutableLI()
            if let parent = liStack.last {
                parent.children.append(item)
            } else {
                rootItems.append(item)
            }
            liStack.append(item)
        case "a":
            if let current = liStack.last, current.rawHref.isEmpty {
                current.rawHref = attributeDict["href"] ?? ""
                insideAnchor = true
                anchorText = ""
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if insideAnchor {
            anchorText.append(string)
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let local = localName(elementName)
        if local == "nav" && inTargetNav {
            navDepth -= 1
            if navDepth <= 0 {
                inTargetNav = false
            }
            return
        }

        guard inTargetNav else { return }

        switch local {
        case "a":
            if insideAnchor, let current = liStack.last {
                current.title = anchorText
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            insideAnchor = false
            anchorText = ""
        case "li":
            if !liStack.isEmpty {
                liStack.removeLast()
            }
        default:
            break
        }
    }

    private func buildTOCItems(from nodes: [MutableLI]) -> [TOCItem] {
        nodes.compactMap { node in
            let children = buildTOCItems(from: node.children)
            let split = splitHrefAndFragment(node.rawHref, baseDir: baseDir)
            if node.title.isEmpty && children.isEmpty {
                return nil
            }
            return TOCItem(
                title: node.title.isEmpty ? split.href : node.title,
                href: split.href,
                fragment: split.fragment,
                children: children
            )
        }
    }
}
