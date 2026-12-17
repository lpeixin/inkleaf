import SwiftUI

public struct MainView: View {
    @Bindable public var libraryViewModel: LibraryViewModel
    @State private var readerViewModel: ReaderViewModel? = nil

    public init(libraryViewModel: LibraryViewModel) {
        self.libraryViewModel = libraryViewModel
    }

    public var body: some View {
        ZStack {
            if let readerVM = readerViewModel, libraryViewModel.activeBookID == readerVM.bookID {
                ReaderView(viewModel: readerVM) {
                    libraryViewModel.closeReader()
                }
            } else {
                LibraryView(viewModel: libraryViewModel)
            }
        }
        .frame(
            minWidth: InkTheme.minWindowWidth,
            minHeight: InkTheme.minWindowHeight
        )
        .background(InkTheme.paperBackground)
        .background(WindowConfigurator())
        .preferredColorScheme(.light)
        .onChange(of: libraryViewModel.activeBookID) { _, newBookID in
            if let newBookID,
               let book = libraryViewModel.books.first(where: { $0.id == newBookID }) {
                if readerViewModel?.bookID != newBookID {
                    readerViewModel = ReaderViewModel(libraryViewModel: libraryViewModel, book: book)
                }
            } else {
                readerViewModel = nil
            }
        }
    }
}
