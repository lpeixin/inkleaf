import Foundation

public struct LibraryDatabase: Codable, Sendable {
    public var schemaVersion: Int
    public var books: [Book]
    public var shelves: [Shelf]

    public init(schemaVersion: Int = 1, books: [Book] = [], shelves: [Shelf] = []) {
        self.schemaVersion = schemaVersion
        self.books = books
        self.shelves = shelves
    }
}

public final class StorageService: @unchecked Sendable {
    public let baseDirectory: URL
    public let booksDirectory: URL
    public let libraryFileURL: URL
    public let settingsFileURL: URL

    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let customBase = baseDirectory {
            self.baseDirectory = customBase
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.baseDirectory = appSupport.appendingPathComponent("InkLeaf", isDirectory: true)
        }
        self.booksDirectory = self.baseDirectory.appendingPathComponent("Books", isDirectory: true)
        self.libraryFileURL = self.baseDirectory.appendingPathComponent("library.json")
        self.settingsFileURL = self.baseDirectory.appendingPathComponent("settings.json")

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        ensureDirectoriesExist()
    }

    public func ensureDirectoriesExist() {
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: booksDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Library Database Persistence

    public func loadLibrary() -> LibraryDatabase {
        guard fileManager.fileExists(atPath: libraryFileURL.path),
              let data = try? Data(contentsOf: libraryFileURL),
              let db = try? decoder.decode(LibraryDatabase.self, from: data) else {
            return LibraryDatabase()
        }
        return db
    }

    public func saveLibrary(_ database: LibraryDatabase) throws {
        ensureDirectoriesExist()
        let data = try encoder.encode(database)
        try data.write(to: libraryFileURL, options: [.atomic])
    }

    // MARK: - App Settings Persistence

    public func loadSettings(preferredLanguages: [String] = Locale.preferredLanguages) -> AppSettings {
        if fileManager.fileExists(atPath: settingsFileURL.path),
           let data = try? Data(contentsOf: settingsFileURL),
           let settings = try? decoder.decode(AppSettings.self, from: data) {
            return settings
        }
        let detected = AppSettings(language: AppLanguage.detectSystemDefault(preferredLanguages: preferredLanguages))
        try? saveSettings(detected)
        return detected
    }

    public func saveSettings(_ settings: AppSettings) throws {
        ensureDirectoriesExist()
        let data = try encoder.encode(settings)
        try data.write(to: settingsFileURL, options: [.atomic])
    }

    // MARK: - Book File Paths

    public func bookDirectory(for folderName: String) -> URL {
        booksDirectory.appendingPathComponent(folderName, isDirectory: true)
    }

    public func extractedDirectory(for book: Book) -> URL {
        bookDirectory(for: book.folderName).appendingPathComponent("extracted", isDirectory: true)
    }

    public func coverURL(for book: Book) -> URL? {
        guard let relative = book.coverRelativePath, !relative.isEmpty else { return nil }
        let url = bookDirectory(for: book.folderName).appendingPathComponent(relative)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    public func chapterURL(for book: Book, chapterIndex: Int) -> URL? {
        guard book.spine.indices.contains(chapterIndex) else { return nil }
        let relativeHref = book.spine[chapterIndex].href
        return extractedDirectory(for: book).appendingPathComponent(relativeHref)
    }

    public func deleteBookFiles(for book: Book) {
        let dir = bookDirectory(for: book.folderName)
        if fileManager.fileExists(atPath: dir.path) {
            try? fileManager.removeItem(at: dir)
        }
    }
}
