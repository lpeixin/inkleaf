import XCTest
@testable import InkLeafCore

final class StorageAndLocalizationTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("InkLeafStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testSystemLanguageAutoDetection() {
        XCTAssertEqual(AppLanguage.detectSystemDefault(preferredLanguages: ["zh-Hans-CN", "en-US"]), .chinese)
        XCTAssertEqual(AppLanguage.detectSystemDefault(preferredLanguages: ["zh-Hant-TW"]), .chinese)
        XCTAssertEqual(AppLanguage.detectSystemDefault(preferredLanguages: ["en-US", "zh-Hans"]), .english)
        XCTAssertEqual(AppLanguage.detectSystemDefault(preferredLanguages: ["ja-JP"]), .english)
        XCTAssertEqual(AppLanguage.detectSystemDefault(preferredLanguages: []), .english)
    }

    @MainActor
    func testShelvesFilteringAndPersistence() {
        let storage = StorageService(baseDirectory: tempRoot)
        let vm = LibraryViewModel(storage: storage, preferredLanguages: ["en-US"])

        XCTAssertEqual(vm.settings.language, .english)
        XCTAssertEqual(vm.localization.uiLabel(.allBooks), "ALL BOOKS")

        // Switch language live and verify persistence
        vm.updateSettings { $0.language = .chinese }
        XCTAssertEqual(vm.localization.t(.allBooks), "全部书籍")

        // Add sample books directly
        let bookA = Book(
            title: "Design Patterns",
            author: "Gamma",
            folderName: "a",
            opfRelativePath: "content.opf",
            spine: [
                SpineChapter(id: "c1", href: "c1.xhtml", title: "C1", byteWeight: 500),
                SpineChapter(id: "c2", href: "c2.xhtml", title: "C2", byteWeight: 500)
            ],
            toc: []
        )
        let bookB = Book(
            title: "史记选读",
            author: "司马迁",
            folderName: "b",
            opfRelativePath: "content.opf",
            spine: [SpineChapter(id: "c1", href: "c1.xhtml", title: "C1", byteWeight: 1000)],
            toc: []
        )
        vm.books = [bookA, bookB]

        // Create shelves and test duplicate rejection
        guard case .success(let techShelf) = vm.createShelf(name: "Tech") else {
            return XCTFail("Expected Tech shelf creation to succeed")
        }
        guard case .success(let historyShelf) = vm.createShelf(name: "History") else {
            return XCTFail("Expected History shelf creation to succeed")
        }
        if case .failure(.duplicateName) = vm.createShelf(name: "tech") {
            // Expected
        } else {
            XCTFail("Expected duplicate shelf name error")
        }

        // Assign shelves (multi-shelf support)
        vm.setBookShelves(bookID: bookA.id, shelfIDs: [techShelf.id, historyShelf.id])
        vm.setBookShelves(bookID: bookB.id, shelfIDs: [historyShelf.id])

        vm.selectedShelfID = techShelf.id
        XCTAssertEqual(vm.filteredBooks.map(\.id), [bookA.id])

        vm.selectedShelfID = historyShelf.id
        XCTAssertEqual(vm.filteredBooks.count, 2)

        // Update reading progress and verify status filtering
        vm.selectedShelfID = nil
        vm.updateBookProgress(bookID: bookA.id, chapterIndex: 0, chapterProgress: 0.5)
        vm.markAsFinished(bookID: bookB.id)

        vm.statusFilter = .reading
        XCTAssertEqual(vm.filteredBooks.map(\.id), [bookA.id])
        XCTAssertEqual(vm.filteredBooks.first?.progress.percentageInt, 25)

        vm.statusFilter = .finished
        XCTAssertEqual(vm.filteredBooks.map(\.id), [bookB.id])

        // Verify persistence reload from disk
        let reloaded = LibraryViewModel(storage: storage, preferredLanguages: ["en-US"])
        XCTAssertEqual(reloaded.settings.language, .chinese)
        XCTAssertEqual(reloaded.shelves.count, 2)
        XCTAssertEqual(reloaded.books.count, 2)
        XCTAssertEqual(reloaded.books.first(where: { $0.id == bookB.id })?.progress.status, .finished)

        // Rename & delete shelf
        _ = reloaded.renameShelf(id: techShelf.id, newName: "Engineering")
        XCTAssertEqual(reloaded.shelves.first(where: { $0.id == techShelf.id })?.name, "Engineering")
        reloaded.deleteShelf(id: techShelf.id)
        XCTAssertFalse(reloaded.books.first(where: { $0.id == bookA.id })?.shelfIDs.contains(techShelf.id) ?? true)
    }
}
