import Foundation
import Observation
import AppKit
import UniformTypeIdentifiers

public enum ShelfError: LocalizedError {
    case emptyName
    case duplicateName

    public var errorDescription: String? {
        switch self {
        case .emptyName: return "Shelf name cannot be empty."
        case .duplicateName: return "A shelf with this name already exists."
        }
    }
}

@Observable
@MainActor
public final class LibraryViewModel {
    public let storage: StorageService
    public let parser: EPUBParser
    public let localization: LocalizationManager

    public var books: [Book] = []
    public var shelves: [Shelf] = []
    public var settings: AppSettings

    public var statusFilter: LibraryStatusFilter = .all
    public var selectedShelfID: UUID? = nil
    public var searchQuery: String = ""
    public var activeBookID: UUID? = nil

    public var isImporting: Bool = false
    public var importErrorMessage: String? = nil

    public init(storage: StorageService = StorageService(), preferredLanguages: [String] = Locale.preferredLanguages) {
        self.storage = storage
        self.parser = EPUBParser(storage: storage)

        let loadedSettings = storage.loadSettings(preferredLanguages: preferredLanguages)
        self.settings = loadedSettings
        self.localization = LocalizationManager(language: loadedSettings.language)

        let db = storage.loadLibrary()
        self.books = db.books
        self.shelves = db.shelves
    }

    // MARK: - Computed Queries

    public var activeBook: Book? {
        guard let activeBookID else { return nil }
        return books.first(where: { $0.id == activeBookID })
    }

    public var selectedShelf: Shelf? {
        guard let selectedShelfID else { return nil }
        return shelves.first(where: { $0.id == selectedShelfID })
    }

    private var booksInSelectedShelf: [Book] {
        guard let shelfID = selectedShelfID else { return books }
        return books.filter { $0.shelfIDs.contains(shelfID) }
    }

    public func count(for filter: LibraryStatusFilter) -> Int {
        let base = booksInSelectedShelf
        switch filter {
        case .all:
            return base.count
        case .reading:
            return base.filter { $0.progress.status == .reading }.count
        case .finished:
            return base.filter { $0.progress.status == .finished }.count
        }
    }

    public func bookCount(inShelf shelfID: UUID) -> Int {
        books.filter { $0.shelfIDs.contains(shelfID) }.count
    }

    public var filteredBooks: [Book] {
        var result = booksInSelectedShelf

        switch statusFilter {
        case .all:
            break
        case .reading:
            result = result.filter { $0.progress.status == .reading }
        case .finished:
            result = result.filter { $0.progress.status == .finished }
        }

        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmedQuery.isEmpty {
            result = result.filter { book in
                book.title.lowercased().contains(trimmedQuery)
                    || book.author.lowercased().contains(trimmedQuery)
            }
        }

        switch settings.librarySortOrder {
        case .recentRead:
            result.sort { lhs, rhs in
                let lDate = lhs.lastReadAt ?? lhs.addedAt
                let rDate = rhs.lastReadAt ?? rhs.addedAt
                return lDate > rDate
            }
        case .recentAdded:
            result.sort { $0.addedAt > $1.addedAt }
        case .title:
            result.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }

        return result
    }

    public func shelfNames(for book: Book) -> [String] {
        let lookup = Dictionary(uniqueKeysWithValues: shelves.map { ($0.id, $0.name) })
        return book.shelfIDs.compactMap { lookup[$0] }
    }

    // MARK: - Persistence Helpers

    private func persistLibrary() {
        let db = LibraryDatabase(books: books, shelves: shelves)
        try? storage.saveLibrary(db)
    }

