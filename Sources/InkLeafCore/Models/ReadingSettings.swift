import Foundation

public enum ReadingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case paginated
    case scroll

    public var id: String { rawValue }

    public var l10nKey: L10nKey {
        switch self {
        case .paginated: return .modePaginated
        case .scroll: return .modeScroll
        }
    }
}

public enum ReaderFontFamily: String, Codable, CaseIterable, Identifiable, Sendable {
    case songti
    case kaiti
    case heiti
    case charter
    case mono

    public var id: String { rawValue }

    public var l10nKey: L10nKey {
        switch self {
        case .songti: return .fontSongti
        case .kaiti: return .fontKaiti
        case .heiti: return .fontHeiti
        case .charter: return .fontCharter
        case .mono: return .fontMono
        }
    }

    public var cssFontFamily: String {
        switch self {
        case .songti:
            return "\"Songti SC\", \"STSong\", Georgia, serif"
        case .kaiti:
            return "\"Kaiti SC\", \"STKaiti\", Palatino, \"Palatino Linotype\", serif"
        case .heiti:
            return "\"PingFang SC\", -apple-system, BlinkMacSystemFont, \"Helvetica Neue\", sans-serif"
        case .charter:
            return "Charter, \"Songti SC\", \"STSong\", serif"
        case .mono:
            return "Menlo, \"PingFang SC\", \"SF Mono\", monospace"
        }
    }

    public var previewSample: String {
        switch self {
        case .songti: return "墨页 · Serif"
        case .kaiti: return "墨页 · Book"
        case .heiti: return "墨页 · Sans"
        case .charter: return "墨页 · Press"
        case .mono: return "墨页 · Mono"
        }
    }
}

public enum ReaderFontSize: Int, Codable, CaseIterable, Identifiable, Sendable {
    case small = 14
    case mediumSmall = 16
    case standard = 18
    case large = 20
    case extraLarge = 24

    public var id: Int { rawValue }

    public var pixelSize: Int { rawValue }

    public var l10nKey: L10nKey {
        switch self {
        case .small: return .sizeSmall
        case .mediumSmall: return .sizeMediumSmall
        case .standard: return .sizeStandard
        case .large: return .sizeLarge
        case .extraLarge: return .sizeExtraLarge
        }
    }
}

public enum LibraryViewMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case list
    case grid

    public var id: String { rawValue }
}

public enum LibrarySortOrder: String, Codable, CaseIterable, Identifiable, Sendable {
    case recentRead
    case recentAdded
    case title

    public var id: String { rawValue }

    public var l10nKey: L10nKey {
        switch self {
        case .recentRead: return .sortRecentRead
        case .recentAdded: return .sortRecentAdded
        case .title: return .sortTitle
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var language: AppLanguage
    public var readingMode: ReadingMode
    public var fontFamily: ReaderFontFamily
    public var fontSize: ReaderFontSize
    public var libraryViewMode: LibraryViewMode
    public var librarySortOrder: LibrarySortOrder
    public var coverEInkFilterEnabled: Bool

    public init(
        language: AppLanguage = AppLanguage.detectSystemDefault(),
        readingMode: ReadingMode = .paginated,
        fontFamily: ReaderFontFamily = .songti,
        fontSize: ReaderFontSize = .standard,
        libraryViewMode: LibraryViewMode = .list,
        librarySortOrder: LibrarySortOrder = .recentRead,
        coverEInkFilterEnabled: Bool = true
    ) {
        self.language = language
        self.readingMode = readingMode
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.libraryViewMode = libraryViewMode
        self.librarySortOrder = librarySortOrder
        self.coverEInkFilterEnabled = coverEInkFilterEnabled
    }
}
