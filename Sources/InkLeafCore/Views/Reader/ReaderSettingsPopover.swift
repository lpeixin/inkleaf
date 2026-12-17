import SwiftUI

public struct ReaderSettingsPopover: View {
    @Bindable public var libraryViewModel: LibraryViewModel

    private var l10n: LocalizationManager { libraryViewModel.localization }
    private var settings: AppSettings { libraryViewModel.settings }

    public init(libraryViewModel: LibraryViewModel) {
        self.libraryViewModel = libraryViewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Reading Mode (Paginated vs Scroll)
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel(l10n.uiLabel(.readingMode))
                InkSegmentedControl(
                    options: ReadingMode.allCases,
                    selection: Binding(
                        get: { settings.readingMode },
                        set: { mode in
                            libraryViewModel.updateSettings { $0.readingMode = mode }
                        }
                    ),
                    uppercase: l10n.isUppercaseUI
                ) { mode in
                    l10n.t(mode.l10nKey)
                }
            }

            InkDivider()

            // Font Size (5 preset levels: 14, 16, 18, 20, 24)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    sectionLabel(l10n.uiLabel(.fontSize))
                    Spacer()
                    Text("\(settings.fontSize.pixelSize)px")
                        .font(InkTheme.monoFont(size: 11, weight: .semibold))
                        .foregroundStyle(InkTheme.primaryInk)
                }

                HStack(spacing: 0) {
                    ForEach(Array(ReaderFontSize.allCases.enumerated()), id: \.element.id) { index, sizeOption in
                        let isSelected = settings.fontSize == sizeOption
                        Button {
                            libraryViewModel.updateSettings { $0.fontSize = sizeOption }
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(sizeOption.pixelSize)")
                                    .font(InkTheme.monoFont(size: 11.5, weight: isSelected ? .bold : .regular))
                                Text(l10n.t(sizeOption.l10nKey))
                                    .font(InkTheme.uiFont(size: 9.5))
                            }
                            .foregroundStyle(isSelected ? InkTheme.paperBackground : InkTheme.primaryInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(isSelected ? InkTheme.primaryInk : InkTheme.paperBackground)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < ReaderFontSize.allCases.count - 1 {
                            Rectangle()
                                .fill(InkTheme.strongBorder)
                                .frame(width: 1)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .clipShape(RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall))
                .overlay(
                    RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                        .stroke(InkTheme.strongBorder, lineWidth: 1)
                )
            }

            InkDivider()

            // Font Family (5 classic curated reading typefaces)
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel(l10n.uiLabel(.fontFamily))
                VStack(spacing: 6) {
                    ForEach(ReaderFontFamily.allCases) { font in
                        let isSelected = settings.fontFamily == font
                        Button {
                            libraryViewModel.updateSettings { $0.fontFamily = font }
                        } label: {
                            HStack {
                                Text(l10n.t(font.l10nKey))
                                    .font(InkTheme.uiFont(size: 12.5, weight: isSelected ? .semibold : .regular))
                                Spacer()
                                Text(font.previewSample)
                                    .font(previewSwiftUIFont(for: font))
                                    .opacity(isSelected ? 0.95 : 0.72)
                            }
                            .foregroundStyle(isSelected ? InkTheme.paperBackground : InkTheme.primaryInk)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                                    .fill(isSelected ? InkTheme.primaryInk : InkTheme.paperBackground)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                                    .stroke(isSelected ? InkTheme.strongBorder : InkTheme.subtleBorder, lineWidth: 1)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 320)
        .background(InkTheme.paperBackground)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(InkTheme.monoFont(size: 10.5, weight: .semibold))
            .tracking(l10n.isUppercaseUI ? 0.8 : 0.2)
            .foregroundStyle(InkTheme.secondaryInk)
    }

    private func previewSwiftUIFont(for family: ReaderFontFamily) -> Font {
        switch family {
        case .songti: return .custom("Songti SC", size: 12.5)
        case .kaiti: return .custom("Kaiti SC", size: 13)
        case .heiti: return .system(size: 12, weight: .regular)
        case .charter: return .custom("Charter", size: 12.5)
        case .mono: return .custom("Menlo", size: 11)
        }
    }
}
