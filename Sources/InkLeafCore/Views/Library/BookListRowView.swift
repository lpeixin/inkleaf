import SwiftUI

public struct BookListRowView: View {
    public let book: Book
    public let shelfNames: [String]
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
        HStack(alignment: .center, spacing: 16) {
            BookCoverView(
                book: book,
                coverURL: coverURL,
                applyEInkFilter: applyEInkFilter,
                width: 46,
                height: 64
            )

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 8) {
                    Text(book.title.isEmpty ? l10n.t(.untitledBook) : book.title)
                        .font(InkTheme.serifFont(size: 16, weight: .semibold))
                        .foregroundStyle(InkTheme.primaryInk)
                        .lineLimit(1)

                    InkBadge(l10n.t(.epubBadge), inverted: false, uppercase: true)
                }

                HStack(spacing: 8) {
                    Text(book.author.isEmpty ? l10n.t(.unknownAuthor) : book.author)
                        .font(InkTheme.uiFont(size: 12.5))
                        .foregroundStyle(InkTheme.secondaryInk)
                        .lineLimit(1)

                    if !shelfNames.isEmpty {
                        Text("·")
                            .foregroundStyle(InkTheme.subtleBorder)
                        HStack(spacing: 4) {
                            ForEach(shelfNames.prefix(3), id: \.self) { name in
                                Text(name)
                                    .font(InkTheme.monoFont(size: 10))
                                    .foregroundStyle(InkTheme.secondaryInk)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3)
                                            .stroke(InkTheme.subtleBorder, lineWidth: 1)
                                    )
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 16)

            // Right progress column
            VStack(alignment: .trailing, spacing: 6) {
                progressLabel
                if book.progress.status == .reading {
                    InkProgressBar(progress: book.progress.overallProgress, height: 2.5)
                        .frame(width: 74)
                }
            }

            // Crisp action menu trigger
            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(InkTheme.secondaryInk)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                            .fill(isHovering ? InkTheme.subtleHover : Color.clear)
                    )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .background(isHovering ? InkTheme.secondarySurface.opacity(0.85) : InkTheme.paperBackground)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture {
            onOpen()
        }
        .contextMenu {
            menuItems
        }
    }

    @ViewBuilder
    private var progressLabel: some View {
        switch book.progress.status {
        case .unread:
            Text(l10n.uiLabel(.unread))
                .font(InkTheme.monoFont(size: 11, weight: .regular))
                .tracking(l10n.isUppercaseUI ? 0.7 : 0.2)
                .foregroundStyle(InkTheme.secondaryInk)
        case .reading:
            Text("\(book.progress.percentageInt)%")
                .font(InkTheme.monoFont(size: 12.5, weight: .semibold))
                .foregroundStyle(InkTheme.primaryInk)
        case .finished:
            InkBadge(l10n.uiLabel(.finished), inverted: true, uppercase: l10n.isUppercaseUI)
        }
    }

    @ViewBuilder
    private var menuItems: some View {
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
