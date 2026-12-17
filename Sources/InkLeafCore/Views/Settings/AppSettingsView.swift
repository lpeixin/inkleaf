import SwiftUI

public struct AppSettingsView: View {
    @Bindable public var viewModel: LibraryViewModel
    @Environment(\.dismiss) private var dismiss

    private var l10n: LocalizationManager { viewModel.localization }

    public init(viewModel: LibraryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(l10n.uiLabel(.appSettingsTitle))
                    .font(InkTheme.monoFont(size: 13, weight: .semibold))
                    .tracking(l10n.isUppercaseUI ? 0.9 : 0.3)
                    .foregroundStyle(InkTheme.primaryInk)
                Spacer()
                Button(l10n.t(.done)) {
                    dismiss()
                }
                .buttonStyle(InkButtonStyle(compact: true))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            InkDivider(strong: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Language Section
                    sectionHeader(l10n.uiLabel(.languageSection))
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(l10n.t(.languageLabel))
                                .font(InkTheme.uiFont(size: 13))
                                .foregroundStyle(InkTheme.primaryInk)
                            Spacer()
                            InkSegmentedControl(
                                options: AppLanguage.allCases,
                                selection: Binding(
                                    get: { viewModel.settings.language },
                                    set: { newLang in
                                        viewModel.updateSettings { $0.language = newLang }
                                    }
                                ),
                                uppercase: false
                            ) { lang in
                                lang.nativeDisplayName
                            }
                        }

                        Text(l10n.t(.languageRestartNote))
                            .font(InkTheme.uiFont(size: 11.5))
                            .foregroundStyle(InkTheme.secondaryInk)
                    }

                    InkDivider()

                    // Appearance Section
                    sectionHeader(l10n.uiLabel(.appearanceSection))
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: Binding(
                            get: { viewModel.settings.coverEInkFilterEnabled },
                            set: { enabled in
                                viewModel.updateSettings { $0.coverEInkFilterEnabled = enabled }
                            }
                        )) {
                            Text(l10n.t(.coverEInkFilter))
                                .font(InkTheme.uiFont(size: 13))
                                .foregroundStyle(InkTheme.primaryInk)
                        }
                        .toggleStyle(.checkbox)

                        Text(l10n.t(.coverEInkFilterHint))
                            .font(InkTheme.uiFont(size: 11.5))
                            .foregroundStyle(InkTheme.secondaryInk)
                    }

                    InkDivider()

                    // Default Reader Mode Section
                    sectionHeader(l10n.uiLabel(.defaultReaderSection))
                    HStack {
                        Text(l10n.t(.readingMode))
                            .font(InkTheme.uiFont(size: 13))
                            .foregroundStyle(InkTheme.primaryInk)
                        Spacer()
                        InkSegmentedControl(
                            options: ReadingMode.allCases,
                            selection: Binding(
                                get: { viewModel.settings.readingMode },
                                set: { mode in
                                    viewModel.updateSettings { $0.readingMode = mode }
                                }
                            ),
                            uppercase: l10n.isUppercaseUI
                        ) { mode in
                            l10n.t(mode.l10nKey)
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 450, height: 360)
        .background(InkTheme.paperBackground)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(InkTheme.monoFont(size: 11, weight: .semibold))
            .tracking(l10n.isUppercaseUI ? 0.9 : 0.3)
            .foregroundStyle(InkTheme.secondaryInk)
    }
}
