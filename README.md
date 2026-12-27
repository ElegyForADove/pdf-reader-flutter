# PDF 阅读器 · Flutter 实现

Material 3 Expressive 风格的安卓 PDF 阅读器。当前版本 **v0.1.7**，通过 GitHub Actions 构建 release APK。

> 设计文档：[`../pdf-reader-design/`](../pdf-reader-design/)
> 视觉样板：[`../output/pdf-reader-design-sample.html`](../output/pdf-reader-design-sample.html)
> 交接说明：[`../项目交接README.md`](../项目交接README.md)

---

## 构建环境

**本工程不能在 arm64 Android 设备上直接编译。**

Flutter 的构建工具链（`dart`、`gen_snapshot`、`flutter_tester`）官方只提供 **x86-64 Linux** 版本，需要 glibc；在 arm64 Android 上无法执行。代码在本机编写，编译走 GitHub Actions。

| 平台 | 能否 `flutter build apk` |
|---|---|
| x86-64 Linux / macOS | ✅ |
| Windows（x64） | ✅ |
| **arm64 Android** | ❌ 工具链架构不匹配 |

### 推荐构建方式

**GitHub Actions（当前使用）**：推送到 `main` 后自动构建，在 Actions → `Build APK` → Artifacts → `apk-release` 下载按 ABI 拆分的 APK（arm64-v8a / armeabi-v7a / x86_64）。配置见 [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml)。

CI 流程：`flutter pub get` → `flutter analyze --no-fatal-infos` → `flutter test` → `flutter build apk --release --split-per-abi` → 上传产物。代码检查为 **0 error / 0 warning**，15 个单元测试全部通过；20 条 `info` 级弃用提示不阻塞构建。

**本地电脑**：

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
# 或 ./tool/build.sh apk
```

### Android 构建工具链版本（重要）

Flutter 3.50.4 对 Android 依赖有硬性下限，已按官方模板对齐：

| 依赖 | 版本 | 位置 |
|---|---|---|
| Gradle | 9.5.0 | `android/gradle/wrapper/gradle-wrapper.properties` |
| AGP | 9.3.1 | `android/settings.gradle.kts` |
| Kotlin Gradle Plugin | 2.4.20 | `android/settings.gradle.kts` |
| compileSdk / targetSdk | 36 | Flutter 默认值 |
| minSdk | 24 | `android/app/build.gradle.kts` |

`android/gradle.properties` 保留了官方模板的 `android.newDsl=false` 与 `android.builtInKotlin=false`；`app/build.gradle.kts` 去掉了旧的 `kotlin-android` 插件与 `kotlinOptions` 块，改用顶层 `kotlin { compilerOptions { jvmTarget = JVM_17 } }`。

### 签名

仓库内置了固定调试签名 `android/debug.keystore`，`release` buildType 使用 `signingConfigs["releaseKey"]`。**同一台设备后续版本可直接覆盖安装，无需卸载，书架与阅读进度保留。** 该签名仅适合自测，正式发布需更换自有密钥。

---

## 技术栈

| 层 | 选型 |
|---|---|
| 框架 | Flutter 3.50.4 / Dart 3.14.4 |
| PDF 引擎 | `syncfusion_flutter_pdfviewer: ^36.1.30` + `syncfusion_flutter_pdf: 36.1.30`（内含 PDFium） |
| 主题 | Material 3 Expressive（自建，令牌对照 androidx 官方源码核实） |
| 状态管理 | `ChangeNotifier` + `AnimatedBuilder` |
| 持久化 | JSON 文件（原子写入，无需 SQLite 原生依赖） |
| 文件访问 | SAF（Storage Access Framework），不申请存储权限 |

---

## 目录结构

```
lib/
├── main.dart                       应用入口 + 主题切换 + 生命周期
├── core/
│   ├── theme/
│   │   ├── m3_tokens.dart          Expressive 形状 / 动效 / 加载指示器参数
│   │   ├── m3_colors.dart          tonal palette 色板 + 荧光高亮色板
│   │   └── m3_theme.dart           ThemeData 构建 + PressScale 组件
│   └── data/
│       ├── models.dart             PdfDoc / Annotation / SearchHit
│       ├── repository.dart         JSON 持久化
│       └── importer.dart           SAF 导入 + 导入时解析总页数
├── features/
│   ├── library/library_screen.dart 书架
│   └── reader/
│       ├── reader_screen.dart      阅读器主界面 + 交互 + 菜单
│       ├── reader_overlays.dart    顶栏/底栏/搜索面板/批注列表/选色/目录
│       └── pdf_engine.dart         Syncfusion 封装
└── widgets/
    └── cover_thumb.dart            确定性渐变封面

