# InkLeaf

**English** | [简体中文](README_zh.md)

**InkLeaf** (*墨页*) is a lightweight, native macOS EPUB reader built with SwiftUI, AppKit, and `WKWebView`. Designed to evoke the calm clarity of E-Ink displays and printed paper books, InkLeaf strips away gradients, heavy drop shadows, and distracting chrome so reading stays front and center.

![InkLeaf Library List View](docs/screenshots/en-library-list.png)

---

## Design Philosophy

InkLeaf follows a restrained high-contrast paper-and-ink visual system crafted for long reading sessions:

| Role | Token | Value |
| --- | --- | --- |
| Primary Paper Surface | `paperBackground` | `#F4F2EC` |
| Secondary Card Surface | `secondarySurface` | `#EFECE4` |
| Primary Ink / Active Fill | `primaryInk` | `#1A1A1A` |
| Secondary Ink / Metadata | `secondaryInk` | `#6E6B64` |
| Subtle Divider | `subtleBorder` | `#D5D1C7` |
| Active Selection State | Inverted E-Ink | `#1A1A1A` fill + `#F4F2EC` text |

- **Editorial Typography**: Serif titles and body copy paired with uppercase, tracked monospace UI tags (`ALL BOOKS`, `READING`, `FINISHED`, `EPUB`).
- **Crisp Borders**: Sharp `1px` borders, subtle `4px`–`6px` corner radii, and an optional low-saturation paper filter for book covers.
- **Thoughtful Window Ergonomics**: Defaults to `1000 × 760` (minimum `760 × 580`), supports macOS full-screen reading, and automatically remembers your last window position and size.

---

## Screenshots

### Library — List & Grid Shelf Views

Switch effortlessly between a detailed typographic list view and a clean cover grid shelf, complete with status filters (`ALL BOOKS`, `READING`, `FINISHED`), custom shelves, instant search, and sorting.

| List View | Grid Shelf View |
| :---: | :---: |
| ![English Library List View](docs/screenshots/en-library-list.png) | ![English Library Grid View](docs/screenshots/en-library-grid.png) |

### Immersive E-Ink Reader

Distraction-free reading with CSS multi-column pagination or smooth continuous scrolling, slide-over table of contents, real-time typography controls, and click-to-hide toolbars.

![English Reader View](docs/screenshots/en-reader.png)

---

## Key Features

### 1. Library Management & Import
- **Multiple Import Paths**: Click `+ IMPORT`, choose `File → Import EPUB…` (`⌘O`), or drag and drop one or more `.epub` files directly onto the window.
- **Self-Contained Storage**: Imported `.epub` files are copied into your local Application Support folder with metadata, covers, chapters, and TOC extracted automatically.
- **Filtering, Search & Sorting**: Filter by reading status (`ALL BOOKS` / `READING` / `FINISHED`), filter by custom shelf, search by title or author in real time, and sort by Recently Read, Recently Added, or Title.
- **Quick Book Actions**: Right-click or use the row menu to open a book, edit shelf assignments, mark as Finished or Unread, or remove from the library.

### 2. Custom Shelves (Categories)
- Create, rename, and delete custom shelves (e.g., *Philosophy*, *Literature*, *Essays*, *To Read*).
- Assign any book to **one or multiple shelves** via the context menu or inline shelf editor.
- Switch active shelves directly from the `SHELVES ▾` menu in both List and Grid views.

### 3. Immersive Reader
- **Two Reading Modes**:
  - **Paginated Mode**: Crisp CSS multi-column pages with zero mid-line clipping. Navigate via left/right edge clicks, `←` / `→`, `Space` / `Shift+Space`, `PageUp` / `PageDown`, or horizontal two-finger trackpad swipes—seamlessly crossing chapter boundaries.
  - **Continuous Scroll Mode**: Smooth vertical scrolling with clean previous/next chapter navigation at chapter ends.
- **5 Curated Reading Typefaces**:
  1. Songti / Serif (`Songti SC`, `Georgia`, `serif`)
  2. Kaiti / Calligraphic (`Kaiti SC`, `Palatino`, `serif`)
  3. Heiti / Sans (`PingFang SC`, `-apple-system`, `sans-serif`)
  4. Charter Editorial (`Charter`, `Songti SC`, `serif`)
  5. Minimal Mono (`Menlo`, `PingFang SC`, `monospace`)
