# Stillarc 1.0 开发交接

## 当前版本

1.0 是首个正式命名的版本。下文 1.2 至 1.7 为早期内部构建编号，保留历史决策供维护时查阅。构建号继续递增。源码根目录包含 Package.swift，可独立构建。以前的输出目录和临时脚本均不再需要。

- 使用包含 macOS 26 SDK 的 Xcode 或更新版本。运行 `./build.sh`，应用生成在 `.build/local/Stillarc.app`。应用最低支持 macOS 14。
- 外观切换使用 Core Animation 淡化，模板切换采用已交付预览的样式标识驱动 SwiftUI 过渡，侧栏和专注模式使用系统动画。尊重减少动态效果。连续调整参数不触发模板过渡。
- 使用说明、许可和资源均位于 Resources。保留第三方署名，应用为本地临时签名，未公证。

已通过 SwiftPM、独立构建、签名检查、两种构建的 --verify 及独立包 --verify-ui。系统合成后的窗口已实测电影模板切换。cacheDisplay 在使用原生动画时可能遗漏合成层，需以实际窗口复核。未测量帧率。

## 历史维护记录

## 1. 项目背景及最终目标

用户希望有一个自己用的原生 Mac 照片工作室，能把照片做成摄影作品、胶片印样、电影剧照和多图排版。优先组合成熟开源实现，统一导入、实时预览、细调、保存预设和批量导出。用户点名的参考项目为 Framer、Mosaikk、Fotufilm、Encadré。实现中另使用 AfterFrame 的品牌素材。没有要求向外发布、接入云端或制作其他平台的客户端。

## 2. 用户需求及偏好

- 使用中文沟通，界面为简体中文，产品名用英文。用户重视模板丰富、操作顺手、功能容易找到和实际成片效果。
- 重点依次为照片加框与拼图，胶片边框、摄影水印，最近又特别指出电影相框难找。保留单独的「电影」入口和「胶卷」入口。
- 最近的图标要求是极简、高级、艺术抽象、不要渐变，覆盖此前的科技渐变方向。当前方案为米白、黑色弧面和朱红圆点。用户说的是应用图标，无需更换示例照片。
- 用户允许复用成熟开源源码，个人使用。注意素材、商标、代码与胶片数据许可各自独立。新名称 Stillarc 与图标是按用户偏好选出的实现方案，目前没有后续用户确认记录。

## 3. 目录结构与文件用途

### 工作区边界

| 相对位置 | 用途 |
| --- | --- |
| `./` | Stillarc 1.2 源码根。这里维护新功能。 |
| `../Stillarc.app` | 已从最新源码全量构建、通过本机临时签名与 `--verify`/`--verify-ui` 校验的 Apple Silicon 包（已同步安装至 `/Applications/Stillarc.app`）。勿直接改包内文件。 |
| `../样张/` | 15 张交付样图：原有 `01`–`08` 胶卷与水印样图，以及 `09`–`15` 高分辨率电影相框与竖排连幕样图。 |
| `../Framebloom/`、`../Framebloom.app`、`../../work/` | 已按用户确认清理（释放约 806 MB），不再保留旧版实物或历史临时目录。 |

### 源码根

`Package.swift` 声明 Stillarc 可执行目标和本地 MosaikkCore。无独立 xcodeproj。`build.sh` 负责编译、拷贝资源和临时签名。`Info.plist` 定义产品名、标识、版本与最低系统。`README.md` 是开发概览。`HANDOFF.md` 记录交接状态，`AGENTS.md` 记录长期协作规则。

### Sources 目录下全部 27 个 Swift 文件

