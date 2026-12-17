import Foundation
import Observation

public enum InitialChapterPosition: Equatable, Sendable {
    case start
    case end
    case fraction(Double)
    case fragment(String)
}

public struct ReaderCommand: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case nextPage
        case prevPage
        case goToFragment(String)
        case goToFraction(Double)
    }

    public let id = UUID()
    public let action: Action

    public init(_ action: Action) {
        self.action = action
    }
}

@Observable
@MainActor
public final class ReaderViewModel {
    public let libraryViewModel: LibraryViewModel
    public let bookID: UUID

    public var chapterIndex: Int
    public var initialPosition: InitialChapterPosition
    public var currentPage: Int = 1
    public var totalPages: Int = 1
    public var chapterProgress: Double
    public var overallProgress: Double

    public var isChromeVisible: Bool = true
    public var isTOCOpen: Bool = false
    public var isSettingsOpen: Bool = false
    public var showEndOfBookNotice: Bool = false

    public var pendingCommand: ReaderCommand? = nil
    /// Incremented whenever the chapter must reload even if index is unchanged
    public var chapterLoadToken: UUID = UUID()

    private var saveTask: Task<Void, Never>?
    private var endNoticeTask: Task<Void, Never>?

    public init(libraryViewModel: LibraryViewModel, book: Book) {
        self.libraryViewModel = libraryViewModel
        self.bookID = book.id
        let clampedChapter = min(max(book.progress.chapterIndex, 0), max(0, book.spine.count - 1))
        self.chapterIndex = clampedChapter
        self.chapterProgress = book.progress.chapterProgress
        self.overallProgress = book.progress.overallProgress
        self.initialPosition = .fraction(book.progress.chapterProgress)
    }

    public var book: Book? {
        libraryViewModel.books.first(where: { $0.id == bookID })
    }

    public var l10n: LocalizationManager {
        libraryViewModel.localization
    }

    public var settings: AppSettings {
        libraryViewModel.settings
    }

    public var extractedRootURL: URL? {
        guard let book else { return nil }
        return libraryViewModel.storage.extractedDirectory(for: book)
    }

    public var currentChapterHref: String? {
        guard let book, book.spine.indices.contains(chapterIndex) else { return nil }
        return book.spine[chapterIndex].href
    }

    public var currentChapterURL: URL? {
        guard let book else { return nil }
        return libraryViewModel.storage.chapterURL(for: book, chapterIndex: chapterIndex)
    }

    public var currentChapterTitle: String {
        guard let book, book.spine.indices.contains(chapterIndex) else { return "" }
        return book.spine[chapterIndex].title
    }

    public var hasPreviousChapter: Bool {
        chapterIndex > 0
    }

    public var hasNextChapter: Bool {
        guard let book else { return false }
        return chapterIndex + 1 < book.spine.count
    }

    /// Unified percentage matching the Library's `ReadingProgress.percentageInt`.
    public var percentageInt: Int {
        if let progress = book?.progress {
            if progress.isFinished { return 100 }
            let pct = Int((overallProgress * 100).rounded())
            if progress.status == .reading && pct == 0 {
                return 1
            }
            return min(max(pct, 0), 99)
        }
        return min(max(Int((overallProgress * 100).rounded()), 0), 100)
    }

    // MARK: - Navigation

    public func toggleChrome() {
        isChromeVisible.toggle()
        if !isChromeVisible {
            isSettingsOpen = false
        }
    }

    public func nextPage() {
        pendingCommand = ReaderCommand(.nextPage)
    }

    public func previousPage() {
        pendingCommand = ReaderCommand(.prevPage)
    }

    public func goToNextChapter() {
        guard let book, chapterIndex + 1 < book.spine.count else {
            // Reached end of book — explicitly mark finished and show brief E-Ink notice
            saveProgressImmediately(chapterIndex: chapterIndex, fraction: 1.0, isFinished: true)
            triggerEndOfBookNotice()
            return
        }
        chapterIndex += 1
        initialPosition = .start
        chapterProgress = 0
        currentPage = 1
        totalPages = 1
        chapterLoadToken = UUID()
        saveProgressImmediately(chapterIndex: chapterIndex, fraction: 0, isFinished: false)
    }

    public func goToPreviousChapter(landAtEnd: Bool) {
        guard chapterIndex > 0 else { return }
        chapterIndex -= 1
        initialPosition = landAtEnd ? .end : .start
        chapterProgress = landAtEnd ? 1.0 : 0.0
        currentPage = 1
        totalPages = 1
        chapterLoadToken = UUID()
        saveProgressImmediately(chapterIndex: chapterIndex, fraction: chapterProgress, isFinished: false)
    }