- **5 Font Size Presets**: `14px`, `16px`, `18px`, `20px`, and `24px` with a comfortable `1.75` line height and balanced margins.
- **TOC Drawer & Auto-Hide Bars**: Jump to any chapter or `#anchor` from the slide-over Contents drawer; click the center of the page to hide or reveal the top and bottom toolbars.
- **Exact Progress Persistence**: Automatically tracks chapter index, in-chapter position, and weighted overall percentage across launches and layout changes.

### 4. Zero-Dependency Native EPUB Engine
- Pure Swift ZIP extractor built on Apple's native `Compression` framework (supports Store/Deflate, ZIP64, and Zip Slip path-traversal protection).
- Full EPUB 2 & EPUB 3 parsing: `META-INF/container.xml`, `content.opf`, EPUB 3 `cover-image` & EPUB 2 `<meta name="cover">`, EPUB 3 `nav.xhtml`, and EPUB 2 `toc.ncx`.

### 5. Bilingual Interface (English / 简体中文)
- Auto-detects your macOS system preferred language (`Locale.preferredLanguages`) on first launch.
- Switch between English and Simplified Chinese anytime in Preferences—updates immediately without restarting.

---

## Keyboard Shortcuts & Gestures

| Action | Shortcut / Gesture |
| --- | --- |
| Import EPUB | `⌘O` or drag & drop `.epub` onto window |
| Next Page (Paginated) | `→`, `Space`, `PageDown`, right edge click, or trackpad swipe left |
| Previous Page (Paginated) | `←`, `Shift+Space`, `PageUp`, left edge click, or trackpad swipe right |
| Toggle Reader Toolbars | Click center of the page |
| Close Drawer / Return to Library | `Esc` |

---

## Project Structure

```text
inkleaf-epub/
├── Package.swift
├── Resources/
│   └── Info.plist
├── scripts/
│   └── build-app.sh
├── docs/
│   └── screenshots/
├── Sources/
│   ├── InkLeaf/
│   │   └── InkLeafApp.swift               # App entry point, menu bar commands, file open handler
│   └── InkLeafCore/
│       ├── App/                           # Window size & frame persistence
│       ├── DesignSystem/                  # E-Ink color tokens, typography, and reusable components
│       ├── Models/                        # Book, Shelf, ReadingProgress, AppSettings
│       ├── Services/                      # ZIPArchive, EPUBParser, StorageService, LocalizationManager
│       ├── ViewModels/                    # LibraryViewModel, ReaderViewModel
│       └── Views/
│           ├── Library/                   # List & Grid views, Covers, Shelf sheets
│           ├── Reader/                    # WKWebView bridge, CSS/JS engine, TOC drawer, Typography popover
│           └── Settings/                  # Bilingual & E-Ink preferences
└── Tests/
    └── InkLeafTests/                      # EPUB 2/3 parser, shelves, persistence & localization tests
```

---

## Requirements & Build

- **macOS 14.0+**
- **Xcode 15+** / **Swift 5.9+**

### Option 1: Open in Xcode (Recommended)
```bash
git clone https://github.com/lpeixin/inkleaf-epub.git
cd inkleaf-epub
open Package.swift
```
Select the `InkLeaf` scheme targeting **My Mac**, then press `⌘R` to build and run.

### Option 2: Run from Terminal
```bash
swift run InkLeaf
```

### Option 3: Build Standalone `InkLeaf.app` or Release `.dmg`
```bash
./scripts/build-app.sh
open build/InkLeaf.app

# Build a compressed drag-to-install .dmg (set INKLEAF_UNIVERSAL=1 for arm64 + x86_64)
INKLEAF_UNIVERSAL=1 ./scripts/build-dmg.sh 1.0.0
```

### Run Unit Tests
```bash
swift test
```

---

## Privacy & Local Storage

InkLeaf is 100% local and offline. No telemetry, no analytics, and no network requests are made. All books, reading progress, shelves, and preferences are stored solely on your Mac inside `~/Library/Application Support/InkLeaf/`.

---

## License

Released under the [MIT License](LICENSE).
