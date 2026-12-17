import SwiftUI

public struct ShelfManagementSheet: View {
    @Bindable public var viewModel: LibraryViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var newShelfName: String = ""
    @State private var editingShelfID: UUID? = nil
    @State private var editingName: String = ""
    @State private var errorMessage: String? = nil

    private var l10n: LocalizationManager { viewModel.localization }

    public init(viewModel: LibraryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(l10n.uiLabel(.shelves))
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

            // Create new shelf bar
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    InkTextFieldContainer {
                        TextField(l10n.t(.newShelfPlaceholder), text: $newShelfName)
                            .textFieldStyle(.plain)
                            .font(InkTheme.uiFont(size: 13))
                            .foregroundStyle(InkTheme.primaryInk)
                            .onSubmit {
                                addNewShelf()
                            }
                    }

                    Button {
                        addNewShelf()
                    } label: {
                        Text(l10n.t(.create))
                            .font(InkTheme.monoFont(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(InkButtonStyle(isProminent: true, compact: true))
                    .disabled(newShelfName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(InkTheme.uiFont(size: 11.5))
                        .foregroundStyle(InkTheme.destructiveInk)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            InkDivider()

            // Shelf list
            if viewModel.shelves.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Text(l10n.t(.noShelvesYet))
                        .font(InkTheme.serifFont(size: 15, weight: .semibold))
                        .foregroundStyle(InkTheme.primaryInk)
                    Text(l10n.t(.noShelvesHint))
                        .font(InkTheme.uiFont(size: 12))
                        .foregroundStyle(InkTheme.secondaryInk)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(24)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.shelves) { shelf in
                            shelfRow(shelf)
                            InkDivider()
                        }
                    }
                }
            }
        }
        .frame(width: 440, height: 400)
        .background(InkTheme.paperBackground)
    }

    @ViewBuilder
    private func shelfRow(_ shelf: Shelf) -> some View {
        HStack(spacing: 10) {
            if editingShelfID == shelf.id {
                InkTextFieldContainer {
                    TextField("", text: $editingName)
                        .textFieldStyle(.plain)
                        .font(InkTheme.uiFont(size: 13))
                        .foregroundStyle(InkTheme.primaryInk)
                        .onSubmit {
                            commitRename(shelf.id)
                        }
                }

                Button(l10n.t(.save)) {
                    commitRename(shelf.id)
                }
                .buttonStyle(InkButtonStyle(isProminent: true, compact: true))

                Button(l10n.t(.cancel)) {
                    editingShelfID = nil
                    errorMessage = nil
                }
                .buttonStyle(InkButtonStyle(compact: true))
            } else {
                Image(systemName: "books.vertical")
                    .font(.system(size: 12))
                    .foregroundStyle(InkTheme.secondaryInk)

                Text(shelf.name)
                    .font(InkTheme.serifFont(size: 14, weight: .medium))
                    .foregroundStyle(InkTheme.primaryInk)

                Spacer()

                Text("\(viewModel.bookCount(inShelf: shelf.id))")
                    .font(InkTheme.monoFont(size: 11))
                    .foregroundStyle(InkTheme.secondaryInk)
                    .padding(.trailing, 6)

                Button {
                    editingShelfID = shelf.id
                    editingName = shelf.name
                    errorMessage = nil
                } label: {
                    Text(l10n.t(.rename))
                        .font(InkTheme.monoFont(size: 11))
                }
                .buttonStyle(InkGhostButtonStyle(showBorder: true))

                Button {
                    viewModel.deleteShelf(id: shelf.id)
                    errorMessage = nil
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(InkTheme.destructiveInk)
                }
                .buttonStyle(InkGhostButtonStyle(showBorder: true))
                .help(l10n.t(.deleteShelf))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func addNewShelf() {
        switch viewModel.createShelf(name: newShelfName) {
        case .success:
            newShelfName = ""
            errorMessage = nil
        case .failure(.duplicateName):
            errorMessage = l10n.t(.shelfNameExists)
        case .failure(.emptyName):
            errorMessage = nil
        }
    }

    private func commitRename(_ shelfID: UUID) {
        switch viewModel.renameShelf(id: shelfID, newName: editingName) {
        case .success:
            editingShelfID = nil
            errorMessage = nil
        case .failure(.duplicateName):
            errorMessage = l10n.t(.shelfNameExists)
        case .failure(.emptyName):
            editingShelfID = nil
        }
    }
}
