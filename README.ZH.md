# TrafficReport

[English](README.md) | [中文](README.ZH.md)

一个 macOS 14+ 的应用，用来展示 **agent 写的网站流量报告**。你让 coding agent 去看某个站点的流量数据，
它聚合后把报告写成一个 [json-render](https://github.com/vercel-labs/json-render) spec 推送过来，
应用用 SwiftUI 原生渲染——没有网页视图、没有 HTML，文档里的任何内容都不会被执行——
所有报告并排保存，随时可以回看。

只用了 SwiftUI + SwiftPM（没有 Xcode 工程），基于
[swiftui-starter](https://github.com/pangzi-club/swiftui-starter) 模板：
一个装着全部代码的 library target 加一个很薄的 `@main` 可执行 target，所以 Xcode Previews 开箱即用。

## 工作方式

1. agent 用它自己的工具（分析 API、日志、导出文件）看流量并聚合。
2. 它写报告：一个 Heading 给结论、一段 Text 摘要、一排 Metric 数字、图表、列表，
   需要行动的地方放一个 Alert——结构跟着数据走，而不是固定仪表盘。
3. `trafficreportctl push "Weekly traffic" report.json --site example.com`
   把报告发给正在运行的应用。回复里会列出问题（未知组件、缺失子元素）；agent 修好再推一次就原地替换。
4. 你在窗口里看；报告里的开关、筛选跑在本地状态上，不会回到 agent。多份报告并排放着，一个问题一份。

报告也可以**流式**生成：agent 先推 JSONL 补丁流的前几行，边产出边 `append`，最后 `finish`——
你能看着报告一个元素一个元素地长出来。

## 功能

- **报告库**：侧边栏按时间列出报告，带站点和时间；右键移除，或者把报告文件拖进去。侧边栏用原生半透明材质，延伸到透明标题栏下面。
- **原生渲染**：spec 用 json-render 的原生目录渲染（Card、Stack、Row、Column、Grid、Heading、Text、Metric、Badge、Alert、List、ListItem、Progress、BarChart、LineChart、Image、Button、Switch、Separator）。流式到达的新元素会淡入。
- **本地状态**：`$bindState` 开关、`visible` 条件、对 state 数组的 `repeat` 都能在报告里用。
- **校验**：每次推送都跑结构检查和组件词汇表；标题栏显示问题数，点开能看每条问题对应的元素。
- **Agent CLI + 内置 skill**：同一个二进制就是 `trafficreportctl`——catalog、push、append、finish、list、snapshot、export、preview、open、remove、theme、show——通过本地 Unix socket 驱动正在运行的应用。`traffic-report` skill 随包附带，在「设置 › Agent」里一键装到 `~/.agents/skills`，内容只是让 agent 去跑 `trafficreportctl skill`，而那份指南由命令表和词汇表生成。
- **持久化**：每份报告是 `Application Support/TrafficReport/Reports` 下的一个 JSON 文件；窗口位置由系统恢复。
- **设置窗口**：左侧分类栏（通用 / Agent）——主题和语言选择，以及内置 skill 的一键安装 / 移除。
- **本地化**：英文和简体中文，默认跟随系统，可在设置里覆盖（重启生效）。
- **诊断**：结构化的统一日志，同时镜像到滚动文件日志。
- 自动适配浅色和深色外观。

## 运行

快速开发迭代：

```bash
swift run
```

注意 `swift run` 跑的是裸二进制，Launch Services 把它当作后台进程——没有 Dock 图标，也没有自己的菜单栏。

跑测试（Swift Testing）：

```bash
swift test    # 或者：make test
```

`Makefile` 里还有一组 npm-scripts 风格的快捷命令：`make dev`（调试运行）、`make test`、
`make check-l10n`（检查本地化键一致）、`make app`（打包通用 bundle）、`make install`
（打包后替换 /Applications 里的副本）、`make launch`（打包并打开开发版）、`make mas`（App Store 包）、
`make build`、`make rename`（模板重命名）、`make template-diff`（查看模板差异）、`make clean`。
`make help` 列出全部。`.vscode/launch.json` 给 VS Code 的 Swift 扩展提供 Debug / Release 启动项。

### 命令行（`trafficreportctl`）

这个二进制同时是给 agent 用的 CLI。.app 启动时会把自身链接为 `~/.local/bin/trafficreportctl`（如果 `~/.local/bin` 存在）。
内置的 **traffic-report** skill 由用户在「设置 › Agent」里安装，装到 `~/.agents/skills`——
跨 agent 的 skills 目录，能读它的 coding agent（Cindy、Codex、Claude Code）都会自动识别；
链接跟着 app 走，升级 app 即升级 skill。启动时不写任何东西，同一张卡片也能移除。
skill 只是一层薄壳：它让 agent 运行 `trafficreportctl skill` 并照做，那份指南由命令表生成，永远和已安装版本一致。
用的时候在对话里输入 `/traffic-report 分析 example.com 上周的流量并推送一份报告`
（Codex 写 `$traffic-report`）——设置卡片里就有这个例子。

```bash
trafficreportctl skill                     # agent 指南：工作流、词汇表、格式、退出码
trafficreportctl catalog                   # 报告可以用的组件和 props（--json）
trafficreportctl push "Weekly traffic" report.json --site example.com
trafficreportctl push "Weekly traffic" fixed.json --report <id>   # 原地替换
trafficreportctl push "Deep-dive" stream.jsonl                   # JSONL 补丁流，保持打开
trafficreportctl append <id> chunk.jsonl    # 继续推流；新元素立刻出现
trafficreportctl finish <id>                # 结束推流并拿到问题列表
trafficreportctl list                       # id<TAB>标题<TAB>站点<TAB>格式<TAB>状态
trafficreportctl snapshot                   # 选中的报告、主题、语言、全部报告（--json）
trafficreportctl export <id>                 # 把文档作为一个 spec JSON 打出来，回读你推过的内容（--json）
trafficreportctl preview <id>                # 离屏渲染成 PNG 并打印路径，用来检查排版
trafficreportctl open <id>                  # 在应用里选中它，但不抢焦点
trafficreportctl remove <id>
trafficreportctl theme dark                 # system | light | dark
trafficreportctl show                       # 把主窗口调到最前
trafficreportctl doctor                     # socket、监听状态和链接情况
```

报告用 id 或唯一标题来指代。`push` 的文档可以来自文件、`-` 或管道 stdin。
除 `help`、`skill`、`version`、`doctor` 外，每条命令都通过 `~/Library/Application Support/TrafficReport/` 下
0600 权限的 Unix socket 和正在运行的应用通信——同一个用户就是全部的信任边界，不需要密钥或握手。
工作由应用自己的 store 完成，侧边栏和设置始终是唯一数据源。没有监听时，命令会在后台启动应用并等待。
传输、JSON-RPC 2.0 线协议、`trafficreportctl` 的骨架和 skill 链接来自
[`MSP`](https://github.com/pangzi-club/msp) 包；应用只声明方法、请求处理器和命令表。
`--json` 打印结构化回复。退出码：0 成功 · 1 输入错误或操作失败 · 2 应用不可达 · 3 被应用拒绝 · 64 用法错误。
应用自己的拒绝原因有 `unknown-report`、`ambiguous-report`、`invalid-document`、`wrong-format`，每个都在 stderr 上带一行人话。

## 报告格式

报告就是一个 json-render spec——`{ "root", "elements", "state" }`——或者同一份文档的 JSONL 补丁流
（RFC 6902，每行一个）。skill 里的 `references/report-format.md` 讲了结构、表达式
（`$state`、`$item`、`$bindState`、`$cond`、`$template`），并附一份完整示例；
`trafficreportctl catalog` 从正在运行的应用里打印词汇表。应用接受最大 4 MB（socket 单行上限）的文档，
但报告应该远小于此：先聚合再写。

## 验证界面

单元测试覆盖文档编译、store、词汇表、请求处理器、命令表和 socket。
窗口位置恢复、设置窗口、焦点环、空状态、深色模式和本地化只在打包后的 app 里存在——
始终在 `make app` 的产物上验证，而不是裸的 `swift run`。`docs/ui-testing.md` 是 AX + `screencapture` + CGEvent 的操作手册。

## 诊断

`Log` 写统一日志（subsystem = bundle ID），并把每一行镜像到 `~/Library/Logs/<display name>/app.log`，
启动时超过 2 MB 就滚动到 `app.log.1`。App Store 版本在沙箱容器里用同样的路径
（`~/Library/Containers/<bundleID>/Data/Library/Logs/...`）。`Log.bootstrap()` 在第一个窗口出现前记录 bundle、沙箱和日志路径。实时查看：

```sh
/usr/bin/log stream --predicate 'subsystem == "<bundleID>"' --level debug
```

## Xcode Previews

用 Xcode 打开 `Package.swift`（它会合成 scheme；`.swiftpm/` 已被 gitignore）。包有两个 target：
**TrafficReport** library 装着全部视图、模型和 store，**TrafficReportApp** 可执行 target 只放 `@main`。
Previews 需要 library product——命令行工具 target 驱动不了画布——所以视图（每个文件末尾有 `#Preview`）
对着 library scheme 预览。可执行 target 用到的类型必须是 `public`。需要报告的预览用 `PreviewFixtures`，
它在临时目录下建一个带示例报告的 store。

## 当作模板使用

想从这个仓库起一个新 app，一条命令改名：

```bash
./Scripts/rename.sh MyApp com.you.MyApp
```

它会改 `Package.swift` 里的包名和 target 名，移动 `Sources/` 和 `Tests/`（可执行 target 变成 `MyAppApp`），
重命名 `@main` 结构体，更新 `AppInfo.swift` 里的身份（不传 bundle ID 时默认 `com.example.<NewName>`；
CLI 命令变成 `<newlower>ctl`，skill 名变成 kebab-case，`AgentSkill/` 目录跟着改名）、README、`AGENTS.md` 和 `docs/`。
最后列出仍含旧名字的文件。`TEMPLATE.md` 记录模板版本和跟随上游的文件；fork 后用
`make template-diff SOURCE=/path/to/swiftui-starter` 看差异。

## 打包成 .app

要获得完整体验（Dock 图标、菜单栏、Cmd+Tab、Finder 里双击打开），打一个通用 bundle：

```bash
make app                    # build/TrafficReport.app (arm64 + x86_64)
make launch                 # build/TrafficReport-Dev-<host arch>.app，并打开
make install                # 通用构建，然后替换 /Applications/TrafficReport.app
```

`make-app.sh` 按要求的架构构建 release bundle：默认 `make app` 把 arm64 和 x86_64 lipo 合并成一个通用的
`build/<Display Name>.app`。用 `ARCHS` 覆盖，比如 `ARCHS=arm64 make app` 只出宿主架构。
每个 bundle 带生成的应用图标（`Scripts/make-icon.swift` 程序化绘制）、由 `AppInfo.swift` 和
`Package.swift` 写出的 Info.plist，以及隐私清单副本。`make app` 用 `Scripts/App.entitlements` 签名，
钥匙串里有 Developer ID 证书就用它（否则 ad-hoc）；`SIGN_IDENTITY` 可覆盖。本地和 Developer ID 构建**默认不加沙箱**——
需要时往那个文件里加 entitlements。

App Store 构建是沙箱的：沙箱会把 Application Support、UserDefaults 和缓存移到 `~/Library/Containers/<bundleID>/Data`，
所以 `swift run` 或 `make app` 期间保存的报告和设置不会带到 App Store 版本。生成的 `Info.plist` 里声明了
`CFBundleLocalizations`，系统 AppKit 菜单会跟随应用内语言。

`make launch` 构建一个单独的开发身份：bundle ID 加 `.dev` 后缀，显示名加 `-Dev` 后缀，
重建开发版不会影响正式版的权限。

### App Store

```bash
make mas                    # build/TrafficReport-0.1-1.pkg
```

`make mas` 用 Apple Distribution 签名，写出给 Transporter 的 `.pkg`。包里是一个通用（arm64 + x86_64）沙箱 bundle。
每次上传前递增 `AppInfo.build`（`CFBundleVersion`）；`CFBundleShortVersionString` 来自 `AppInfo.version`。
TestFlight 需要 provisioning profile——传 `PROVISION_PROFILE=...` 嵌入。

## 项目结构

```
Sources/
├── TrafficReport/                 # Library target：全部视图、模型、store
│   ├── Agent/                    # trafficreportctl：方法、请求处理器、命令表；线协议来自 MSP
│   │   ├── AgentCommands.swift   # JSON-RPC 回复载荷
│   │   ├── AgentProtocol.swift   # 方法、参数、MSP RPC 类型上的拒绝码
│   │   ├── AgentRequestHandler.swift
│   │   └── AgentCLI.swift        # 命令表、指南文案、MSP registry 上的渲染
│   ├── AgentSkill/traffic-report/ # 内置 skill（原样拷进 bundle）
│   │   ├── SKILL.md
│   │   ├── agents/openai.yaml
│   │   └── references/           # install.md、report-format.md
│   ├── AppInfo.swift             # 显示名 / bundle ID / 版本 / build / CLI / skill
│   ├── ContentView.swift         # 带报告侧边栏和详情栏的分栏布局
│   ├── Report.swift              # 报告模型和格式
│   ├── ReportCatalog.swift       # 组件词汇表：校验、catalog 文本、指南备注
│   ├── ReportDetailView.swift    # 标题栏、问题列表、用原生目录渲染的 JSONRenderView
│   ├── ReportDocument.swift      # spec / JSONL 识别、编译、问题
│   ├── ReportSamples.swift       # 预览、测试和 skill 用的示例报告
│   ├── ReportStore.swift         # 报告列表，Application Support 下每份报告一个 JSON
│   ├── NavigationStore.swift     # 侧边栏选中项
│   ├── Log.swift                 # 统一日志 + 滚动文件日志
│   ├── PreviewFixtures.swift     # 仅 DEBUG：Xcode Previews 用的示例 store
│   ├── L10n.swift                # 本地化辅助
│   ├── SettingsStore.swift       # 主题 + 语言偏好及持久化
│   ├── SettingsView.swift        # 设置窗口：分类栏，通用 + Agent 卡片
│   └── Resources/
│       ├── en.lproj/Localizable.strings
│       ├── zh-Hans.lproj/Localizable.strings
│       └── PrivacyInfo.xcprivacy  # Required-reason API 声明
└── TrafficReportApp/
    └── TrafficReportApp.swift     # 很薄的 @main 入口和窗口场景
Tests/TrafficReportTests/          # Swift Testing 套件
Scripts/                           # 构建、重命名和模板差异脚本（来自 swiftui-starter）
docs/ui-testing.md                 # AX + screencapture + CGEvent 验证手册
TEMPLATE.md                        # 模板版本、托管文件和合并规则
AGENTS.md                          # 给人和 agent 的约定与坑
```

依赖：[`msp`](https://github.com/pangzi-club/msp)（agent 桥）和
[`json-render`](https://github.com/vercel-labs/json-render) ≥ 0.24.0（`JSONRenderCore`、`JSONRenderSwiftUI`、`JSONRenderCatalog`）。

## 本地化说明

SwiftPM 会把构建出的资源 bundle 里的 `.lproj` 目录名转成小写，而 `Bundle` 的资源查找区分大小写，
所以 `zh-Hans` 用户偏好下，CFBundle 的默认匹配可能找不到 `zh-hans.lproj`。`L10n` 按设置里的覆盖（如果有）
和 `Locale.preferredLanguages` 决定语言，并显式加载对应的 `en` 或 `zh-Hans` `.lproj` bundle。
语言在启动时固定——字符串在视图构建时就烘进去了——所以改了设置要重启才生效。
加了字符串后跑 `make check-l10n` 查缺失或重复的键；`swift test` 也会检查空值和每个枚举标签键。

