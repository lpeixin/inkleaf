import SwiftUI
import UniformTypeIdentifiers

public struct LibraryView: View {
    @Bindable public var viewModel: LibraryViewModel

    @State private var isDropTargeted = false
    @State private var showManageShelves = false
    @State private var showAppSettings = false
    @State private var bookForShelves: Book? = nil
    @State private var bookPendingRemoval: Book? = nil

    private var l10n: LocalizationManager { viewModel.localization }

    public init(viewModel: LibraryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack {
            InkTheme.paperBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                topMastheadBar
                InkDivider(strong: true)
                filterAndShelfBar
                InkDivider()
                contentArea
            }

            if isDropTargeted {
                dropOverlay
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .sheet(isPresented: $showManageShelves) {
            ShelfManagementSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showAppSettings) {
            AppSettingsView(viewModel: viewModel)
        }
        .sheet(item: $bookForShelves) { book in
            AssignShelvesSheet(viewModel: viewModel, book: book)
        }
        .alert(
            l10n.t(.removeBookConfirmTitle),
            isPresented: Binding(
                get: { bookPendingRemoval != nil },
                set: { if !$0 { bookPendingRemoval = nil } }
            ),
            presenting: bookPendingRemoval
        ) { book in
            Button(l10n.t(.cancel), role: .cancel) {
                bookPendingRemoval = nil
            }
            Button(l10n.t(.delete), role: .destructive) {
                viewModel.removeBook(bookID: book.id)
                bookPendingRemoval = nil
            }
        } message: { book in
            Text(l10n.format(.removeBookConfirmMessage, book.title))
        }
        .alert(
            l10n.t(.importErrorTitle),
            isPresented: Binding(
                get: { viewModel.importErrorMessage != nil },
                set: { if !$0 { viewModel.importErrorMessage = nil } }
            )
        ) {
            Button(l10n.t(.ok), role: .cancel) {
                viewModel.importErrorMessage = nil
            }
        } message: {
            Text(viewModel.importErrorMessage ?? "")
        }
    }

    // MARK: - Top Masthead Bar

    private var topMastheadBar: some View {
        HStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(l10n.t(.appName))
                    .font(InkTheme.serifFont(size: 20, weight: .bold))
                    .foregroundStyle(InkTheme.primaryInk)

                Text(l10n.format(.booksCountFormat, viewModel.filteredBooks.count))
                    .font(InkTheme.monoFont(size: 11))
                    .foregroundStyle(InkTheme.secondaryInk)
            }

            Spacer(minLength: 12)

            // Live search field
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(InkTheme.secondaryInk)
                TextField(l10n.t(.searchPlaceholder), text: $viewModel.searchQuery)
                    .textFieldStyle(.plain)
                    .font(InkTheme.uiFont(size: 12.5))
                    .foregroundStyle(InkTheme.primaryInk)
                    .frame(width: 170)
                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(InkTheme.secondaryInk)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(InkTheme.paperBackground)
            .overlay(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .stroke(InkTheme.subtleBorder, lineWidth: 1)
            )

            // Sort picker menu
            Menu {
                ForEach(LibrarySortOrder.allCases) { order in
                    Button {
                        viewModel.updateSettings { $0.librarySortOrder = order }
                    } label: {
                        HStack {
                            Text(l10n.t(order.l10nKey))
                            if viewModel.settings.librarySortOrder == order {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 10.5))
                    Text(l10n.t(viewModel.settings.librarySortOrder.l10nKey))
                        .font(InkTheme.monoFont(size: 11))
                }
                .foregroundStyle(InkTheme.primaryInk)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .fill(InkTheme.paperBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .stroke(InkTheme.subtleBorder, lineWidth: 1)
            )

            // List / Grid View Switcher
            HStack(spacing: 0) {
                viewModeButton(mode: .list, icon: "list.bullet", helpKey: .listView)
                Rectangle().fill(InkTheme.strongBorder).frame(width: 1)
                viewModeButton(mode: .grid, icon: "square.grid.2x2", helpKey: .gridView)
            }
            .fixedSize(horizontal: true, vertical: true)
            .clipShape(RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall))
            .overlay(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .stroke(InkTheme.strongBorder, lineWidth: 1)
            )

            // Preferences button
            Button {
                showAppSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12.5))
            }
            .buttonStyle(InkButtonStyle(compact: true))
            .help(l10n.t(.settings))

