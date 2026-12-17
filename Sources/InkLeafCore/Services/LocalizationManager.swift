import Foundation
import Observation

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case chinese = "zh-Hans"
    case english = "en"

    public var id: String { rawValue }

    public var nativeDisplayName: String {
        switch self {
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }

    public var isUppercaseUI: Bool {
        self == .english
    }

    public static func detectSystemDefault(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard let first = preferredLanguages.first?.lowercased() else {
            return .english
        }
        return first.hasPrefix("zh") ? .chinese : .english
    }
}

public enum L10nKey: String, CaseIterable {
    // App & General
    case appName
    case cancel
    case confirm
    case save
    case done
    case delete
    case rename
    case create
    case close
    case ok
    case unknownAuthor
    case untitledBook
    case epubBadge

    // Library Header & Filters
    case allBooks
    case reading
    case finished
    case unread
    case shelves
    case allShelves
    case manageShelves
    case importBook
    case searchPlaceholder
    case sortBy
    case sortRecentRead
    case sortRecentAdded
    case sortTitle
    case listView
    case gridView
    case settings

    // Library Empty States & Drop
    case emptyLibraryTitle
    case emptyLibrarySubtitle
    case emptyFilterTitle
    case emptyFilterSubtitle
    case dropOverlayTitle
    case dropOverlaySubtitle
    case importErrorTitle
    case booksCountFormat

    // Book Context Actions
    case openBook
    case editShelves
    case markAsFinished
    case markAsUnread
    case removeFromLibrary
    case removeBookConfirmTitle
    case removeBookConfirmMessage

    // Shelves Management
    case newShelfPlaceholder
    case addShelf
    case renameShelf
    case deleteShelf
    case noShelvesYet
    case noShelvesHint
    case assignShelvesTitle
    case assignShelvesEmptyHint
    case shelfNameExists

    // Reader
    case backToLibrary
    case tableOfContents
    case readerSettings
    case readingMode
    case modePaginated
    case modeScroll
    case fontFamily
    case fontSize
    case fontSongti
    case fontKaiti
    case fontHeiti
    case fontCharter
    case fontMono
    case sizeSmall
    case sizeMediumSmall
    case sizeStandard
    case sizeLarge
    case sizeExtraLarge
    case previousChapter
    case nextChapter
    case pageProgressFormat
    case chapterCountFormat
    case noChaptersAvailable
    case endOfBook
    case tapHintPaginated
    case tapHintScroll

    // App Settings
    case appSettingsTitle
    case languageSection
    case languageLabel
    case languageRestartNote
    case appearanceSection
    case coverEInkFilter
    case coverEInkFilterHint
    case defaultReaderSection
    case menuImportEPUB
}

@Observable
@MainActor
public final class LocalizationManager {
    public var language: AppLanguage

    public init(language: AppLanguage? = nil) {
        self.language = language ?? AppLanguage.detectSystemDefault()
    }

    public var isUppercaseUI: Bool {
        language.isUppercaseUI
    }

    public func t(_ key: L10nKey) -> String {
        switch language {
        case .chinese:
            return Self.zhStrings[key] ?? Self.enStrings[key] ?? key.rawValue
        case .english:
            return Self.enStrings[key] ?? key.rawValue
        }
    }