| 文件 | 职责 |
| --- | --- |
| App.swift | StillarcApp 入口、主窗口、菜单、快捷键、导出面板、资源路径、验证开关。 |
| Studio.swift | Studio 状态、历史记录、节流预览、导入、选片、机型绑定、预设迁移、Output 导出和重名处理。 |
| Models.swift | Style、Session、Photo、Placement、Preset 和枚举，照片读取、缩略图与缓存。 |
| Project.swift | 引用式 JSON 工程、范围校验、资源检查、新旧扩展名与打开保存。 |
| Library.swift | 左侧分类、搜索、缩略图卡片、收藏、布局和预设列表。 |
| Inspector.swift | 右侧各调整页、画布比例、调色和普通题注。 |
| CanvasView.swift | 中央预览、原图对比、选择与排序、拖动裁切、捏合和水印拖动。 |
| Geometry.swift | Board 基础画布、网格、自由布局、智能布局及内层几何。 |
| Catalog.swift | 胶片索引和 LUT、套装、Mosaikk 模板转接、预览与贴纸。 |
| Render.swift | Render.paint 合成入口、Core Image 调色、色彩空间、裁切、叠层、题注与 LUT 校验缓存。 |
| Cinema.swift | 电影模板和银幕画幅、单图与竖排连幕几何、字幕、片头海报、取景叠层。 |
| MoviePanels.swift | 电影分类、预览、模板应用、共用及逐张字幕编辑。 |
| Film.swift | Gauge、Roll、Strip、EdgeRecord、FilmCut、FilmTile。Board.make 在电影、胶卷和普通框间分派，再添加画外水印。 |
| FilmGeometry.swift | 从 Fotufilm 提取的画幅尺寸、边码、点阵、DX 和齿孔计算。 |
| FilmPaint.swift | Ink 文字与几何绘制、片基、齿孔、印字、毛边、灰尘和划痕。 |
| EdgeLibrary.swift | 按实际片边规格筛选、缩略图、选择片边并可选同步色调。 |
| StudioPanels.swift | 胶卷和水印模板、控制面板、图片 Logo 导入及绑定。 |
| Watermark.swift | Metadata 解析、变量展开、BadgeKind、铭牌和画内水印绘制。 |
| BrandMarks.swift | 本地标志注册表、机型匹配、手动覆盖和图像缓存。 |
| ExportInfo.swift | 选择性复制相机与曝光 EXIF 的编码路径，默认走普通编码。 |
| Finishing.swift | 12 种附加效果以及混合、高光、阴影、锐度等调整。 |
| ColorExtractor.swift | Framer 主色提取，用于取色边框和水印。 |
| CubeFileParser.swift | Framer 三维 .cube 文件解析。 |
| ExifData.swift | Framer 题注变量解析，Stillarc 在 Metadata.resolve 中扩展。 |
| Slit.swift | Fotufilm 漏光狭缝照度计算。 |
| Verify.swift | 离线验证总入口、电影模板与工程往返、多格式导出、拼图和 LUT 回归。 |
| VerifyPlus.swift | 胶片、边码、水印、品牌、效果、合成 EXIF 读写及隐私验证。 |

### Resources、Tools 和 Vendor

- `Resources/demo0.png` 至 `demo2.png` 是本地示例照片。`AppIcon.icns` 用于系统图标，`Brand.png` 保留用于水印回归测试，工具栏已移除品牌图标，`使用说明.txt` 由帮助菜单打开。
- `Stocks/catalog.json` 和 49 个同 ID 的 .rgba 文件保存胶片索引及 17³ 浮点 RGBA 表，每份 78,608 字节。`Edges.json` 保存印字及缺口相关数据。`Marks/logos.json` 和 39 个 PNG 用于品牌匹配。
- `Resources/Licenses/Credits.txt` 给出来源。另有 Apache-2.0、两份 MIT、CC BY-SA 4.0、Mosaikk 和 Fotufilm NOTICE、FILM-PROFILES 的 JSON 和文本以及 AfterFrame-TRADEMARKS.md。保留上游版权及历史版本记录。
- `Tools/StillarcIcon.swift` 是图标纯色路径母版。`Tools/icon.sh` 调用 Swift、iconutil，生成 `Tools/Stillarc.png`、ICNS 和 Brand.png。`Tools/Marks.swift` 将上游 frame-logos 中 SVG 转为本地 PNG，注册表需另外同步。
- `Tools/stocks.py` 接收 Fotufilm 的 Stocks 目录，生成调色表。`Tools/edges.py` 接收 Fotufilm 仓库根，同时覆盖 Edges.json 和 FilmGeometry.swift。后者按原文件固定行区间提取，升级上游前先检查。正常编译不运行这些生成器。
- `Vendor/MosaikkCore/` 有 14 份上游 Swift 文件。AutoLayout 与 Layout 负责自动布局和几何，Basics 为基础类型，Collage 与 Items 为数据模型，DocumentFile 为上游工程格式，Editing 为编辑操作，Filters 与 Images 为滤镜、图像 I/O 和主体定位，Painter 与 Rendering 为上游绘制导出，Shapes、Templates、TextLayout 分别为形状贴纸、模板和文字布局。Stillarc 自己的工程和最终合成入口见 Project.swift 与 Render.swift。

