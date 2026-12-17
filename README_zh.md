# 墨页 InkLeaf

[English](README.md) | **简体中文**

**墨页（InkLeaf）** 是一款轻量、流畅、原生打造的 macOS EPUB 电子书阅读器，基于 SwiftUI、AppKit 与 `WKWebView` 构建。界面设计严格模拟高端电纸书（E-Ink）与实体纸质书的克制美学——摒弃花哨渐变、重阴影与高饱和色块，让阅读回归纯粹的纸墨体验。

![墨页书架列表视图](docs/screenshots/zh-library-list.png)

---

## 设计理念与色彩规范

墨页采用低刺激、高对比度的暖白纸张与墨黑配色体系，适合长时间专注阅读：

| 视觉层级 | 设计常量 | 色值 |
| --- | --- | --- |
| 主背景（宣纸暖白） | `paperBackground` | `#F4F2EC` |
| 次级表面 / 卡片底色 | `secondarySurface` | `#EFECE4` |
| 主墨色（文字 / 图标 / 激活底色） | `primaryInk` | `#1A1A1A` |
| 次级墨色（作者 / 元数据） | `secondaryInk` | `#6E6B64` |
| 细分割线 / 边框 | `subtleBorder` | `#D5D1C7` |
| 激活选中态 | 电纸书反色风格 | `#1A1A1A` 黑底 + `#F4F2EC` 纸白字 |

- **出版物级排版**：书名与正文采用优雅衬线体，状态标签、进度与按钮采用清晰等宽/无衬线体。
- **克制的边界细节**：锐利 `1px` 描边、克制的 `4px`–`6px` 圆角、零冗余阴影，并提供可选的封面低饱和度纸质滤镜。
- **窗口记忆与比例**：默认窗口 `1000 × 760`（最小 `760 × 580`），支持自由缩放与 macOS 原生全屏阅读，自动记忆上次关闭时的窗口位置与尺寸。

---

## 界面预览

### 书架管理 — 列表视图与网格书架

支持列表视图与封面网格书架一键切换，顶部提供状态筛选（全部书籍 / 阅读中 / 已读完）、自定义书架分类、实时搜索与多种排序方式。

| 列表视图 | 网格书架视图 |
| :---: | :---: |
| ![中文书架列表视图](docs/screenshots/zh-library-list.png) | ![中文书架网格视图](docs/screenshots/zh-library-grid.png) |

### 沉浸式纸墨阅读器

支持 CSS 多栏左右翻页与上下连续滚动两种模式，内置呼出式目录抽屉、实时排版设置面板与点击自动隐藏工具栏。

![中文阅读器视图](docs/screenshots/zh-reader.png)

---

## 核心功能

### 1. 书架与书籍管理
- **多方式导入**：支持点击顶部 `+ 导入书籍` 按钮、菜单栏 `导入 EPUB 书籍…`（`⌘O`），以及直接**拖拽单本或多本 `.epub` 文件到窗口**导入。
- **沙盒副本管理**：导入时自动拷贝 `.epub` 至本地应用目录，自动提取书名、作者、封面缩略图、章节与目录结构。
- **筛选、搜索与排序**：支持按阅读状态（全部书籍 / 阅读中 / 已读完）与自定义分类组合筛选，支持书名/作者实时搜索，以及按最近阅读、最近添加、书名排序。
- **快捷右键菜单**：支持打开阅读、编辑所属分类、标记为已读完 / 未读、从书架移除。

### 2. 用户自定义书架分类
- 支持随时**新建、重命名、删除**自定义分类（如：经典文论、散文随笔、史学笔记、待读等）。
- 每本书支持**多选归属多个分类**，可通过书籍菜单随时勾选调整并即时刷新展示。
- 顶部 `书架分类 ▾` 菜单支持按分类查看列表或网格书架，并可一键切回全部分类。

### 3. 沉浸式阅读器
- **两种阅读模式自由切换**：
  - **左右翻页模式**：基于 CSS Multi-column 的无截断分页布局；支持点击左右边缘、方向键 `←` / `→`、空格键 `Space` / `Shift+Space`、`PageUp` / `PageDown` 以及触控板双指左右滑动翻页，跨章首尾无缝衔接。
  - **上下滑动模式**：平滑纵向连续滚动阅读，章末提供清晰的上一章 / 下一章切换入口。
- **5 种精选长文阅读字体**（兼顾中英文混排）：
  1. 宋体 / 衬线（`Songti SC`, `Georgia`, `serif`）
  2. 楷体 / 书卷（`Kaiti SC`, `Palatino`, `serif`）
  3. 黑体 / 现代（`PingFang SC`, `-apple-system`, `sans-serif`）
  4. 报刊衬线（`Charter`, `Songti SC`, `serif`）
  5. 极简等宽（`Menlo`, `PingFang SC`, `monospace`）