    public func format(_ key: L10nKey, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    /// Formats UI label with uppercase in English mode when desired.
    public func uiLabel(_ key: L10nKey) -> String {
        let value = t(key)
        return isUppercaseUI ? value.uppercased() : value
    }

    private static let zhStrings: [L10nKey: String] = [
        .appName: "墨页 InkLeaf",
        .cancel: "取消",
        .confirm: "确认",
        .save: "保存",
        .done: "完成",
        .delete: "删除",
        .rename: "重命名",
        .create: "新建",
        .close: "关闭",
        .ok: "好",
        .unknownAuthor: "佚名",
        .untitledBook: "未命名书籍",
        .epubBadge: "EPUB",

        .allBooks: "全部书籍",
        .reading: "阅读中",
        .finished: "已读完",
        .unread: "未读",
        .shelves: "书架分类",
        .allShelves: "全部分类",
        .manageShelves: "管理书架分类…",
        .importBook: "导入书籍",
        .searchPlaceholder: "搜索书名或作者…",
        .sortBy: "排序",
        .sortRecentRead: "最近阅读",
        .sortRecentAdded: "最近添加",
        .sortTitle: "按书名",
        .listView: "列表视图",
        .gridView: "书架视图",
        .settings: "设置",

        .emptyLibraryTitle: "书架空空如也",
        .emptyLibrarySubtitle: "点击右上角 + 导入本地 .epub 文件，或直接将书籍拖拽至窗口",
        .emptyFilterTitle: "当前筛选条件下没有书籍",
        .emptyFilterSubtitle: "尝试切换分类、状态或清空搜索关键词",
        .dropOverlayTitle: "松开以导入 EPUB 书籍",
        .dropOverlaySubtitle: "支持一次拖入多本 .epub 电子书",
        .importErrorTitle: "导入失败",
        .booksCountFormat: "共 %d 本",

        .openBook: "打开阅读",
        .editShelves: "编辑分类…",
        .markAsFinished: "标记为已读完",
        .markAsUnread: "标记为未读",
        .removeFromLibrary: "从书架移除",
        .removeBookConfirmTitle: "移除书籍",
        .removeBookConfirmMessage: "确定将《%@》从书架移除吗？应用内的书籍副本与阅读进度将被一并删除。",

        .newShelfPlaceholder: "输入新分类名称（如：历史、文学、待读）",
        .addShelf: "新建分类",
        .renameShelf: "重命名分类",
        .deleteShelf: "删除分类",
        .noShelvesYet: "尚未创建自定义分类",
        .noShelvesHint: "创建分类来整理你的书籍，每本书可归属多个分类",
        .assignShelvesTitle: "编辑所属分类",
        .assignShelvesEmptyHint: "暂无分类，请先在下方快速新建一个分类",
        .shelfNameExists: "已存在同名分类",

        .backToLibrary: "返回书架",
        .tableOfContents: "目录",
        .readerSettings: "排版设置",
        .readingMode: "阅读模式",
        .modePaginated: "左右翻页",
        .modeScroll: "上下滑动",
        .fontFamily: "阅读字体",
        .fontSize: "字号大小",
        .fontSongti: "宋体 / 衬线",
        .fontKaiti: "楷体 / 书卷",
        .fontHeiti: "黑体 / 现代",
        .fontCharter: "报刊衬线",
        .fontMono: "极简等宽",
        .sizeSmall: "小",
        .sizeMediumSmall: "较小",
        .sizeStandard: "标准",
        .sizeLarge: "大",
        .sizeExtraLarge: "特大",
        .previousChapter: "上一章",
        .nextChapter: "下一章",
        .pageProgressFormat: "第 %d / %d 页",
        .chapterCountFormat: "共 %d 章",
        .noChaptersAvailable: "未检测到章节目录",
        .endOfBook: "已至全书末尾",
        .tapHintPaginated: "点击左右边缘或按 ← → / 空格键翻页，点击中央呼出或隐藏工具栏",
        .tapHintScroll: "上下平滑滚动阅读，点击正文空白处呼出或隐藏工具栏",

        .appSettingsTitle: "偏好设置",
        .languageSection: "界面语言",
        .languageLabel: "显示语言",
        .languageRestartNote: "切换后立即生效，无需重启应用。",
        .appearanceSection: "墨水屏质感",
        .coverEInkFilter: "封面低饱和度纸质滤镜",
        .coverEInkFilterHint: "柔化封面色彩饱和度，使其与暖白纸张底色更加协调",
        .defaultReaderSection: "默认阅读偏好",
        .menuImportEPUB: "导入 EPUB 书籍…"
    ]

    private static let enStrings: [L10nKey: String] = [
        .appName: "InkLeaf",
        .cancel: "Cancel",
        .confirm: "Confirm",
        .save: "Save",
        .done: "Done",
        .delete: "Delete",
        .rename: "Rename",
        .create: "Create",
        .close: "Close",
        .ok: "OK",
        .unknownAuthor: "Unknown Author",
        .untitledBook: "Untitled Book",
        .epubBadge: "EPUB",

        .allBooks: "All Books",
        .reading: "Reading",
        .finished: "Finished",
        .unread: "Unread",
        .shelves: "Shelves",
        .allShelves: "All Shelves",
        .manageShelves: "Manage Shelves…",
        .importBook: "Import",
        .searchPlaceholder: "Search title or author…",
        .sortBy: "Sort",
        .sortRecentRead: "Recently Read",
        .sortRecentAdded: "Recently Added",
        .sortTitle: "Title",
        .listView: "List View",
        .gridView: "Grid View",
        .settings: "Settings",

        .emptyLibraryTitle: "Your Library Is Empty",
        .emptyLibrarySubtitle: "Click + to import local .epub files, or drag and drop books onto this window.",
        .emptyFilterTitle: "No Matching Books",
        .emptyFilterSubtitle: "Try switching shelf, status filter, or clearing your search query.",
        .dropOverlayTitle: "Drop to Import EPUB",
        .dropOverlaySubtitle: "Supports importing one or multiple .epub files at once",
        .importErrorTitle: "Import Failed",
        .booksCountFormat: "%d Books",

        .openBook: "Read Book",
        .editShelves: "Edit Shelves…",
        .markAsFinished: "Mark as Finished",
        .markAsUnread: "Mark as Unread",
        .removeFromLibrary: "Remove from Library",
        .removeBookConfirmTitle: "Remove Book",
        .removeBookConfirmMessage: "Remove \"%@\" from your library? Its local copy and reading progress will be deleted.",

        .newShelfPlaceholder: "New shelf name (e.g. History, Tech, To Read)",
        .addShelf: "Add Shelf",
        .renameShelf: "Rename Shelf",
        .deleteShelf: "Delete Shelf",
        .noShelvesYet: "No Custom Shelves Yet",
        .noShelvesHint: "Create shelves to organize your books. A book can belong to multiple shelves.",
        .assignShelvesTitle: "Edit Book Shelves",
        .assignShelvesEmptyHint: "No shelves yet. Create one below to assign this book.",
        .shelfNameExists: "A shelf with this name already exists.",

        .backToLibrary: "Library",
        .tableOfContents: "Contents",
        .readerSettings: "Typography",
        .readingMode: "Reading Mode",
        .modePaginated: "Paginated",
        .modeScroll: "Scroll",
        .fontFamily: "Typeface",
        .fontSize: "Font Size",
        .fontSongti: "Songti / Serif",
        .fontKaiti: "Kaiti / Calligraphic",
        .fontHeiti: "Heiti / Sans",
        .fontCharter: "Charter Editorial",
        .fontMono: "Minimal Mono",
        .sizeSmall: "Small",
        .sizeMediumSmall: "Compact",
        .sizeStandard: "Standard",
        .sizeLarge: "Large",
        .sizeExtraLarge: "X-Large",
        .previousChapter: "Previous Chapter",
        .nextChapter: "Next Chapter",
        .pageProgressFormat: "P. %d / %d",
        .chapterCountFormat: "%d Chapters",
        .noChaptersAvailable: "No Table of Contents",
        .endOfBook: "End of Book",
        .tapHintPaginated: "Click left/right edges or press ← → / Space to turn pages; click center to toggle bars",
        .tapHintScroll: "Scroll smoothly through the chapter; click content to toggle bars",

        .appSettingsTitle: "Preferences",
        .languageSection: "Interface Language",
        .languageLabel: "Display Language",
        .languageRestartNote: "Changes take effect immediately without restarting.",
        .appearanceSection: "E-Ink Aesthetics",
        .coverEInkFilter: "Paper-Toned Cover Filter",
        .coverEInkFilterHint: "Softens cover saturation so thumbnails blend naturally with warm paper.",
        .defaultReaderSection: "Reading Defaults",
        .menuImportEPUB: "Import EPUB…"
    ]
}