android/app/src/main/
├── AndroidManifest.xml
├── java/com/example/pdf_reader/MainActivity.java   SAF 文件选择 + readBytes
└── res/drawable/ic_launcher.xml                    矢量启动图标

android/debug.keystore              固定测试签名
test/m3_tokens_test.dart            设计令牌单元测试（15 个）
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

**层次靠 surface 容器色阶，不靠投影**——除 elevated 按钮外界面零 `BoxShadow`，零 `BackdropFilter`。紫色只做小面积点缀，不做大面积纯色填充。

---

## 功能现状

- **导入**：SAF 选 PDF，导入时立即用 `PdfDocument(inputBytes:)` 解析总页数并写入书架；重复导入自动去重
- **阅读**：页数 **<120** 默认纵向连续滚动；页数 **≥120** 自动用单页翻页（连续模式在引擎内部一次性挂载全部页，大书易卡），可在菜单原地切换、按书记忆，不重新打开文件；「更多」提供上一页 / 下一页 / 跳转指定页
- **沉浸**：单击页面（引擎原生 `onTap`）缩回顶栏底栏并隐藏系统栏，再点一次恢复；沉浸中按返回先唤出工具栏；可选 8 秒无操作自动隐藏
- **缩放**：双指、双击缩放与底栏 `+ / -` 共用 `controller.zoomLevel`，通过 `onZoomLevelChanged` 只刷新底栏 `ValueListenableBuilder`，不整屏重建
- **搜索**：`controller.searchText(String)` + `PdfTextSearchResult` 监听命中数与导航
- **批注**：长按选词后底栏「高亮」选荧光色（opacity 0.85）；便签按页保存到本地 JSON
- **进度**：页码变化时防抖合并落盘、退出时强制保存真实页码；JSON 写入串行排队避免并发覆盖；解析总页数放到后台 isolate
- **图标**：Adaptive Icon（蓝底满幅 + 文档安全区），超椭圆/圆形遮罩无白边
- **主题**：跟随系统 / 浅色 / 深色 / 护眼 / 纯黑；可切「自动隐藏工具栏」「保持屏幕常亮」
- **省电**：切后台时把 `SfPdfViewer` 从树上摘掉并清空搜索，避免引擎持续渲染

---

## 版本历史

| 版本 | 主要内容 |
|---|---|
| 0.1.0 | 首版 Flutter 实现，完成 Material 3 Expressive 主题与核心界面 |
| — | 修复 3 个 analyzer error、2 个 warning、测试过冲断言、CI `--no-fatal-infos` |
| — | 升级 Gradle 9.5.0 / AGP 9.3.1 / Kotlin 2.4.20，补齐图标与固定签名，首次打出 APK |
| — | 修复列表项点击被吞、导入时解析页数、加载失败回调 |
| 0.1.3 | 修复「文档信息」关闭按钮 context 失效；默认改连续滚动；高亮调亮；统一手势与按钮缩放 |
| **0.1.4** | 底栏精简为 5 项固定宽胶囊防溢出；「更多」菜单加翻页；分离页数回填与进度保存 |
| **0.1.5** | 自适应图标消除超椭圆白边；≥120 页自动单页模式 + 原地切换不重启；单击 `onTap` 切换沉浸并隐藏系统栏；缩放局部刷新、进度防抖串行写入、导入页数后台解析 |
| **0.1.6** | 翻译功能：Bing 免费翻译（默认）+ Google 兜底 + 自定义 OpenAI 兼容接口；选中文字浮动「翻译选中内容」、顶栏翻译本页（isolate 提取）；结果弹窗支持切换目标语言/复制/缓存 |
| **0.1.7** | **修复翻译一律失败**：Dart 的 `HttpClient` 在本机与 Bing 的会话校验不兼容（同一台设备上 Node / Java / 原生 HttpURLConnection 均成功），改为把网络请求下沉到 Android 原生层 `HttpBridge.java`；设置页新增「测试翻译源」按钮可一键诊断 |

