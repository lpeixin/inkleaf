import SwiftUI

public struct BookGridCardView: View {
    public let book: Book
    public let coverURL: URL?
    public let applyEInkFilter: Bool
    public let l10n: LocalizationManager
    public let onOpen: () -> Void
    public let onEditShelves: () -> Void
    public let onMarkFinished: () -> Void
    public let onMarkUnread: () -> Void
    public let onRequestRemove: () -> Void

    @State private var isHovering = false

    public var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topTrailing) {
                BookCoverView(
                    book: book,
                    coverURL: coverURL,
                    applyEInkFilter: applyEInkFilter,
                    width: 144,
                    height: 200
                )

                // Corner progress badge
                statusCornerBadge
                    .padding(7)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(book.title.isEmpty ? l10n.t(.untitledBook) : book.title)
                    .font(InkTheme.serifFont(size: 14, weight: .semibold))
                    .foregroundStyle(InkTheme.primaryInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(book.author.isEmpty ? l10n.t(.unknownAuthor) : book.author)
                    .font(InkTheme.uiFont(size: 11.5))
                    .foregroundStyle(InkTheme.secondaryInk)
                    .lineLimit(1)
            }
            .frame(width: 144, alignment: .leading)

            if book.progress.status == .reading {
                InkProgressBar(progress: book.progress.overallProgress, height: 2.5)
                    .frame(width: 144)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: InkTheme.cornerRadiusMedium)
                .fill(isHovering ? InkTheme.secondarySurface : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: InkTheme.cornerRadiusMedium)
                .stroke(isHovering ? InkTheme.subtleBorder : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture {
            onOpen()
        }
        .contextMenu {
            Button(l10n.t(.openBook), action: onOpen)
            Button(l10n.t(.editShelves), action: onEditShelves)
            Divider()
            if book.progress.status != .finished {
                Button(l10n.t(.markAsFinished), action: onMarkFinished)
            }
            if book.progress.status != .unread {
                Button(l10n.t(.markAsUnread), action: onMarkUnread)
            }
            Divider()
            Button(role: .destructive, action: onRequestRemove) {
                Text(l10n.t(.removeFromLibrary))
            }
        }
    }

    @ViewBuilder
    private var statusCornerBadge: some View {
        switch book.progress.status {
        case .unread:
            Text(l10n.uiLabel(.unread))
                .font(InkTheme.monoFont(size: 9.5, weight: .medium))
                .tracking(l10n.isUppercaseUI ? 0.5 : 0.1)
                .foregroundStyle(InkTheme.primaryInk)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(InkTheme.paperBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(InkTheme.strongBorder, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 3))
        case .reading:
            Text("\(book.progress.percentageInt)%")
                .font(InkTheme.monoFont(size: 10, weight: .semibold))
                .foregroundStyle(InkTheme.paperBackground)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(InkTheme.primaryInk)
                .clipShape(RoundedRectangle(cornerRadius: 3))
        case .finished:
            Text(l10n.uiLabel(.finished))
                .font(InkTheme.monoFont(size: 9.5, weight: .semibold))
                .tracking(l10n.isUppercaseUI ? 0.5 : 0.1)
                .foregroundStyle(InkTheme.paperBackground)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(InkTheme.primaryInk)
                .clipShape(RoundedRectangle(cornerRadius: 3))
        }
    }
}