## 4. 已完成的工作与验证证据

- 1.0 建立原生中文编辑器。12 种基础框、20 套组合预设、234 条拼图模板目录、109 个贴纸、49 个胶片配置、LUT、机型绑定、收藏、工程、撤销重做、批处理和九宫格。模板按照片数量与可用规格筛选，234 是目录总量。
- 1.1 增加 27 种胶片及相纸边框、73 组真实配置派生的印字、模拟 DX 和齿孔、横竖连卷、接触印样、暗房效果、32 种摄影水印、34 个品牌的 39 个标志版本、可选 EXIF 导出。
- 1.2 更名为 Stillarc，包标识 `studio.stillarc.editor`，构建号 3。应用、窗口、导出后缀、新工程扩展名、菜单和图标资源均已更新。新建 .stillarc，打开兼容 .framebloom。
- 左侧「电影」分为银幕、海报、取景。15 款依次为双语字幕、港片黄字、影院黑边、超宽银幕、经典宽银幕、欧洲宽银幕、学院画幅、高清剧照、章节片头、片尾落款、电影海报、影展画册、导演监视器、复古 DV、场记板。10 种画幅选项含原图。支持竖排连幕、逐张台词和摄影水印叠加。
- 已通过 SwiftPM 调试构建、独立 .app 优化构建、签名校验和两种构建的 `--verify`。交接时再次核对了 app 与源码的 Info.plist、Resources 一致，Vendor 与本地 MosaikkCore 检出一致。查看过双语、海报、影展、取景等实际渲染结果。EXIF 回读使用合成测试数据。
- 1.1 做过界面检查。1.2 已完成 Git 基线初始化、SwiftPM 文档排除、Finder 文档类型注册、隔离偏好与旧版 `.framebloom` 迁移回归测试、非连幕字幕一致性修复、Apple macOS HIG 界面规范化改造，并通过了全新目录构建的 `--verify`（含 P1 字幕/连幕/批量导出及设备照片 EXIF/旋转/无 EXIF/品牌覆盖/长中文/左右竖栏/自定义 Logo 矩阵）与 `--verify-ui`（7 张 `2680×1620` Retina 窗口截图）。已全量重建并更新 `../Stillarc.app`，核对 `AppIcon.icns` 全部 10 个尺寸，并在保留原有 `01`–`08` 样图基础上向 `../样张/` 生成 `09`–`15` 共 7 张高分辨率电影交付样片。

## 5. 尚未完成的工作

1. 在真实日常照片集上做手工体验验收（含不同厂商 EXIF、超长连幕与日常导出），收集用户对新 HIG 界面、名称和图标的主观反馈。
2. 同目录回退、手动选择文件夹及 30 图示例预览回归已实现。仍需用独立大图复核缓存压力、跨机重定位与高分辨率导出。
3. 四个参考产品没有逐项实现对照表。Fotufilm 完整光谱、冲洗和扫描流程、原始 HDR 保真、独立 RAW 显影等均未实现。没有确认这些是下一个迭代的必做项。

## 6. 已确认的重要决策及原因

