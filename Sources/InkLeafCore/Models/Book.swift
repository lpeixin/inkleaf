import Foundation

public enum ReadingStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case unread
    case reading
    case finished

    public var id: String { rawValue }
}

public enum LibraryStatusFilter: String, Codable, CaseIterable, Identifiable, Sendable {
    case all
    case reading
    case finished

    public var id: String { rawValue }

    public var l10nKey: L10nKey {
        switch self {
        case .all: return .allBooks
        case .reading: return .reading
        case .finished: return .finished
        }
    }
}

public struct SpineChapter: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    /// Path relative to the extracted EPUB root directory (percent-decoded, forward slashes)
    public let href: String
    public var title: String
    /// Approximate text length used to weight overall book reading progress
    public let byteWeight: Int

    public init(id: String, href: String, title: String, byteWeight: Int) {
        self.id = id
        self.href = href
        self.title = title
        self.byteWeight = max(1, byteWeight)
    }
}

public struct TOCItem: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    /// Path relative to the extracted EPUB root directory (without fragment)
    public let href: String
    /// Optional anchor fragment (without leading '#')
    public let fragment: String?
    public let children: [TOCItem]

    public init(
        id: UUID = UUID(),
        title: String,
        href: String,
        fragment: String? = nil,
        children: [TOCItem] = []
    ) {
        self.id = id
        self.title = title
        self.href = href
        self.fragment = fragment
        self.children = children
    }
}

public struct ReadingProgress: Codable, Hashable, Sendable {
    public var chapterIndex: Int
    /// Position within the current chapter (0.0 ... 1.0)
    public var chapterProgress: Double
    /// Overall reading percentage across the entire book (0.0 ... 1.0)
    public var overallProgress: Double
    /// Explicit finished state (set via user action or reaching end of final chapter)
    public var isFinished: Bool
    /// Whether the user has opened and started reading this book
    public var hasOpened: Bool

    public init(
        chapterIndex: Int = 0,
        chapterProgress: Double = 0,
        overallProgress: Double = 0,
        isFinished: Bool = false,
        hasOpened: Bool = false
    ) {
        self.chapterIndex = max(0, chapterIndex)
        self.chapterProgress = min(max(chapterProgress, 0), 1)
        self.overallProgress = min(max(overallProgress, 0), 1)
        self.isFinished = isFinished
        self.hasOpened = hasOpened
    }

    public var status: ReadingStatus {
        if isFinished || overallProgress >= 0.995 {
            return .finished
        }
        if hasOpened || chapterIndex > 0 || chapterProgress > 0.001 || overallProgress > 0.001 {
            return .reading
        }
        return .unread
    }

    public var percentageInt: Int {
        if status == .finished { return 100 }
        let pct = Int((overallProgress * 100).rounded())
        if status == .reading && pct == 0 {
            return 1
        }
        return min(max(pct, 0), 99)
    }
}

public struct Book: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var author: String
    public var languageCode: String?
    public var publisher: String?
    public var summary: String?
    public var folderName: String
    public var opfRelativePath: String
    public var coverRelativePath: String?
    public var spine: [SpineChapter]
    public var toc: [TOCItem]
    public var shelfIDs: [UUID]
    public var progress: ReadingProgress
    public var addedAt: Date
    public var lastReadAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        author: String,
        languageCode: String? = nil,
        publisher: String? = nil,
        summary: String? = nil,
        folderName: String,
        opfRelativePath: String,
        coverRelativePath: String? = nil,
        spine: [SpineChapter],
        toc: [TOCItem],
        shelfIDs: [UUID] = [],
        progress: ReadingProgress = ReadingProgress(),
        addedAt: Date = Date(),
        lastReadAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.languageCode = languageCode
        self.publisher = publisher
        self.summary = summary
        self.folderName = folderName
        self.opfRelativePath = opfRelativePath
        self.coverRelativePath = coverRelativePath
        self.spine = spine
        self.toc = toc
        self.shelfIDs = shelfIDs
        self.progress = progress
        self.addedAt = addedAt
        self.lastReadAt = lastReadAt
    }

    /// Computes weighted overall reading progress given a chapter index and in-chapter fraction.
    public func calculateOverallProgress(chapterIndex: Int, chapterFraction: Double) -> Double {
        guard !spine.isEmpty else { return 0 }
        let clampedIndex = min(max(chapterIndex, 0), spine.count - 1)
        let clampedFraction = min(max(chapterFraction, 0), 1)
        let totalWeight = Double(spine.reduce(0) { $0 + max(1, $1.byteWeight) })
        guard totalWeight > 0 else { return 0 }

        var precedingWeight: Double = 0
        for i in 0..<clampedIndex {
            precedingWeight += Double(max(1, spine[i].byteWeight))
        }
        let currentWeight = Double(max(1, spine[clampedIndex].byteWeight)) * clampedFraction
        return min(max((precedingWeight + currentWeight) / totalWeight, 0), 1)
    }

    /// Maps an overall book progress (0.0 ... 1.0) back to a target chapter index and in-chapter fraction.
    public func chapterLocation(forOverallProgress ratio: Double) -> (chapterIndex: Int, chapterFraction: Double) {
        guard !spine.isEmpty else { return (0, 0) }
        let clamped = min(max(ratio, 0), 1)
        let totalWeight = Double(spine.reduce(0) { $0 + max(1, $1.byteWeight) })
        guard totalWeight > 0 else { return (0, 0) }

        let targetWeight = clamped * totalWeight
        var cumulative: Double = 0
        for (idx, chapter) in spine.enumerated() {
            let weight = Double(max(1, chapter.byteWeight))
            if cumulative + weight >= targetWeight || idx == spine.count - 1 {
                let within = min(max((targetWeight - cumulative) / weight, 0), 1)
                return (idx, within)
            }
            cumulative += weight
        }
        return (spine.count - 1, 1.0)
    }

    /// Matches a TOC href (normalized relative path) to the corresponding spine index.
    public func spineIndex(forHref href: String) -> Int? {
        let normalizedTarget = href.lowercased()
        if let exact = spine.firstIndex(where: { $0.href.lowercased() == normalizedTarget }) {
            return exact
        }
        let targetLast = URL(fileURLWithPath: normalizedTarget).lastPathComponent
        return spine.firstIndex(where: {
            URL(fileURLWithPath: $0.href.lowercased()).lastPathComponent == targetLast
        })
    }
}