- **5 档舒适字号**：小（`14px`）、较小（`16px`）、标准（`18px`）、大（`20px`）、特大（`24px`），匹配 `1.75` 行高与舒适页边距。
- **目录抽屉与纯净视野**：呼出式目录抽屉支持多级章节与 `#anchor` 锚点跳转；点击正文中央自动收起/呼出上下工具栏。
- **精准阅读进度同步**：自动保存章节索引、章内位置与按章节字数加权的全书进度，窗口缩放、切换字号或重启应用后均能精准恢复。

### 4. 零第三方重型依赖的原生 EPUB 引擎
- 纯 Swift ZIP 解压器，底层调用 Apple 原生 `Compression` 框架（支持 Store / Deflate、ZIP64 与 Zip Slip 路径穿越防护）。
- 完整兼容 EPUB 2 与 EPUB 3：支持 `META-INF/container.xml`、`content.opf`、EPUB 3 `cover-image` 与 EPUB 2 `<meta name="cover">` 封面提取、EPUB 3 `nav.xhtml` 与 EPUB 2 `toc.ncx` 嵌套目录解析。

### 5. 中 / 英双语界面
- 首次启动自动检测 macOS 系统首选语言（`Locale.preferredLanguages`），中文环境默认中文，其余默认英文。
- 可随时在「偏好设置」中手动切换中/英文界面，实时生效且无需重启应用。

---

## 快捷键与手势

| 功能 | 快捷键 / 手势 |
| --- | --- |
| 导入 EPUB 书籍 | `⌘O` 或直接拖拽 `.epub` 文件至窗口 |
| 下一页（左右翻页模式） | `→`、`Space`、`PageDown`、点击右侧边缘、触控板双指左滑 |
| 上一页（左右翻页模式） | `←`、`Shift+Space`、`PageUp`、点击左侧边缘、触控板双指右滑 |
| 显示 / 隐藏上下工具栏 | 点击正文中央空白处 |
| 关闭目录抽屉 / 返回书架 | `Esc` |

---

## 项目结构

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
│   │   └── InkLeafApp.swift               # 应用入口、菜单栏命令与外部文件打开处理
│   └── InkLeafCore/
│       ├── App/                           # 窗口默认比例、最小尺寸与位置记忆
│       ├── DesignSystem/                  # E-Ink 配色常量、排版与基础组件
│       ├── Models/                        # Book、Shelf、ReadingProgress、AppSettings
│       ├── Services/                      # ZIPArchive、EPUBParser、StorageService、LocalizationManager
│       ├── ViewModels/                    # LibraryViewModel、ReaderViewModel
│       └── Views/
│           ├── Library/                   # 列表/网格视图、纸质封面、自定义分类管理弹窗
│           ├── Reader/                    # WKWebView 封装、CSS/JS 分页滚动引擎、目录抽屉、排版面板
│           └── Settings/                  # 双语与纸质滤镜偏好设置
└── Tests/
    └── InkLeafTests/                      # EPUB 2/3 解析、分类筛选、持久化与多语言单元测试
```

---

## 环境要求与编译运行

- **macOS 14.0+**
- **Xcode 15+** / **Swift 5.9+**

### 方式 1：使用 Xcode 打开运行（推荐）
```bash
git clone https://github.com/lpeixin/inkleaf-epub.git
cd inkleaf-epub
open Package.swift
```
在 Xcode 顶部选择 Scheme 为 `InkLeaf`（目标 **My Mac**），按 `⌘R` 即可编译运行。

### 方式 2：终端直接运行
```bash
swift run InkLeaf
```

### 方式 3：打包为独立 `InkLeaf.app` 或发布版 `.dmg` 安装包
```bash
./scripts/build-app.sh
open build/InkLeaf.app

# 生成可拖拽安装的压缩版 .dmg（设置 INKLEAF_UNIVERSAL=1 构建 Apple Silicon + Intel 通用版）
INKLEAF_UNIVERSAL=1 ./scripts/build-dmg.sh 1.0.0
```

### 运行单元测试
```bash
swift test
```

---

## 隐私与本地存储

墨页完全离线运行，不包含任何网络请求、统计追踪或云端上传。所有导入的电子书副本、自定义分类、阅读进度与偏好设置均仅保存在你的本地 Mac 目录：`~/Library/Application Support/InkLeaf/`。

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