---

## 已知限制

### 架构层面

| 项 | 说明 |
|---|---|
| 需 x86-64 环境编译 | 见上文，Flutter 工具链限制 |
| Syncfusion 商业授权 | 正式发布前需购买；可换 MIT 的 `pdfx`（同为 PDFium），但需自行封装搜索与选择。未填 license key 时可能弹授权提示 |
| 引擎缓存策略不可控 | Syncfusion 内部无生命周期处理，切后台时本项目主动摘掉 `SfPdfViewer` 停渲染 |

### 功能层面

| 项 | 现状 |
|---|---|
| 高亮持久化 | 高亮只加在引擎内存里，退出该书再进入会消失；便签会持久化到 JSON |
| PDF 目录（书签） | 弹窗为占位提示，未接 `document.bookmarks` |
| 书架搜索框 | 输入框未接过滤逻辑 |
| 外部打开 PDF | Manifest 声明了 `ACTION_VIEW`，但未实现接收逻辑；请从书架 `+` 导入 |
| 缩略图导航 / 双栏 / 批注导出回 PDF / TTS / OCR | 未实现（设计文档中的 P1 进阶项） |

---

## 引擎 API 核实表

全部对照 `syncfusion_flutter_pdfviewer` / `syncfusion_flutter_pdf` **36.1.30** 官方源码核实，非凭记忆：

| 能力 | 真实 API |
|---|---|
| 跳页 | `PdfViewerController.jumpToPage(int)` → **返回 `void`**（页码从 1 开始） |
| 当前页 | `controller.pageNumber`（非空 `int`，1-based） |
| 搜索 | `controller.searchText(String)` 是**方法** → `PdfTextSearchResult`，通过 `addListener` 监听 `isSearchCompleted` |
| 搜索导航 | `searchResult.nextInstance()` / `previousInstance()` / `clear()` |
| 取选中文字 | `SfPdfViewerState.getSelectedTextLines()` → `List<PdfTextLine>`，通过 `GlobalKey<SfPdfViewerState>` 获取；**不在 controller 上** |
| 加高亮 | `sf.HighlightAnnotation(textBoundsCollection: lines)`，`ann.color` 是 Flutter `Color`（`PdfColor` 未从 `pdfviewer.dart` 导出），`ann.opacity` 控制透明度 |
| 批注管理 | `controller.addAnnotation` / `getAnnotations` / `removeAllAnnotations` |
| 总页数 | `onDocumentLoaded` 回调中 `details.document.pages.count`（**不是 `length`**） |
| 加载失败 | `SfPdfViewer.onDocumentLoadFailed` → `PdfDocumentLoadFailedDetails` |
| 缩放同步 | `controller.zoomLevel` 可读写 + `onZoomLevelChanged` → `PdfZoomDetails` |
| 单击页面 | `SfPdfViewer.onTap` → `PdfGestureDetails`（外层 `GestureDetector` 竞争不过引擎内部手势，且引擎回调已排掉长按/拖动） |
| 导入时解析页数 | `syncfusion_flutter_pdf` 的 `PdfDocument(inputBytes: bytes).pages.count` |

详见 [`../pdf-reader-design/09-Flutter实现说明.md`](../pdf-reader-design/09-Flutter实现说明.md)（部分旧描述以上表为准）。