    public func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        mutate(&settings)
        if localization.language != settings.language {
            localization.language = settings.language
        }
        try? storage.saveSettings(settings)
    }

    // MARK: - Book Import

    public func presentImportPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.title = localization.t(.importBook)
        if let epubType = UTType(filenameExtension: "epub") {
            panel.allowedContentTypes = [epubType]
        } else {
            panel.allowedContentTypes = [.data]
        }

        if panel.runModal() == .OK {
            importFiles(urls: panel.urls)
        }
    }

    public func importFiles(urls: [URL]) {
        let epubURLs = urls.filter { $0.pathExtension.lowercased() == "epub" }
        guard !epubURLs.isEmpty else {
            importErrorMessage = EPUBParserError.unsupportedExtension.localizedDescription
            return
        }

        isImporting = true
        let parser = self.parser
        let activeShelf = self.selectedShelfID

        Task {
            var imported: [Book] = []
            var errors: [String] = []

            for url in epubURLs {
                do {
                    var book = try await Task.detached(priority: .userInitiated) {
                        try parser.importEPUB(from: url)
                    }.value
                    if let activeShelf {
                        book.shelfIDs = [activeShelf]
                    }
                    imported.append(book)
                } catch {
                    errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }

            if !imported.isEmpty {
                books.insert(contentsOf: imported, at: 0)
                persistLibrary()
            }

            if !errors.isEmpty {
                importErrorMessage = errors.joined(separator: "\n")
            }

            isImporting = false
        }
    }

    // MARK: - Reading Lifecycle & Progress

    public func openBook(_ book: Book) {
        guard let idx = books.firstIndex(where: { $0.id == book.id }) else { return }
        books[idx].lastReadAt = Date()
        books[idx].progress.hasOpened = true
        persistLibrary()
        activeBookID = book.id
    }

    public func closeReader() {
        activeBookID = nil
    }

    public func updateBookProgress(
        bookID: UUID,
        chapterIndex: Int,
        chapterProgress: Double,
        isFinished: Bool? = nil
    ) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        let clampedChapter = min(max(chapterIndex, 0), max(0, books[idx].spine.count - 1))
        let clampedFraction = min(max(chapterProgress, 0), 1)
        let overall = books[idx].calculateOverallProgress(
            chapterIndex: clampedChapter,
            chapterFraction: clampedFraction
        )

        let isLastChapter = clampedChapter == max(0, books[idx].spine.count - 1)
        let reachedEnd = isLastChapter && clampedFraction >= 0.99
        let resolvedFinished: Bool
        if let explicitFinished = isFinished {
            resolvedFinished = explicitFinished
        } else {
            resolvedFinished = reachedEnd
        }

        books[idx].progress = ReadingProgress(
            chapterIndex: clampedChapter,
            chapterProgress: clampedFraction,
            overallProgress: resolvedFinished ? 1.0 : min(overall, 0.994),
            isFinished: resolvedFinished,
            hasOpened: true
        )
        books[idx].lastReadAt = Date()
        persistLibrary()
    }

    public func markAsFinished(bookID: UUID) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        let lastChapter = max(0, books[idx].spine.count - 1)
        books[idx].progress = ReadingProgress(
            chapterIndex: lastChapter,
            chapterProgress: 1.0,
            overallProgress: 1.0,
            isFinished: true,
            hasOpened: true
        )
        books[idx].lastReadAt = Date()
        persistLibrary()
    }

    public func markAsUnread(bookID: UUID) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[idx].progress = ReadingProgress(
            chapterIndex: 0,
            chapterProgress: 0,
            overallProgress: 0,
            isFinished: false,
            hasOpened: false
        )
        persistLibrary()
    }

    public func removeBook(bookID: UUID) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        let book = books.remove(at: idx)
        if activeBookID == bookID {
            activeBookID = nil
        }
        storage.deleteBookFiles(for: book)
        persistLibrary()
    }

    // MARK: - Custom Shelves CRUD

    @discardableResult
    public func createShelf(name: String) -> Result<Shelf, ShelfError> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyName) }
        if shelves.contains(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
            return .failure(.duplicateName)
        }
        let shelf = Shelf(name: trimmed)
        shelves.append(shelf)
        persistLibrary()
        return .success(shelf)
    }

    @discardableResult
    public func renameShelf(id: UUID, newName: String) -> Result<Void, ShelfError> {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyName) }
        if shelves.contains(where: { $0.id != id && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
            return .failure(.duplicateName)
        }
        guard let idx = shelves.firstIndex(where: { $0.id == id }) else { return .success(()) }
        shelves[idx].name = trimmed
        persistLibrary()
        return .success(())
    }

    public func deleteShelf(id: UUID) {
        shelves.removeAll { $0.id == id }
        if selectedShelfID == id {
            selectedShelfID = nil
        }
        for i in books.indices {
            books[i].shelfIDs.removeAll { $0 == id }
        }
        persistLibrary()
    }

    public func toggleBookShelf(bookID: UUID, shelfID: UUID) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        if let existing = books[idx].shelfIDs.firstIndex(of: shelfID) {
            books[idx].shelfIDs.remove(at: existing)
        } else {
            books[idx].shelfIDs.append(shelfID)
        }
        persistLibrary()
    }

    public func setBookShelves(bookID: UUID, shelfIDs: Set<UUID>) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        // Preserve shelf ordering as defined in `shelves`
        let ordered = shelves.map(\.id).filter { shelfIDs.contains($0) }
        books[idx].shelfIDs = ordered
        persistLibrary()
    }
}
