import SwiftUI

public struct AssignShelvesSheet: View {
    @Bindable public var viewModel: LibraryViewModel
    public let book: Book
    @Environment(\.dismiss) private var dismiss

    @State private var selectedIDs: Set<UUID>
    @State private var quickShelfName: String = ""
    @State private var errorMessage: String? = nil

    private var l10n: LocalizationManager { viewModel.localization }

    public init(viewModel: LibraryViewModel, book: Book) {
        self.viewModel = viewModel
        self.book = book
        self._selectedIDs = State(initialValue: Set(book.shelfIDs))
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 4) {
                Text(l10n.uiLabel(.assignShelvesTitle))
                    .font(InkTheme.monoFont(size: 12.5, weight: .semibold))
                    .tracking(l10n.isUppercaseUI ? 0.8 : 0.3)
                    .foregroundStyle(InkTheme.primaryInk)
                Text(book.title)
                    .font(InkTheme.serifFont(size: 14))
                    .foregroundStyle(InkTheme.secondaryInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            InkDivider(strong: true)

            if viewModel.shelves.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text(l10n.t(.assignShelvesEmptyHint))
                        .font(InkTheme.uiFont(size: 12.5))
                        .foregroundStyle(InkTheme.secondaryInk)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.shelves) { shelf in
                            let isSelected = selectedIDs.contains(shelf.id)
                            Button {
                                if isSelected {
                                    selectedIDs.remove(shelf.id)
                                } else {
                                    selectedIDs.insert(shelf.id)
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(isSelected ? InkTheme.primaryInk : InkTheme.paperBackground)
                                            .frame(width: 16, height: 16)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 3)
                                                    .stroke(InkTheme.strongBorder, lineWidth: 1)
                                            )
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(InkTheme.paperBackground)
                                        }
                                    }

                                    Text(shelf.name)
                                        .font(InkTheme.serifFont(size: 14))
                                        .foregroundStyle(InkTheme.primaryInk)

                                    Spacer()
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            InkDivider()
                        }
                    }
                }
            }

            InkDivider()

            // Quick add shelf inline
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    InkTextFieldContainer {
                        TextField(l10n.t(.newShelfPlaceholder), text: $quickShelfName)
                            .textFieldStyle(.plain)
                            .font(InkTheme.uiFont(size: 12.5))
                            .foregroundStyle(InkTheme.primaryInk)
                            .onSubmit {
                                createAndSelectShelf()
                            }
                    }
                    Button(l10n.t(.addShelf)) {
                        createAndSelectShelf()
                    }
                    .buttonStyle(InkButtonStyle(compact: true))
                    .disabled(quickShelfName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(InkTheme.uiFont(size: 11))
                        .foregroundStyle(InkTheme.destructiveInk)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            InkDivider(strong: true)

            // Footer buttons
            HStack {
                Spacer()
                Button(l10n.t(.cancel)) {
                    dismiss()
                }
                .buttonStyle(InkButtonStyle(compact: true))

                Button(l10n.t(.save)) {
                    viewModel.setBookShelves(bookID: book.id, shelfIDs: selectedIDs)
                    dismiss()
                }
                .buttonStyle(InkButtonStyle(isProminent: true, compact: true))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 400, height: 380)
        .background(InkTheme.paperBackground)
    }

    private func createAndSelectShelf() {
        switch viewModel.createShelf(name: quickShelfName) {
        case .success(let created):
            selectedIDs.insert(created.id)
            quickShelfName = ""
            errorMessage = nil
        case .failure(.duplicateName):
            errorMessage = l10n.t(.shelfNameExists)
        case .failure(.emptyName):
            errorMessage = nil
        }
    }
}