| 决策与来源 | 原因及实现 |
| --- | --- |
| 用户要求原生 Mac、个人使用、成熟源码复用 | SwiftUI 和 AppKit 负责界面，Core Image、Core Graphics、Core Text、ImageIO、Vision 本地处理。无需服务器、账户或网络。 |
| 用户需要更丰富的摄影边框与水印 | 用真实片边配置与共享画布组合。电影和胶卷会互换主框，摄影水印、调色、贴纸可继续叠加。 |
| 用户找不到电影相框 | 电影升级为独立页并默认展示双语字幕。电影画幅控制照片区域，画布比例控制外围，画外水印还会扩展成品尺寸。 |
| 保留工程和偏好兼容性 | 工程 schema 仍为 1，Cinema 与每张照片的台词字段为可选项。新包首次正常启动尝试复制旧偏好域 studio.framebloom.editor 中的 stars、savedStyles，已有新值优先。验证模式跳过迁移。 |
| 预览和导出共享几何 | Studio.change 管理历史，Board.make 计算左上原点布局，Render.paint 转换为 Core Graphics 坐标。预览与输出分辨率不同，布局应一致。 |
| 隐私与可逆编辑 | 工程保存源文件路径及参数，不改写原片。输出默认移除元数据，显式选择时只复制限定拍摄字段。 |

上游来源按本机检出与 Credits 对照。Mosaikk `2c784733` 使用 Apache-2.0，Framer `596b088c` 使用 MIT，Fotufilm `a3ab6107` 的代码和派生胶片数据分别按 Apache-2.0 与 CC BY-SA 4.0 记录。AfterFrame `094674d7` 提供标志表和素材，保留 MIT 与单独商标说明。未确认 Encadré 可直接复用的许可，相关交互独立实现。完整地址和修订号见 Credits。

## 7. 曾经遇到的问题及解决方法

- 旧版「相框 → 宽银幕」与「胶卷 → 电影胶片」混在不同位置。新增电影页并保留旧枚举，避免旧档解码失败。
- 白色双语字幕盖住示例照片中的汽车。默认移到下黑边，港片黄字留在画面内。下边框过窄时自动移回画内。用户照片上的双语文字需自行填写，示例台词不会自动带入。
- DX 条纹压入齿孔。FilmPaint 先绘印字、后绘齿孔，并将 DX 纵向压到原来的 0.85。修改几何时同时检查横竖方向和跨幅。
- 品牌数曾口头估为 35，最终解码并逐图检查为 34 个品牌、39 款标志。以注册表与 VerifyPlus 为准。
- 图标最早使用蓝紫渐变。当前按新偏好以路径重绘，分别生成不同像素尺寸，小尺寸扩大留白。仅替换工具栏 PNG 不会同步更改 Finder 图标。
- 上次打包外层 zsh 用只读变量 `status` 接收退出码，出现误报。改用 `rc` 或直接运行 bash 脚本，并独立检查日志结尾与签名。
- SwiftPM 和独立包的资源位置不同。保留 `#if SWIFT_PACKAGE` 下的 Bundle.module 与独立包的 Bundle.main 分支，避免调试正常而打包缺图。

## 8. 当前存在的问题和潜在风险