    /// Interactive scrubber jump to any overall progress (0.0 ... 1.0) across the book.
    public func scrubToOverallProgress(_ ratio: Double) {
        guard let book, !book.spine.isEmpty else { return }
        let clamped = min(max(ratio, 0), 1)
        let target = book.chapterLocation(forOverallProgress: clamped)

        if target.chapterIndex == chapterIndex {
            chapterProgress = target.chapterFraction
            overallProgress = clamped
            pendingCommand = ReaderCommand(.goToFraction(target.chapterFraction))
            scheduleProgressSave()
        } else {
            chapterIndex = target.chapterIndex
            initialPosition = .fraction(target.chapterFraction)
            chapterProgress = target.chapterFraction
            overallProgress = clamped
            currentPage = 1
            totalPages = 1
            chapterLoadToken = UUID()
            saveProgressImmediately(chapterIndex: target.chapterIndex, fraction: target.chapterFraction, isFinished: false)
        }
    }

    public func jumpToTOCItem(_ item: TOCItem) {
        guard let book, let targetIndex = book.spineIndex(forHref: item.href) else { return }
        isTOCOpen = false
        if targetIndex == chapterIndex {
            if let fragment = item.fragment, !fragment.isEmpty {
                pendingCommand = ReaderCommand(.goToFragment(fragment))
            } else {
                pendingCommand = ReaderCommand(.goToFraction(0))
            }
            return
        }
        chapterIndex = targetIndex
        if let fragment = item.fragment, !fragment.isEmpty {
            initialPosition = .fragment(fragment)
        } else {
            initialPosition = .start
        }
        chapterProgress = 0
        chapterLoadToken = UUID()
        saveProgressImmediately(chapterIndex: chapterIndex, fraction: 0, isFinished: false)
    }

    public func handleInternalLink(targetURL: URL) -> Bool {
        guard let book else { return false }

        let normalizedHref: String
        if targetURL.scheme?.lowercased() == EPUBURLSchemeHandler.scheme {
            guard let rel = EPUBURLSchemeHandler.relativePath(from: targetURL) else { return false }
            normalizedHref = rel
        } else if targetURL.isFileURL, let rootURL = extractedRootURL {
            let rootPath = rootURL.standardizedFileURL.path
            let targetPath = targetURL.standardizedFileURL.path
            guard targetPath.hasPrefix(rootPath) else { return false }
            var relativePath = String(targetPath.dropFirst(rootPath.count))
            if relativePath.hasPrefix("/") {
                relativePath.removeFirst()
            }
            normalizedHref = normalizeRelativePath(href: relativePath, baseDir: "")
        } else {
            return false
        }

        let fragment = targetURL.fragment
        guard let targetIndex = book.spineIndex(forHref: normalizedHref) else { return false }

        if targetIndex == chapterIndex {
            if let fragment, !fragment.isEmpty {
                pendingCommand = ReaderCommand(.goToFragment(fragment))
                return true
            }
            return false
        }

        chapterIndex = targetIndex
        if let fragment, !fragment.isEmpty {
            initialPosition = .fragment(fragment)
        } else {
            initialPosition = .start
        }
        chapterProgress = 0
        chapterLoadToken = UUID()
        saveProgressImmediately(chapterIndex: chapterIndex, fraction: 0, isFinished: false)
        return true
    }

    // MARK: - Progress Sync

    public func handleWebProgressUpdate(currentPage: Int, totalPages: Int, fraction: Double) {
        self.currentPage = max(1, currentPage)
        self.totalPages = max(1, totalPages)
        let clamped = min(max(fraction, 0), 1)
        self.chapterProgress = clamped
        if let book {
            self.overallProgress = book.calculateOverallProgress(
                chapterIndex: chapterIndex,
                chapterFraction: clamped
            )
        }
        scheduleProgressSave()
    }

    private func scheduleProgressSave() {
        saveTask?.cancel()
        let chIndex = chapterIndex
        let chProgress = chapterProgress
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled, let self else { return }
            self.libraryViewModel.updateBookProgress(
                bookID: self.bookID,
                chapterIndex: chIndex,
                chapterProgress: chProgress
            )
        }
    }

    public func saveProgressImmediately(
        chapterIndex: Int? = nil,
        fraction: Double? = nil,
        isFinished: Bool? = nil
    ) {
        saveTask?.cancel()
        let chIndex = chapterIndex ?? self.chapterIndex
        let chFrac = fraction ?? self.chapterProgress
        libraryViewModel.updateBookProgress(
            bookID: bookID,
            chapterIndex: chIndex,
            chapterProgress: chFrac,
            isFinished: isFinished
        )
        if let updated = book {
            overallProgress = updated.progress.overallProgress
        }
    }

    private func triggerEndOfBookNotice() {
        endNoticeTask?.cancel()
        showEndOfBookNotice = true
        endNoticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled, let self else { return }
            self.showEndOfBookNotice = false
        }
    }
}
