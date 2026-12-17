import SwiftUI

public struct ReaderView: View {
    @Bindable public var viewModel: ReaderViewModel
    public let onBack: () -> Void

    @State private var isScrubbing = false
    @State private var scrubProgress: Double = 0

    private var l10n: LocalizationManager { viewModel.l10n }

    public init(viewModel: ReaderViewModel, onBack: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onBack = onBack
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            InkTheme.paperBackground.ignoresSafeArea()

            // Main EPUB WebView served via custom `inkleaf://` scheme
            if let chapterHref = viewModel.currentChapterHref,
               let rootURL = viewModel.extractedRootURL {
                EPUBWebView(
                    chapterHref: chapterHref,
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
                    isOverlayPresented: viewModel.isTOCOpen || viewModel.isSettingsOpen,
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
                if viewModel.showEndOfBookNotice {
                    Text(l10n.t(.endOfBook))
                        .font(InkTheme.monoFont(size: 11.5, weight: .medium))
                        .foregroundStyle(InkTheme.paperBackground)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                                .fill(InkTheme.primaryInk)
                        )
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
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
                        currentChapterHref: viewModel.currentChapterHref ?? "",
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
        .background(escapeShortcut)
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

    // MARK: - Bottom Toolbar (with Interactive Scrubbable Progress Bar)

    private var displayedProgress: Double {
        isScrubbing ? scrubProgress : viewModel.overallProgress
    }

    private var displayedPercentageInt: Int {
        if isScrubbing {
            return Int((scrubProgress * 100).rounded())
        }
        return viewModel.percentageInt
    }

    private var bottomToolbar: some View {
        VStack(spacing: 0) {
            InkDivider(strong: true)

            HStack(spacing: 14) {
                // Previous Page / Chapter button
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
                        .frame(minWidth: 96, alignment: .leading)
                } else {
                    Text(viewModel.currentChapterTitle)
                        .font(InkTheme.uiFont(size: 11.5))
                        .foregroundStyle(InkTheme.secondaryInk)
                        .lineLimit(1)
                        .frame(maxWidth: 220, alignment: .leading)
                }

                // Interactive E-Ink progress scrubber
                InkProgressScrubber(
                    progress: displayedProgress,
                    isScrubbing: isScrubbing,
                    onScrubChanged: { ratio in
                        isScrubbing = true
                        scrubProgress = ratio
                    },
                    onScrubEnded: { ratio in
                        isScrubbing = false
                        viewModel.scrubToOverallProgress(ratio)
                    }
                )
                .frame(maxWidth: .infinity)

                // Overall percentage
                Text("\(displayedPercentageInt)%")
                    .font(InkTheme.monoFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(InkTheme.primaryInk)
                    .frame(minWidth: 38, alignment: .trailing)

                // Next Page / Chapter button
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

    // MARK: - Escape Key Handler (Paginated Page Keys Owned Directly by InkLeafWKWebView)

    private var escapeShortcut: some View {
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
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }
}

/// Interactive E-Ink progress scrubber bar supporting click-to-jump and drag scrubbing.
private struct InkProgressScrubber: View {
    let progress: Double
    let isScrubbing: Bool
    let onScrubChanged: (Double) -> Void
    let onScrubEnded: (Double) -> Void

    @State private var isHovering = false

    var body: some View {
        GeometryReader { geo in
            let clamped = min(max(progress, 0), 1)
            let width = max(1, geo.size.width)
            let fillWidth = width * clamped

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(InkTheme.subtleBorder)
                    .frame(height: isHovering || isScrubbing ? 4 : 3)

                Rectangle()
                    .fill(InkTheme.primaryInk)
                    .frame(width: fillWidth, height: isHovering || isScrubbing ? 4 : 3)

                if isHovering || isScrubbing {
                    Rectangle()
                        .fill(InkTheme.primaryInk)
                        .frame(width: 8, height: 12)
                        .overlay(
                            Rectangle()
                                .stroke(InkTheme.paperBackground, lineWidth: 1)
                        )
                        .offset(x: min(max(0, fillWidth - 4), width - 8))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratio = min(max(value.location.x / width, 0), 1)
                        onScrubChanged(ratio)
                    }
                    .onEnded { value in
                        let ratio = min(max(value.location.x / width, 0), 1)
                        onScrubEnded(ratio)
                    }
            )
            .onHover { hovering in
                isHovering = hovering
            }
        }
        .frame(height: 18)
    }
}