- **迁移**　首次正常启动即写入 `didMigrateV1`，即使旧域为空；后续导入旧偏好不会自动重试。不要清空真实用户偏好做测试。`Info.plist` 已注册 `.stillarc`（Editor/Owner）与 `.framebloom`（Viewer/Alternate）文档类型，支持 Finder 双击与拖入打开，保存旧版工程时默认另存为 `.stillarc` 不覆盖原档。
- **资源依赖**　工程引用原图、PNG 边框、Logo 和 LUT 的绝对路径。缺失时先按原名查工程目录，再由用户多选素材文件夹。只查第一层，首个同名文件优先，不能识别改名或同名异图。取消或解析失败不替换当前会话。保存后才会持久化新路径，工程版本仍为 1。工程本身可能暴露本机路径，不要把用户工程放进公开仓库。
- **字幕**　`Cinema.content(_:_:allowIndividual:)` 已在非连幕多图拼图时禁用独立台词覆写，保证界面与成片一致使用共用台词；切回单张或竖排连幕时首张专属台词仍完整保留。监视器时间码和 REC 为静态装饰。双语功能无自动翻译。
- **画面与性能**　渲染输出为 8 位 sRGB。单图自动长边上限 9000 px，拼图自动 4096 px，画布约束为 8300 万像素，拼图最多 30 张。长连幕中每格清晰度会下降。大图、极端纵横比、连续调参和中文长字幕需补实测。
- **元数据**　画面中的署名、日期和机型依然可见。手填水印只更改可见文字。保留拍摄数据只对单张模式的非示例 JPEG、HEIC 生效，含逐张批量。未验证所有厂商元数据变体。
- **构建与交付**　独立包为本机架构及 ad hoc 签名，未公证。`build.sh` 增量缓存本地静态库，资源拷贝不会清除失效旧文件。换架构、删源文件或资源改名时使用新的构建目录。源码目录现已初始化本地 Git 基线（未配置远端）。
- **文档与包目标**　`Package.swift` 已排除 `AGENTS.md` 和 `HANDOFF.md`，`swift build` 零 unhandled 警告；`Credits.txt` 已增补 `Stillarc 1.2` 沿革说明并完整保留早期署名和全部第三方许可。

## 9. 运行环境、依赖及启动方法

本机检查结果为 macOS 27.3.1、arm64、Xcode 27.3、Apple Swift 6.4.4。最低目标 macOS 14，SwiftPM 工具版本 5.10。build.sh 用 Swift 5 语言模式及当前 CPU 架构。现有 Apple Silicon 包已验证，未在 Intel 或最低系统实机上验证。

仅需 macOS 与可用的 Xcode 工具链。MosaikkCore 随源码提供，无远端 SwiftPM 依赖。Python 3 只用于可选资源再生成。常规开发不依赖 work 内任何脚本、第三方检出或密钥。

**在 Stillarc 源码根运行以下命令。** 先核对当前目录和工具链。若从 mac 工作区打开，先执行 `cd outputs/Stillarc`。

```sh
pwd
ls Package.swift Info.plist build.sh
xcode-select -p
xcrun swift --version
codesign --verify --deep --strict --verbose=2 ../Stillarc.app
```

用现有包检查窗口。正常启动可能触发首次偏好迁移，若要复现首次迁移，先准备隔离的 macOS 测试用户。

```sh
open ../Stillarc.app
```

用 Xcode 打开 `Package.swift` 选择 Stillarc 目标调试。也可使用命令行。调试目标与打包 app 的偏好域可能不同，迁移验收以独立 .app 为准。

```sh
swift build
swift run Stillarc
```

以下流程在新临时目录中编译、验签、生成测试输出，不覆盖现有应用。构建脚本默认输出到 `.build/local/Stillarc.app`，本例用两个环境变量重定向。没有独立 XCTest 目标，主要测试入口是 `--verify`，务必传入一个新的输出目录。

```sh
set -e
scratch="$(mktemp -d)"
app="$scratch/Stillarc.app"
BUILD_DIR="$scratch/build" APP_PATH="$app" ./build.sh
codesign --verify --deep --strict --verbose=2 "$app"
"$app/Contents/MacOS/Stillarc" --verify "$scratch/check" > "$scratch/verify.log" 2>&1
cat "$scratch/verify.log"
ls "$scratch/check"/Movie-*.jpg
```

成功判据是退出码 0，日志出现 `Verified 15 cinema templates`、`Edgemarks 73`、`Brand artwork 34 39`、`Verified 27 film formats, 32 watermarks, 12 effects`、`Catalogs 234 109 49 20` 和末行 `Verified project round trip`。失败优先查看临时日志和对应断言。验证会写入合成照片、测试 LUT 和样张，不要指向真实相册。

## 10. 后续任务清单及优先级

下表是交接建议。用户当前要求完成文档，以下开发项尚未获得排期。

