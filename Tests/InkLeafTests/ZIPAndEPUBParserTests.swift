import XCTest
import AppKit
@testable import InkLeafCore

final class ZIPAndEPUBParserTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("InkLeafTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    /// Generates a real 1x1 valid PNG image for testing cover extraction.
    private func makeSamplePNGData() -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 8,
            pixelsHigh: 12,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(srgbRed: 0.2, green: 0.2, blue: 0.2, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 8, height: 12).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    /// Packs a directory tree into a standard deflated .epub archive using `/usr/bin/zip`.
    private func createEPUBArchive(from sourceDir: URL, outputURL: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = sourceDir
        process.arguments = ["-r", "-q", outputURL.path, "."]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "zip command should succeed")
    }

    func testEPUB3ImportExtractsMetadataCoverSpineAndNavTOC() throws {
        let stagingDir = tempRoot.appendingPathComponent("epub3-staging", isDirectory: true)
        let metaInf = stagingDir.appendingPathComponent("META-INF", isDirectory: true)
        let oebps = stagingDir.appendingPathComponent("OEBPS", isDirectory: true)
        let images = oebps.appendingPathComponent("images", isDirectory: true)
        try FileManager.default.createDirectory(at: metaInf, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)

        try "application/epub+zip".write(
            to: stagingDir.appendingPathComponent("mimetype"),
            atomically: true,
            encoding: .utf8
        )

        let containerXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
        """
        try containerXML.write(to: metaInf.appendingPathComponent("container.xml"), atomically: true, encoding: .utf8)

        let opfXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:title>墨页测试手册</dc:title>
            <dc:creator>林清墨</dc:creator>
            <dc:language>zh-CN</dc:language>
            <dc:publisher>纸页出版社</dc:publisher>
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            <item id="cover" href="images/cover.png" media-type="image/png" properties="cover-image"/>
            <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
            <item id="ch2" href="ch2.xhtml" media-type="application/xhtml+xml"/>
          </manifest>
          <spine>
            <itemref idref="ch1"/>
            <itemref idref="ch2"/>
          </spine>
        </package>
        """
        try opfXML.write(to: oebps.appendingPathComponent("content.opf"), atomically: true, encoding: .utf8)

        let navXHTML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
        <body>
          <nav epub:type="toc">
            <ol>
              <li>
                <a href="ch1.xhtml">第一章 纸张与墨迹</a>
                <ol>
                  <li><a href="ch1.xhtml#sec1">第一节 宣纸色调</a></li>
                </ol>
              </li>
              <li><a href="ch2.xhtml">第二章 沉浸阅读</a></li>
            </ol>
          </nav>
        </body>
        </html>
        """
        try navXHTML.write(to: oebps.appendingPathComponent("nav.xhtml"), atomically: true, encoding: .utf8)

        let ch1 = """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml"><body><h1>第一章 纸张与墨迹</h1><p id="sec1">这是一段测试正文内容，用于验证 EPUB3 解析与权重计算。</p></body></html>
        """
        let ch2 = """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml"><body><h1>第二章 沉浸阅读</h1><p>第二章正文内容。</p></body></html>
        """
        try ch1.write(to: oebps.appendingPathComponent("ch1.xhtml"), atomically: true, encoding: .utf8)
        try ch2.write(to: oebps.appendingPathComponent("ch2.xhtml"), atomically: true, encoding: .utf8)
        try makeSamplePNGData().write(to: images.appendingPathComponent("cover.png"))

        let epubURL = tempRoot.appendingPathComponent("sample3.epub")
        try createEPUBArchive(from: stagingDir, outputURL: epubURL)

        let storage = StorageService(baseDirectory: tempRoot.appendingPathComponent("AppSupport", isDirectory: true))
        let parser = EPUBParser(storage: storage)

        let book = try parser.importEPUB(from: epubURL)
        XCTAssertEqual(book.title, "墨页测试手册")
        XCTAssertEqual(book.author, "林清墨")
        XCTAssertEqual(book.languageCode, "zh-CN")
        XCTAssertEqual(book.spine.count, 2)
        XCTAssertEqual(book.spine[0].href, "OEBPS/ch1.xhtml")
        XCTAssertEqual(book.spine[0].title, "第一章 纸张与墨迹")
        XCTAssertEqual(book.toc.count, 2)
        XCTAssertEqual(book.toc[0].children.count, 1)
        XCTAssertEqual(book.toc[0].children[0].fragment, "sec1")
        XCTAssertNotNil(storage.coverURL(for: book))
    }

    func testEPUB2ImportExtractsNCXAndMetaCover() throws {
        let stagingDir = tempRoot.appendingPathComponent("epub2-staging", isDirectory: true)
        let metaInf = stagingDir.appendingPathComponent("META-INF", isDirectory: true)
        let textDir = stagingDir.appendingPathComponent("text", isDirectory: true)
        try FileManager.default.createDirectory(at: metaInf, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: textDir, withIntermediateDirectories: true)

        let containerXML = """
        <?xml version="1.0"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="package.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
        """
        try containerXML.write(to: metaInf.appendingPathComponent("container.xml"), atomically: true, encoding: .utf8)

        let opfXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="2.0">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:title>Quiet Pages</dc:title>
            <dc:creator>Ada Lovelace</dc:creator>
            <meta name="cover" content="cover-img"/>
          </metadata>
          <manifest>
            <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
            <item id="cover-img" href="cover.png" media-type="image/png"/>
            <item id="p1" href="text/part1.xhtml" media-type="application/xhtml+xml"/>
          </manifest>
          <spine toc="ncx">
            <itemref idref="p1"/>
          </spine>
        </package>
        """
        try opfXML.write(to: stagingDir.appendingPathComponent("package.opf"), atomically: true, encoding: .utf8)

        let ncxXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
          <navMap>
            <navPoint id="np1" playOrder="1">
              <navLabel><text>Part One</text></navLabel>
              <content src="text/part1.xhtml#start"/>
            </navPoint>
          </navMap>
        </ncx>
        """
        try ncxXML.write(to: stagingDir.appendingPathComponent("toc.ncx"), atomically: true, encoding: .utf8)

        let part1 = "<html><body><h1 id=\"start\">Part One</h1><p>Hello paper world.</p></body></html>"
        try part1.write(to: textDir.appendingPathComponent("part1.xhtml"), atomically: true, encoding: .utf8)
        try makeSamplePNGData().write(to: stagingDir.appendingPathComponent("cover.png"))

        let epubURL = tempRoot.appendingPathComponent("sample2.epub")
        try createEPUBArchive(from: stagingDir, outputURL: epubURL)

        let storage = StorageService(baseDirectory: tempRoot.appendingPathComponent("AppSupport2", isDirectory: true))
        let parser = EPUBParser(storage: storage)

        let book = try parser.importEPUB(from: epubURL)
        XCTAssertEqual(book.title, "Quiet Pages")
        XCTAssertEqual(book.author, "Ada Lovelace")
        XCTAssertEqual(book.toc.count, 1)
        XCTAssertEqual(book.toc[0].title, "Part One")
        XCTAssertEqual(book.toc[0].fragment, "start")
        XCTAssertEqual(book.spineIndex(forHref: book.toc[0].href), 0)
        XCTAssertNotNil(storage.coverURL(for: book))
    }

    func testURLSchemeHandlerDetectsExtensionlessXHTMLAndImages() {
        let xhtmlData = "<?xml version=\"1.0\"?><html xmlns=\"http://www.w3.org/1999/xhtml\"><body>Hi</body></html>".data(using: .utf8)!
        let (xhtmlMime, isText) = EPUBURLSchemeHandler.detectMIMEType(
            for: URL(fileURLWithPath: "/tmp/EPUB/xhtml/Chapter1"),
            data: xhtmlData
        )
        XCTAssertEqual(xhtmlMime, "application/xhtml+xml")
        XCTAssertTrue(isText)

        let pngData = makeSamplePNGData()
        let (pngMime, isPngText) = EPUBURLSchemeHandler.detectMIMEType(
            for: URL(fileURLWithPath: "/tmp/EPUB/images/img_noext"),
            data: pngData
        )
        XCTAssertEqual(pngMime, "image/png")
        XCTAssertFalse(isPngText)

        let url = EPUBURLSchemeHandler.makeURL(relativeHref: "EPUB/xhtml/Chapter1")
        XCTAssertNotNil(url)
        XCTAssertEqual(EPUBURLSchemeHandler.relativePath(from: url!), "EPUB/xhtml/Chapter1")
    }

    func testOverallProgressScrubberMapping() {
        let book = Book(
            title: "Test",
            author: "Author",
            folderName: "f",
            opfRelativePath: "content.opf",
            spine: [
                SpineChapter(id: "c1", href: "c1", title: "C1", byteWeight: 200),
                SpineChapter(id: "c2", href: "c2", title: "C2", byteWeight: 800)
            ],
            toc: []
        )
        let locStart = book.chapterLocation(forOverallProgress: 0.1)
        XCTAssertEqual(locStart.chapterIndex, 0)
        XCTAssertEqual(locStart.chapterFraction, 0.5, accuracy: 0.01)

        let locMid = book.chapterLocation(forOverallProgress: 0.6)
        XCTAssertEqual(locMid.chapterIndex, 1)
        XCTAssertEqual(locMid.chapterFraction, 0.5, accuracy: 0.01)
    }
}