            // Primary Import (+) button
            Button {
                viewModel.presentImportPanel()
            } label: {
                HStack(spacing: 5) {
                    if viewModel.isImporting {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text(l10n.uiLabel(.importBook))
                        .font(InkTheme.monoFont(size: 11, weight: .semibold))
                        .tracking(l10n.isUppercaseUI ? 0.7 : 0.2)
                }
            }
            .buttonStyle(InkButtonStyle(isProminent: true, compact: true))
            .disabled(viewModel.isImporting)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
    }

    @ViewBuilder
    private func viewModeButton(mode: LibraryViewMode, icon: String, helpKey: L10nKey) -> some View {
        let active = viewModel.settings.libraryViewMode == mode
        Button {
            viewModel.updateSettings { $0.libraryViewMode = mode }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? InkTheme.paperBackground : InkTheme.secondaryInk)
                .frame(width: 30, height: 25)
                .background(active ? InkTheme.primaryInk : InkTheme.paperBackground)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(l10n.t(helpKey))
    }

    // MARK: - Status Filter & Custom Shelves Bar

    private var filterAndShelfBar: some View {
        HStack(spacing: 12) {
            InkSegmentedControl(
                options: LibraryStatusFilter.allCases,
                selection: $viewModel.statusFilter,
                uppercase: l10n.isUppercaseUI,
                countBadge: { filter in viewModel.count(for: filter) }
            ) { filter in
                l10n.t(filter.l10nKey)
            }

            Spacer()

            // Shelves Dropdown Switcher
            let isFilteredByShelf = viewModel.selectedShelf != nil
            Menu {
                Button {
                    viewModel.selectedShelfID = nil
                } label: {
                    HStack {
                        Text("\(l10n.t(.allShelves)) (\(viewModel.books.count))")
                        if viewModel.selectedShelfID == nil {
                            Image(systemName: "checkmark")
                        }
                    }
                }

                if !viewModel.shelves.isEmpty {
                    Divider()
                    ForEach(viewModel.shelves) { shelf in
                        Button {
                            viewModel.selectedShelfID = shelf.id
                        } label: {
                            HStack {
                                Text("\(shelf.name) (\(viewModel.bookCount(inShelf: shelf.id)))")
                                if viewModel.selectedShelfID == shelf.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Divider()
                Button(l10n.t(.manageShelves)) {
                    showManageShelves = true
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "books.vertical")
                        .font(.system(size: 11))
                    Text(shelfMenuTitle)
                        .font(InkTheme.monoFont(size: 11, weight: isFilteredByShelf ? .semibold : .medium))
                        .tracking(l10n.isUppercaseUI && !isFilteredByShelf ? 0.7 : 0.2)
                }
                .foregroundStyle(isFilteredByShelf ? InkTheme.paperBackground : InkTheme.primaryInk)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .fill(isFilteredByShelf ? InkTheme.primaryInk : InkTheme.paperBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .stroke(InkTheme.strongBorder, lineWidth: 1)
            )
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .background(InkTheme.paperBackground)
    }

    private var shelfMenuTitle: String {
        if let shelf = viewModel.selectedShelf {
            return shelf.name
        }
        return l10n.uiLabel(.shelves)
    }

    // MARK: - Books List / Grid / Empty States

    @ViewBuilder
    private var contentArea: some View {
        let books = viewModel.filteredBooks
        if viewModel.books.isEmpty {
            emptyStateView(
                icon: "book.closed",
                title: l10n.t(.emptyLibraryTitle),
                subtitle: l10n.t(.emptyLibrarySubtitle),
                showImportButton: true
            )
        } else if books.isEmpty {
            emptyStateView(
                icon: "text.magnifyingglass",
                title: l10n.t(.emptyFilterTitle),
                subtitle: l10n.t(.emptyFilterSubtitle),
                showImportButton: false
            )
        } else {
            switch viewModel.settings.libraryViewMode {
            case .list:
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(books) { book in
                            BookListRowView(
                                book: book,
                                shelfNames: viewModel.shelfNames(for: book),
                                coverURL: viewModel.storage.coverURL(for: book),
                                applyEInkFilter: viewModel.settings.coverEInkFilterEnabled,
                                l10n: l10n,
                                onOpen: { viewModel.openBook(book) },
                                onEditShelves: { bookForShelves = book },
                                onMarkFinished: { viewModel.markAsFinished(bookID: book.id) },
                                onMarkUnread: { viewModel.markAsUnread(bookID: book.id) },
                                onRequestRemove: { bookPendingRemoval = book }
                            )
                            InkDivider()
                        }
                    }
                }
            case .grid:
                let columns = [GridItem(.adaptive(minimum: 164, maximum: 184), spacing: 18, alignment: .top)]
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                        ForEach(books) { book in
                            BookGridCardView(
                                book: book,
                                coverURL: viewModel.storage.coverURL(for: book),
                                applyEInkFilter: viewModel.settings.coverEInkFilterEnabled,
                                l10n: l10n,
                                onOpen: { viewModel.openBook(book) },
                                onEditShelves: { bookForShelves = book },
                                onMarkFinished: { viewModel.markAsFinished(bookID: book.id) },
                                onMarkUnread: { viewModel.markAsUnread(bookID: book.id) },
                                onRequestRemove: { bookPendingRemoval = book }
                            )
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    private func emptyStateView(
        icon: String,
        title: String,
        subtitle: String,
        showImportButton: Bool
    ) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(InkTheme.secondaryInk)
                .padding(.bottom, 4)

            Text(title)
                .font(InkTheme.serifFont(size: 18, weight: .semibold))
                .foregroundStyle(InkTheme.primaryInk)

            Text(subtitle)
                .font(InkTheme.uiFont(size: 13))
                .foregroundStyle(InkTheme.secondaryInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            if showImportButton {
                Button {
                    viewModel.presentImportPanel()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                        Text(l10n.uiLabel(.importBook))
                            .font(InkTheme.monoFont(size: 11.5, weight: .semibold))
                            .tracking(l10n.isUppercaseUI ? 0.8 : 0.2)
                    }
                }
                .buttonStyle(InkButtonStyle(isProminent: true))
                .padding(.top, 8)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Drag & Drop Overlay

    private var dropOverlay: some View {
        ZStack {
            InkTheme.paperBackground.opacity(0.94)
            VStack(spacing: 10) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(InkTheme.primaryInk)
                Text(l10n.t(.dropOverlayTitle))
                    .font(InkTheme.serifFont(size: 19, weight: .semibold))
                    .foregroundStyle(InkTheme.primaryInk)
                Text(l10n.t(.dropOverlaySubtitle))
                    .font(InkTheme.uiFont(size: 12.5))
                    .foregroundStyle(InkTheme.secondaryInk)
            }
            .padding(36)
            .overlay(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusMedium)
                    .strokeBorder(
                        InkTheme.strongBorder,
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                    )
            )
            .padding(28)
        }
        .allowsHitTesting(false)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let validProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !validProviders.isEmpty else { return false }

        Task {
            var urls: [URL] = []
            for provider in validProviders {
                if let url = await loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            if !urls.isEmpty {
                viewModel.importFiles(urls: urls)
            }
        }
        return true
    }

    private func loadFileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    continuation.resume(returning: url)
                } else if let url = item as? URL {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