| 优先级 | 任务 | 状态 / 完成条件 |
| --- | --- | --- |
| P0 | 建立可重现基线，验收 Stillarc 新界面 | **已完成**：已建立本地 Git 基线（commit `2de7066`）、消除 SwiftPM 警告、完成 Apple HIG 界面重构并通过 `--verify` 与 `--verify-ui`（深浅双外观及电影三分组、连幕、胶卷、水印截图核验）。未覆盖 `../Stillarc.app`。 |
| P0 | 验证旧工程与收藏预设迁移 | **已完成**：已注册 `.stillarc` / `.framebloom` 文档类型与拖入/双击打开；`verifyMigration` 在隔离 `UserDefaults` 域验证了首次迁移、二次启动防重、已有新值保护、真实非示例 JPEG 的旧版 `.framebloom` 读取与另存 `.stillarc`、缺失原图报错及非连幕字幕一致性。 |
| P1 | 验收单独字幕、切换模板与连幕 | **已完成**：`verifySubtitleWorkflows` 已验证跨分组模板切换保留规则、清空专属台词不回退示例文案、关闭专属台词恢复共用文案、真实图不混入示例台词、以及单张批量导出 `{{index}}` 与专属台词一致性。 |
| P1 | 用真实设备照片检查 EXIF、水印和构图 | **已完成**：`verifyDevicePhotoCases` 已验证 Orientation=6 竖拍旋转 JPEG、默认移除 vs 显式保留 EXIF 对照、无 EXIF 纯净 PNG、手动品牌标志覆盖、透明自定义 PNG Logo、超长中英台词及左右竖栏构图。`ExportInfo.swift` 已加固避免写入空 TIFF/EXIF 字典。 |
| P1 | 完成交付检查 | **已完成**：`Package.swift` 排除项与 `Credits.txt` 版本说明已更新，`../Stillarc.app` 已全量重建并验签，10 尺寸 `AppIcon.icns` 核对清晰，`../样张/` 已新增 `09`–`15` 电影交付样片（保留 `01`–`08` 不变）。 |
| P2 | 改进工程可移植性与性能 | 已完成路径重定位及 30 图预览回归，未打包原片。另见第 12 节。 |
| P2 | 对照上游功能差距 | 按用户使用频率整理未覆盖模板、许可证和实现成本。全光谱、HDR、RAW 或公网发布需另外确认范围。 |

## 11. 下一步建议执行的具体操作

1. 在 Antigravity 用 Open Folder 打开 `outputs/Stillarc`。确认根下是 `Package.swift`、`Sources/Cinema.swift` 和 `Info.plist`，确认 CFBundleName 为 Stillarc。没有版本库时先在独立位置保存基线副本，避免误改历史版本。
2. 先只读检查签名和上次日志，再按第 9 节在临时目录跑验证。重点看 `Movie-双语字幕.jpg`、`Movie-电影海报.jpg`、`Movie-导演监视器.jpg` 和 `Movie-竖排连幕.jpg`。检查文字是否出界、齿孔和条码是否重叠。
3. 用独立 app 做交互验收。确认初始页为电影双语字幕，切换「海报 → 影展画册」「取景 → 导演监视器」，再回到「银幕 → 双语字幕」。改画幅、黑边和字幕位置，确认预览与导出一致。
4. 用内置三张示例选「竖排连幕」，选第二张，开启单独编辑并写两行。换序、撤销、重做后另存临时 .stillarc，重开并导出。再测试第一张有独立台词时切回普通拼图的行为。
5. 在隔离环境以测试资料验证旧版兼容。不要用真实用户的原工程做覆盖保存。记录每个异常的模板名、输入尺寸、设置、是否可复现和输出差异。拿到后续开发指令后，先处理能复现的 P0/P1，再扩展功能。

## 12. Stillarc 1.2 本轮源码验收

