import SwiftUI

public struct ReaderView: View {
    @Bindable public var viewModel: ReaderViewModel
    public let onBack: () -> Void

    private var l10n: LocalizationManager { viewModel.l10n }

    public init(viewModel: ReaderViewModel, onBack: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onBack = onBack
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            InkTheme.paperBackground.ignoresSafeArea()

            // Main EPUB WebView
            if let chapterURL = viewModel.currentChapterURL,
               let rootURL = viewModel.extractedRootURL {
                EPUBWebView(
                    chapterURL: chapterURL,
                    readAccessRootURL: rootURL,
                    chapterLoadToken: viewModel.chapterLoadToken,
                    initialPosition: viewModel.initialPosition,
                    config: ReaderInjectionScript.Configuration(
                        mode: viewModel.settings.readingMode,
                        fontFamilyCSS: viewModel.settings.fontFamily.cssFontFamily,
                        fontSizePx: viewModel.settings.fontSize.pixelSize,
                        prevChapterLabel: l10n.t(.previousChapter),
                        nextChapterLabel: l10n.t(.nextChapter),
                        hasPrevChapter: viewModel.hasPreviousChapter,
                        hasNextChapter: viewModel.hasNextChapter
                    ),
                    command: viewModel.pendingCommand,
                    onProgress: { page, total, fraction in
                        viewModel.handleWebProgressUpdate(
                            currentPage: page,
                            totalPages: total,
                            fraction: fraction
                        )
                    },
                    onToggleChrome: {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            viewModel.toggleChrome()
                        }
                    },
                    onNextChapter: {
                        viewModel.goToNextChapter()
                    },
                    onPrevChapter: { landAtEnd in
                        viewModel.goToPreviousChapter(landAtEnd: landAtEnd)
                    },
                    onInternalLink: { url in
                        viewModel.handleInternalLink(targetURL: url)
                    }
                )
                .ignoresSafeArea(edges: .bottom)
            }

