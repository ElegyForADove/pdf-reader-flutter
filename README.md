# PDF 阅读器 · Flutter 实现

Material 3 Expressive 风格的安卓 PDF 阅读器。

> 设计文档：[`../pdf-reader-design/`](../pdf-reader-design/)
> 视觉样板：[`../output/pdf-reader-design-sample.html`](../output/pdf-reader-design-sample.html)

---

## ⚠️ 构建环境要求（重要）

**本工程不能在 arm64 Android 设备上直接编译。**

Flutter 的构建工具链（`dart`、`gen_snapshot`、`flutter_tester`）官方只提供
**x86-64 Linux** 版本，需要 glibc。在 arm64 Android 上无法执行。

| 平台 | 能否 `flutter build apk` |
|---|---|
| x86-64 Linux / macOS | ✅ |
| Windows（x64） | ✅ |
| **arm64 Android** | ❌ 工具链架构不匹配 |
| x86-64 Android 模拟器 | ⚠️ 理论上可，但本机无 Android SDK/NDK |

**本仓库的代码是在这台 arm64 Android 设备上写的，但未经真机编译验证。**
代码经过了两轮静态校验（结构自洽 + 引擎 API 对照源码），但**首次编译可能仍需微调**。

### 推荐构建方式

**方式 A：GitHub Actions（免费，最省事）**

推送到 GitHub 后自动构建，Actions 页面下载 APK 即可。
配置见 [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml)。

```
Actions → Build APK → Artifacts → apk-release
```

**方式 B：本地电脑**

```bash
git clone <repo> && cd pdf_reader
flutter pub get
flutter run          # 或 ./tool/build.sh apk
```

---

## 技术栈

| 层 | 选型 |
|---|---|
| 框架 | Flutter 3.50.4 / Dart 3.14.4 |
| PDF 引擎 | Syncfusion PDF Viewer 36.1.30（内含 PDFium） |
| 主题 | Material 3 Expressive（自建，令牌对照官方源码核实） |
| 状态管理 | `ChangeNotifier` + `AnimatedBuilder` |
| 持久化 | JSON 文件（原子写入，无需 SQLite 原生依赖） |
| 文件访问 | SAF（Storage Access Framework），不申请存储权限 |

---

## 目录结构

```
lib/
├── main.dart                       应用入口 + 主题切换
├── core/
│   ├── theme/
│   │   ├── m3_tokens.dart          Expressive 形状 / 动效 / 加载指示器参数
│   │   ├── m3_colors.dart          tonal palette 色板
│   │   └── m3_theme.dart           ThemeData 构建 + PressScale 组件
│   └── data/
│       ├── models.dart             PdfDoc / Annotation / SearchHit
│       ├── repository.dart         JSON 持久化
│       └── importer.dart           SAF 导入
├── features/
│   ├── library/library_screen.dart 书架
│   └── reader/
│       ├── reader_screen.dart      阅读器主界面
│       ├── reader_overlays.dart    顶栏/底栏/搜索面板/批注列表/选色
│       └── pdf_engine.dart         Syncfusion 封装
└── widgets/
    └── cover_thumb.dart            封面缩略图

android/app/src/main/
├── AndroidManifest.xml
├── java/com/example/pdf_reader/MainActivity.java   SAF 文件选择
└── res/values/styles.xml

test/
└── m3_tokens_test.dart             设计令牌的单元测试（对照官方数值）
```

---

## 设计语言落地要点

**Material 3 Expressive**，令牌全部对照 androidx 官方源码核实：

| 项 | 来源 | 实现 |
|---|---|---|
| 形状尺度 | `ShapeTokens.kt` | `M3Shape`，含 3 个 Increased 变体 |
| 弹簧参数 | `ExpressiveMotionTokens.kt` | `M3Spring` 保留原值 + `M3Motion` 曲线近似 |
| 动效规格 | `MotionScheme.kt` | spatial/effects × default/fast/slow |
| 加载指示器 | `LoadingIndicator.kt` | 48dp 容器 / 38dp 指示器 / 650ms 形变 |
| 色板 | `ColorScheme.kt` | tonal palette 派生 |

**层次靠 surface 容器色阶，不靠投影**——除 elevated 按钮外界面零 `BoxShadow`，
零 `BackdropFilter`。这是 M3 与 Material 2 最本质的差别。

---

## 构建脚本

```bash
./tool/build.sh apk        # release APK（按 ABI 拆分）
./tool/build.sh apk-debug  # debug APK
./tool/build.sh run        # 跑在设备上
./tool/build.sh analyze    # 静态检查
./tool/build.sh test       # 单元测试
./tool/build.sh clean      # 清理
```

需要 `FLUTTER_ROOT` 环境变量或把 `flutter` 加进 PATH。

---

## 已知限制

### 架构层面

| 项 | 说明 |
|---|---|
| 需 x86-64 环境编译 | 见上文，Flutter 工具链限制 |
| Syncfusion 商业授权 | 正式发布前需购买；可换 MIT 的 `pdfx`（同为 PDFium），但需自行封装搜索与选择 |
| 引擎缓存策略不可控 | Syncfusion 内部无生命周期处理，切后台时本项目主动摘掉 `PdfViewer` 停渲染；其余缓存行为无法精确干预 |

### 功能层面

| 项 | 现状 |
|---|---|
| PDF 目录（书签） | 未接引擎的 bookmark API，先用缩略图导航 |
| 缩略图导航 | 未实现 |
| 双栏布局（平板） | 未实现 |
| 批注导出回 PDF | 未实现（数据层已预留） |
| TTS 朗读 | 未实现 |
| 扫描件 OCR | 未实现 |

功能缺口均为 `pdf-reader-design/04-功能清单.md` 中的 P1 进阶项。

---

## 实现说明

引擎 API 全部对照 `syncfusion_flutter_pdfviewer 36.1.30` 源码核实，非凭记忆：

| 能力 | 真实 API |
|---|---|
| 翻页 | `jumpToPage(int)`（页码从 1 开始） |
| 搜索 | 设置 `controller.searchText` 字段 → 监听 `PdfTextSearchResult`（**非回调式**） |
| 搜索导航 | `searchResult.nextInstance()` / `previousInstance()` |
| 取选中文字 | `controller.getSelectedTextLines()` → `List<PdfTextLine>` |
| 加高亮 | `HighlightAnnotation(textBoundsCollection: lines)`（引擎原生批注） |
| 批注管理 | `addAnnotation` / `getAnnotations` / `removeAnnotation` |

详见 [`../pdf-reader-design/09-Flutter实现说明.md`](../pdf-reader-design/09-Flutter实现说明.md)。