- 经宿主侧独立复核（`swift build`、独立 `.app` 构建、严格 `codesign`、`plutil -lint`、`--verify` 与 `--verify-ui` 均零错误零警告通过），已更新 `../Stillarc.app` 并刷新 `../样张/09`–`15`（原有 `01`–`08` 经 SHA-256 校验未变）。工程打开、清空和载入示例时同步管理保存目的地，跨工作区撤销与重做恢复对应的工程名；普通参数撤销仍保留当前保存位置。
- SwiftPM 与独立构建、临时签名校验、plist 检查和两种构建的离线回归均通过。独立包运行测试时使用临时副本与独立包标识隔离偏好。已查看深浅外观窗口及港片黄字海滩样张。需手动复核文件夹多选与取消、键盘焦点和双击与触控板手势。
- 30 个独立照片 ID 循环使用三张示例图，每种布局开始前清空测试进程的照片缓存。一次优化构建测得 1600 px 网格约 523 ms、接触印样约 9.8 ms、竖排连幕约 1.9 ms。渲染后分别有 22、0、0 张照片保留在高清缓存中。缓存存量不代表解码次数。按裁切和缩放计算的需求超过 360 px 时仍会请求高清预览。未测真实 30 张独立大图的峰值内存。

## 13. 工具栏与交互预览更新

- 隐藏窗口标题，工程名移至画布顶部。单张和拼图使用胶囊选中态，macOS 26 起使用系统外层背景。macOS 14/15 的胶囊底色需在对应系统实机复核。
- 预览同时只渲染一帧，等待区只保留最新请求，已完成的帧按序交付。手势期间复用非自由布局几何及预计导出尺寸，以 1120 px 合成，结束后恢复 1600 px。预览调色缓存成本上限为 160 MB，导出绕过该缓存。外部 LUT 缓存也按文件修改时间更新。
- 验证入口增加调色命中、对比度像素差异、反相黑白判断、同路径 LUT 更新和 30 步三图拖动。耗时从静止预览预热后开始计算，不含事件分发与屏幕刷新。窗口验证另检查交互帧和静止帧送达。当前样图颗粒 15 与 0 使用不同缓存项，但像素相同，保留原有调色及导出算法，后续可单独复核颗粒合成。

## 14. Stillarc 1.3 编辑体验

- 变更基线为源码根的 Git 提交 2f88c4e。旧 Framebloom 和上游检出已清理，work 可重新创建，仅作构建与测试暂存。构建直接使用本地 Vendor 和 Resources。
- 新增 QuickFind.swift。240 个内置搜索结果包括电影、胶卷、水印、基础框、胶片色调、滤镜、组合套装和片边。个人预设另计。搜索入口与分类入口共用套装和片边应用方法。新增画布样式快捷入口、专注预览和应用内照片拖放。Studio.reorder 保留 Photo 身份并走撤销历史。
- 30 张以内的导入和工程读取改为 480 px 缩略图，超过 30 张保持 360 px。按照实际需求选择缩略图、720、1080 或 2000 px 的预览。小批量的常驻缩略图内存有所增加。TileCache 成本限制 32 MB，导出不使用。对比原图后台解码，滑块拖动使用交互预览，结束恢复 1600 px。
- 颗粒曾因透明噪声相加无变化。改为中性灰叠加并保留原图 alpha，Verify.swift 断言 15 与 0 有像素差异。旧档参数保持原值，非零颗粒的输出会改变。
- 同机旧包和优化包用 30 个独立 ID 循环三张已导入的示例图，1600 px 网格预览一次约从 524 ms 到 7.6 ms。该项不含导入、事件、布局刷新与显示。接触印样、连幕和已缓存的拖动未见同等收益。实际大图的峰值内存、跨系统交互、输入法方向键和触控板拖放仍需手测。
- 本次独立交付位置为 ../Stillarc-1.3/Stillarc.app，原 ../Stillarc.app 为 1.2。两版共用偏好域，测试继续使用独立 suite。1.3 已通过 swift build、独立构建、严格签名、两种构建的 --verify 和独立包 --verify-ui。窗口验证覆盖搜索面板、专注模式、换序逻辑及交互帧交付，未模拟真实拖动与输入法。