            // Auto-hiding Top & Bottom Toolbars
            VStack(spacing: 0) {
                if viewModel.isChromeVisible {
                    topToolbar
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
                if viewModel.isChromeVisible {
                    bottomToolbar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    minimalFootline
                }
            }

            // Slide-over TOC Drawer
            if viewModel.isTOCOpen, let book = viewModel.book {
                HStack(spacing: 0) {
                    TOCDrawerView(
                        book: book,
                        currentChapterHref: book.spine.indices.contains(viewModel.chapterIndex)
                            ? book.spine[viewModel.chapterIndex].href
                            : "",
                        l10n: l10n,
                        onSelectItem: { item in
                            viewModel.jumpToTOCItem(item)
                        },
                        onClose: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                viewModel.isTOCOpen = false
                            }
                        }
                    )

                    Color.black.opacity(0.14)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                viewModel.isTOCOpen = false
                            }
                        }
                }
                .transition(.opacity)
            }
        }
        .background(readerKeyboardShortcuts)
        .onDisappear {
            viewModel.saveProgressImmediately()
        }
    }

    // MARK: - Top Toolbar

    private var topToolbar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Back to Library button
                Button {
                    viewModel.saveProgressImmediately()
                    onBack()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l10n.uiLabel(.backToLibrary))
                            .font(InkTheme.monoFont(size: 11, weight: .medium))
                            .tracking(l10n.isUppercaseUI ? 0.7 : 0.2)
                    }
                }
                .buttonStyle(InkButtonStyle(compact: true))

                // TOC Drawer toggle
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        viewModel.isTOCOpen.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet.indent")
                            .font(.system(size: 11.5))
                        Text(l10n.uiLabel(.tableOfContents))
                            .font(InkTheme.monoFont(size: 11, weight: .medium))
                            .tracking(l10n.isUppercaseUI ? 0.7 : 0.2)
                    }
                }
                .buttonStyle(InkButtonStyle(isActive: viewModel.isTOCOpen, compact: true))

                Spacer(minLength: 10)

                // Book title & current chapter subtitle
                VStack(spacing: 1) {
                    Text(viewModel.book?.title ?? "")
                        .font(InkTheme.serifFont(size: 13.5, weight: .semibold))
                        .foregroundStyle(InkTheme.primaryInk)
                        .lineLimit(1)
                    if !viewModel.currentChapterTitle.isEmpty {
                        Text(viewModel.currentChapterTitle)
                            .font(InkTheme.uiFont(size: 11))
                            .foregroundStyle(InkTheme.secondaryInk)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 10)

                // Reading Mode Quick Badge
                InkBadge(
                    l10n.uiLabel(viewModel.settings.readingMode.l10nKey),
                    inverted: false,
                    uppercase: l10n.isUppercaseUI
                )

                // Typography & Mode Settings Popover button
                Button {
                    viewModel.isSettingsOpen.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text("Aa")
                            .font(InkTheme.serifFont(size: 13, weight: .bold))
                        Text(l10n.uiLabel(.readerSettings))
                            .font(InkTheme.monoFont(size: 11, weight: .medium))
                            .tracking(l10n.isUppercaseUI ? 0.7 : 0.2)
                    }
                }
                .buttonStyle(InkButtonStyle(isActive: viewModel.isSettingsOpen, compact: true))
                .popover(isPresented: $viewModel.isSettingsOpen, arrowEdge: .bottom) {
                    ReaderSettingsPopover(libraryViewModel: viewModel.libraryViewModel)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(InkTheme.paperBackground)

            InkDivider(strong: true)
        }
    }

    // MARK: - Bottom Toolbar

    private var bottomToolbar: some View {
        VStack(spacing: 0) {
            InkDivider(strong: true)

            HStack(spacing: 14) {
                // Previous Chapter / Page controls
                Button {
                    if viewModel.settings.readingMode == .paginated {
                        viewModel.previousPage()
                    } else {
                        viewModel.goToPreviousChapter(landAtEnd: false)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(InkGhostButtonStyle(showBorder: true))
                .disabled(viewModel.settings.readingMode == .scroll && !viewModel.hasPreviousChapter)

                if viewModel.settings.readingMode == .paginated {
                    Text(l10n.format(.pageProgressFormat, viewModel.currentPage, viewModel.totalPages))
                        .font(InkTheme.monoFont(size: 11.5, weight: .medium))
                        .foregroundStyle(InkTheme.primaryInk)
                        .frame(minWidth: 88, alignment: .leading)
                } else {
                    Text(viewModel.currentChapterTitle)
                        .font(InkTheme.uiFont(size: 11.5))
                        .foregroundStyle(InkTheme.secondaryInk)
                        .lineLimit(1)
                        .frame(maxWidth: 220, alignment: .leading)
                }

                // Overall reading progress bar
                InkProgressBar(progress: viewModel.overallProgress, height: 3)
                    .frame(maxWidth: .infinity)

                // Overall percentage
                Text("\(viewModel.percentageInt)%")
                    .font(InkTheme.monoFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(InkTheme.primaryInk)
                    .frame(minWidth: 38, alignment: .trailing)

                // Next Chapter / Page controls
                Button {
                    if viewModel.settings.readingMode == .paginated {
                        viewModel.nextPage()
                    } else {
                        viewModel.goToNextChapter()
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(InkGhostButtonStyle(showBorder: true))
                .disabled(viewModel.settings.readingMode == .scroll && !viewModel.hasNextChapter)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(InkTheme.paperBackground)
        }
    }

    // MARK: - Subtle E-Ink Footline When Toolbars Are Hidden

    private var minimalFootline: some View {
        HStack {
            Text(viewModel.currentChapterTitle)
                .font(InkTheme.uiFont(size: 10.5))
                .foregroundStyle(InkTheme.secondaryInk.opacity(0.8))
                .lineLimit(1)

            Spacer()

            HStack(spacing: 12) {
                if viewModel.settings.readingMode == .paginated {
                    Text(l10n.format(.pageProgressFormat, viewModel.currentPage, viewModel.totalPages))
                        .font(InkTheme.monoFont(size: 10.5))
                        .foregroundStyle(InkTheme.secondaryInk.opacity(0.85))
                }
                Text("\(viewModel.percentageInt)%")
                    .font(InkTheme.monoFont(size: 10.5, weight: .medium))
                    .foregroundStyle(InkTheme.secondaryInk.opacity(0.9))
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 10)
        .allowsHitTesting(false)
    }

    // MARK: - Hidden Keyboard Shortcuts (Fallback when focus is outside WebView)

    private var readerKeyboardShortcuts: some View {
        Group {
            Button("") {
                if viewModel.settings.readingMode == .paginated {
                    viewModel.nextPage()
                }
            }
            .keyboardShortcut(.rightArrow, modifiers: [])

            Button("") {
                if viewModel.settings.readingMode == .paginated {
                    viewModel.previousPage()
                }
            }
            .keyboardShortcut(.leftArrow, modifiers: [])

            Button("") {
                if viewModel.settings.readingMode == .paginated && !viewModel.isTOCOpen && !viewModel.isSettingsOpen {
                    viewModel.nextPage()
                }
            }
            .keyboardShortcut(.space, modifiers: [])

            Button("") {
                if viewModel.settings.readingMode == .paginated && !viewModel.isTOCOpen && !viewModel.isSettingsOpen {
                    viewModel.previousPage()
                }
            }
            .keyboardShortcut(.space, modifiers: [.shift])

            Button("") {
                if viewModel.isTOCOpen {
                    viewModel.isTOCOpen = false
                } else if viewModel.isSettingsOpen {
                    viewModel.isSettingsOpen = false
                } else {
                    viewModel.saveProgressImmediately()
                    onBack()
                }
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }
}
