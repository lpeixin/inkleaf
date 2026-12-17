import SwiftUI
import AppKit

/// Paper-framed book cover thumbnail with optional subtle E-Ink desaturation and graceful typographic fallback.
public struct BookCoverView: View {
    public let book: Book
    public let coverURL: URL?
    public let applyEInkFilter: Bool
    public let width: CGFloat
    public let height: CGFloat

    public init(
        book: Book,
        coverURL: URL?,
        applyEInkFilter: Bool,
        width: CGFloat,
        height: CGFloat
    ) {
        self.book = book
        self.coverURL = coverURL
        self.applyEInkFilter = applyEInkFilter
        self.width = width
        self.height = height
    }

    public var body: some View {
        ZStack {
            InkTheme.secondarySurface

            if let coverURL, let nsImage = CoverImageCache.shared.image(for: coverURL) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .saturation(applyEInkFilter ? 0.68 : 1.0)
                    .contrast(applyEInkFilter ? 1.04 : 1.0)
                    .overlay(
                        applyEInkFilter
                            ? InkTheme.paperBackground.opacity(0.08)
                            : Color.clear
                    )
            } else {
                // Typographic paper-edition fallback cover
                VStack(alignment: .leading, spacing: 4) {
                    Rectangle()
                        .fill(InkTheme.primaryInk)
                        .frame(height: 2)
                    Spacer(minLength: 2)
                    Text(book.title)
                        .font(InkTheme.serifFont(size: max(9, width * 0.125), weight: .semibold))
                        .foregroundStyle(InkTheme.primaryInk)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 2)
                    if !book.author.isEmpty && width >= 72 {
                        Text(book.author)
                            .font(InkTheme.uiFont(size: max(8, width * 0.085)))
                            .foregroundStyle(InkTheme.secondaryInk)
                            .lineLimit(1)
                    }
                    HStack {
                        Spacer()
                        Text("EPUB")
                            .font(InkTheme.monoFont(size: max(7, width * 0.075), weight: .medium))
                            .tracking(0.5)
                            .foregroundStyle(InkTheme.secondaryInk)
                    }
                }
                .padding(max(5, width * 0.09))
                .frame(width: width, height: height)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall))
        .overlay(
            RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                .stroke(InkTheme.strongBorder.opacity(0.85), lineWidth: 1)
        )
    }
}

final class CoverImageCache: @unchecked Sendable {
    static let shared = CoverImageCache()
    private let cache = NSCache<NSURL, NSImage>()

    private init() {
        cache.countLimit = 200
    }

    func image(for url: URL) -> NSImage? {
        let key = url as NSURL
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let img = NSImage(contentsOf: url) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }
}