## 15. Stillarc 1.4 外观与设置

- 独立交付于 ../Stillarc-1.4/Stillarc.app。保留 1.3。Preferences.swift 通过注入的 UserDefaults 保存启动、外观、拖动预览和导出默认值。保留元数据等选项不持久化。设置窗口使用 Settings 场景，入口为 ⌘, 和工具栏齿轮。
- 外观改用独立观察对象与 NSApp.appearance，避免同时更新 Studio 与窗口 preferredColorScheme。跟随系统时清空应用外观覆盖。内置色彩表按 ID 缓存，适用于只读包资源。
- SwiftPM 与独立包均通过 --verify，独立包通过临时签名严格检查与 --verify-ui。隔离偏好域验证设置窗口、切换三种外观时预览对象保持一致、读取已存设置、800 px 交互帧。未量化切换帧率，未模拟系统定时更换外观或实际键盘按键。

## 16. Stillarc 1.5 原生界面

- 工具栏使用 SwiftUI 分段选择器连接 Studio.mode，保留快捷键及拼图上限。macOS 26 起使用 ToolbarSpacer 分组。保留原生设置窗口与左侧齿轮。
- 素材库和检查器共用 Library.swift 的 PanelButton。系统强调色只影响界面。分类选中状态使用字重、描边与辅助功能标记。检查器通过绑定量化滑块数值，避免原生步进滑块在狭窄空间绘制密集刻度。
- --verify-ui 增加 UI-11-Compact.png，检查 1080 × 640 拼图和双侧面板。未在 macOS 14 真机、VoiceOver 或增强对比度下手测。
- 交付于 ../Stillarc-1.5/Stillarc.app。SwiftPM、独立构建、签名检查、两种构建的 --verify 和独立包 --verify-ui 通过。cacheDisplay 截图可能在分段控件选中位置留下透明区域。已通过实际系统窗口确认文字显示正常，并核对辅助功能树。

## 17. Stillarc 1.6 原生液态玻璃与预览切换

- 顶部编辑模式使用固有尺寸的图标分段控件。画布操作组使用系统 GlassEffectContainer 与 glassEffect，按 macOS 26 做可用性判断。选中分类在增强对比度或减少透明度时使用描边。构建完整新界面需要包含相应 API 的 SDK，最低运行系统仍是 macOS 14。
- Studio 将对应的 Board 与预览图片一同交付，避免先改变旧图比例。普通切换丢弃过时的交付，拖动期间仍允许中间帧。仅在相同照片、位置与元数据下复用完整预览，最多 6 份、像素缓冲合计不超过 48 MiB。外部 LUT、叠加素材、自定义标志和交互帧绕过成片缓存。导出继续按原片渲染。
- 外观在主队列应用前检查最终选择。--verify-ui 增加模板切换中的画幅一致性、同步缓存命中、连续切换回退与快速外观切换检查。不得将程序化连续切换测试当成帧率测量。
- 交付于 ../Stillarc-1.6/Stillarc.app。已通过 SwiftPM 和独立构建、两种构建的 --verify、严格签名校验与独立包 --verify-ui。另已查看系统合成的深色窗口和辅助功能树，确认图标及液态玻璃显示。旧系统回退效果未实机验证。

## 18. Stillarc 1.7 工作区与文案清理

- 未载入照片时使用 EmptyWorkspace。照片导入后恢复编辑布局，清空后支持撤销。保留必要的操作提示和安全说明，删除格式列表、介绍性段落、重复标签和旧产品名称。
- 访达显示名、使用说明与 Credits.txt 使用 Stillarc。保留旧档扩展名识别、类型标识、偏好迁移、回归测试和第三方授权。未改动滤镜数据、调色参数或导出逻辑。
- 已交付 ../Stillarc-1.7/Stillarc.app。SwiftPM 与独立构建、签名校验、两种构建的 --verify 和独立包 --verify-ui 通过。已核对空白页、撤销恢复及设置窗口。
