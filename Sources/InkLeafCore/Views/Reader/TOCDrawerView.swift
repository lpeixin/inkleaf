import SwiftUI

public struct TOCDrawerView: View {
    public let book: Book
    public let currentChapterHref: String
    public let l10n: LocalizationManager
    public let onSelectItem: (TOCItem) -> Void
    public let onClose: () -> Void

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.uiLabel(.tableOfContents))
                        .font(InkTheme.monoFont(size: 12, weight: .semibold))
                        .tracking(l10n.isUppercaseUI ? 0.9 : 0.3)
                        .foregroundStyle(InkTheme.primaryInk)
                    Text(l10n.format(.chapterCountFormat, book.spine.count))
                        .font(InkTheme.monoFont(size: 10.5))
                        .foregroundStyle(InkTheme.secondaryInk)
                }

                Spacer()

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(InkGhostButtonStyle(showBorder: true))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            InkDivider(strong: true)

            if book.toc.isEmpty {
                VStack {
                    Spacer()
                    Text(l10n.t(.noChaptersAvailable))
                        .font(InkTheme.uiFont(size: 13))
                        .foregroundStyle(InkTheme.secondaryInk)
                    Spacer()
                }
                .padding(20)
            } else {
                let entries = flattenTOC(book.toc, depth: 0)
                let activeEntryID = entries.first(where: {
                    $0.item.href.lowercased() == currentChapterHref.lowercased()
                })?.item.id

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(entries, id: \.item.id) { entry in
                                let isCurrent = entry.item.href.lowercased() == currentChapterHref.lowercased()
                                Button {
                                    onSelectItem(entry.item)
                                } label: {
                                    HStack(spacing: 8) {
                                        if isCurrent {
                                            Rectangle()
                                                .fill(InkTheme.paperBackground)
                                                .frame(width: 4, height: 4)
                                        }
                                        Text(entry.item.title)
                                            .font(InkTheme.serifFont(
                                                size: entry.depth == 0 ? 13.5 : 12.5,
                                                weight: isCurrent ? .semibold : .regular
                                            ))
                                            .foregroundStyle(isCurrent ? InkTheme.paperBackground : InkTheme.primaryInk)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 4)
                                    }
                                    .padding(.leading, 16 + CGFloat(min(entry.depth, 3)) * 16)
                                    .padding(.trailing, 14)
                                    .padding(.vertical, 10)
                                    .background(isCurrent ? InkTheme.primaryInk : Color.clear)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(entry.item.id)

                                InkDivider()
                            }
                        }
                    }
                    .onAppear {
                        if let activeEntryID {
                            DispatchQueue.main.async {
                                proxy.scrollTo(activeEntryID, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        .frame(width: 300)
        .frame(maxHeight: .infinity)
        .background(InkTheme.paperBackground)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(InkTheme.strongBorder)
                .frame(width: 1)
        }
    }

    private struct FlattenedTOCEntry {
        let item: TOCItem
        let depth: Int
    }

    private func flattenTOC(_ items: [TOCItem], depth: Int) -> [FlattenedTOCEntry] {
        var output: [FlattenedTOCEntry] = []
        for item in items {
            output.append(FlattenedTOCEntry(item: item, depth: depth))
            if !item.children.isEmpty {
                output.append(contentsOf: flattenTOC(item.children, depth: depth + 1))
            }
        }
        return output
    }
}
