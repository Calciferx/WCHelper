# WCHelper

面向 **iOS 非越狱 + TrollStore** 环境的微信（WeChat）纯 Objective-C 动态库插件。  
基于 **微信 iOS 8.0.62** 实测符号开发，采用纯 Objective-C Runtime Method Swizzling，**零外部注入框架依赖**（不依赖 CydiaSubstrate / ElleKit / Theos），可直接打包为 `.deb` / `.dylib` 配合 TrollFools、巨魔多开工具注入，或重打包为 TrollStore IPA。

---

## 核心功能

### 1. 消息防撤回（`WCHAntiRevokeHook`）
- 优先 Hook `-[MessageRevokeMgr onRevokeMsg:]`（兼容 8.0.62 新架构，若旧版不存在则自动回退到 `-[CMessageMgr onRevokeMsg:]`）。
- 解析 `<sysmsg type="revokemsg">` XML（自动处理 CDATA 与实体转义），保留原消息并在当前会话插入本地系统提示（`已防撤回：...`）。
- 默认放行自己主动撤回的消息，可在设置中开启「也防撤回自己发的消息」。

### 2. 不显示当前输入状态（`WCHTypingStatusHook`）
- Hook `TypingController` 的 `sendChatStatusInternal:`、`trySendTyping:`、`trySendClearTyping`。
- 阻断上行“正在输入”状态通知（同时覆盖新版 `SendTyping` 与旧版协议），不影响正常接收对方输入状态。

### 3. 朋友圈广告屏蔽（`WCHMomentsFilterHook`）
- **数据拉取层拦截**：Hook `WCTimelineMgr` 的 `onFirstPageUpdated:...`、`onNextPageUpdated:...`、`onPrePageUpdated:...`、`onAdPullWithAdDatas:`、`updateAdvertiseDataList:`，直接剥离下发广告列表。
- **展示层兜底**：Hook `-[WCFacade filterTimelineItem:]`，过滤所有 `isAd` / `advertiseInfo` / `atFriendAdvertiseInfo` 动态（安装前已缓存在本地数据库中的广告也会立即消失）。

### 4. 朋友圈营销内容过滤（`WCHMomentsRuleEngine` + `WCHMomentsFilterHook`）
- **自定义关键词**：匹配朋友圈正文（`contentDesc`）、转发文章标题（`title`）、摘要（`desc` / `digest`）与视频号文案。
- **转发来源匹配**：支持按以下来源字段精准或模糊过滤：
  - 来源公众号名称（`sourceNickName` / `getBrandSourceLabelText`）
  - 公众号原始 ID（`sourceUserName` / `publicUserName`，如 `gh_xxxxxxxx`）
  - 视频号名称/账号（`finderShareToMomentsItem` / `finderShareItem`）
  - 第三方 App 名称/ID（`appInfo.appName` / `appID`，如拼多多、小红书等）
  - 小程序 ID（`weappInfo.appUserName`）及转发链接域名
- **规则语法**：
  - 普通文本：不区分大小写包含匹配（如 `微商`、`某营销公众号`）
  - 正则表达式：用斜杠包裹（如 `/领券|返利|清仓/`）
  - 精确匹配：以 `=` 开头（如 `=某公众号`）
- **生效范围控制（「对以下用户生效」）**：
  - 支持在 **「所有好友（除白名单）」** 与 **「仅对以下用户生效」** 之间切换。
  - 选择「仅对以下用户生效」时，可直接在设置页勾选从微信 `ContactTagMgr` 自动读取的 **通讯录标签**（支持手动补充标签名）或 **指定单个好友**，仅对选定对象应用营销规则；朋友圈广告屏蔽始终全局生效。
- **好友白名单**：按 wxid / 昵称 / 备注豁免营销过滤，优先级高于已选标签，且永远不会过滤自己的动态。
- **实时刷新与拦截记录**：规则修改后自动触发 `[WCFacade reloadTimelineDataItems]` 刷新；设置页保留最近 100 条拦截记录，点击单条可一键屏蔽其转发来源或将发圈人加入白名单。

### 5. iPad 模式登录与登录页快捷切换（`WCHIpadModeHook`）
- 在登录首屏、扫码页与账号登录页自动悬浮 **「iPhone 模式 ⇄ / iPad 模式 ⇄」** 切换按钮，无需先登录即可切换并保存重启生效。
- 开启 iPad 模式后，Hook `UIDevice` 的 `model` / `localizedModel` / `platform` 与 `+[UIDevice getSysInfoByName:"hw.machine"]`，触发微信原生 `startIPadLoginLogic`（支持扫码双设备同时在线）；同时 Hook `DeviceInfo` 的 `isSupportSplitView` / `canUseInAppSplitView` 及 `MMThemeManager useiPadCss` 返回 `NO`，在 iPhone 屏幕上保持正常单栏排版。
- **默认策略**：注入到多开包（Bundle ID ≠ `com.tencent.xin`）时默认开启；原版包名（`com.tencent.xin`）默认关闭，均可在登录页或设置页随时切换。

### 6. 原生设置界面与工具（`WCHSettingsHook` + `WCHSettingsViewController`）
- 注入微信 **我 -> 设置 -> WCHelper 助手**，支持所有开关、规则管理、生效范围勾选、最近拦截记录、剪贴板 JSON 导入/导出配置、手动刷新朋友圈缓存与运行日志查看。

---

## 目录结构

```text
WCHelper/
├── src/
│   ├── Common/
│   │   ├── WCHWeChatHeaders.h             # 从 WeChat 8.0.62 实测核验的 ObjC 声明
│   │   └── WCHRuntimeUtils.{h,m}          # Method Swizzling、MMContext 服务获取与滚动日志
│   ├── Core/
│   │   ├── WCHConfigManager.{h,m}         # 配置持久化、规则与标签作用域管理、JSON 备份
│   │   └── WCHMomentsRuleEngine.{h,m}     # WCDataItem 字段抽取、标签/白名单/多维规则引擎
│   ├── Hooks/
│   │   ├── WCHAntiRevokeHook.{h,m}        # 消息防撤回 Hook
│   │   ├── WCHTypingStatusHook.{h,m}      # 屏蔽输入状态 Hook
│   │   ├── WCHIpadModeHook.{h,m}          # iPad 模式登录与登录页切换按钮 Hook
│   │   ├── WCHMomentsFilterHook.{h,m}     # 朋友圈广告与营销过滤 Hook
│   │   └── WCHSettingsHook.{h,m}          # 微信「设置」页入口注入
│   ├── UI/
│   │   └── WCHSettingsViewController.{h,m}# 原生设置、规则编辑、标签选择与拦截记录界面
│   └── WCHelperEntry.m                    # dylib constructor 入口
├── scripts/
│   ├── build_deb.sh                       # 构建可注入的 .deb 与独立 .dylib（推荐）
│   ├── build_ipa.sh                       # 构建完整 TrollStore IPA（支持原版/--clone 多开）
│   └── inject_dylib.py                    # 64 位 Mach-O LC_LOAD_DYLIB 注入脚本
└── tests/
    └── test_rule_engine.m                 # 规则引擎、作用域与配置持久化单元测试（17 项）
```

---

## 构建与安装

**环境要求**：macOS + Xcode（含 iPhoneOS SDK）+ Python 3（无需安装 Theos / dpkg / insert_dylib）。

### 方式一：打包可注入的 `.deb` / `.dylib`（推荐，配合 TrollFools / 巨魔多开）

无需重打包 300 MB 完整微信 IPA，直接构建轻量插件包：

```bash
./scripts/build_deb.sh
```

输出产物（约 1 秒完成）：
- `build/WCHelper-1.0.0.deb`：标准 Debian 2.0 格式，内含 `Library/MobileSubstrate/DynamicLibraries/WCHelper.dylib` 与 `.plist`，零 Substrate 依赖，可直接用 **TrollFools**、巨魔多开工具、ESign / Feather 注入。
- `build/WCHelper.dylib`：已 ad-hoc 签名的独立 arm64 动态库，也可在 TrollFools 中直接选 `.dylib` 注入。

### 方式二：重打包完整 TrollStore IPA

将砸壳后的 `微信-8.0.62.ipa` 放在项目根目录后执行：

```bash
# 1. 原版包名模式（com.tencent.xin，完整保留原始 23 项 Entitlements，适合主力覆盖）
./scripts/build_ipa.sh

# 2. 多开共存模式（默认包名 com.tencent.xin.wchelper，桌面名「微信调试」，自动隔离 App Group 并移除冲突 PlugIns）
./scripts/build_ipa.sh --clone
# 自定义包名与名称：
./scripts/build_ipa.sh --clone --bundle-id com.tencent.xin.wchelper --display-name 微信调试
```

输出产物：
- `build/WeChat-8.0.62-WCHelper-TrollStore.ipa`
- `build/WeChat-8.0.62-WCHelper-Clone.ipa`

---

## 运行单元测试

规则引擎与配置管理支持直接在 macOS 宿主环境编译运行单元测试：

```bash
clang -fobjc-arc -framework Foundation -Isrc \
  src/Common/WCHRuntimeUtils.m \
  src/Core/WCHConfigManager.m \
  src/Core/WCHMomentsRuleEngine.m \
  tests/test_rule_engine.m \
  -o build/test_rule_engine && ./build/test_rule_engine
```

---

## 本地数据与排障

- **配置文件**：`<WeChat沙盒>/Documents/WCHelper/config.json`（可在设置页一键导出/导入 JSON）
- **运行日志**：`<WeChat沙盒>/Documents/WCHelper/wchelper.log`（自动 512 KB 轮转，可在 **设置 -> WCHelper 助手 -> 查看插件运行日志** 中直接查看所有 Hook 安装状态与过滤命中详情）

---

## 注意事项与免责声明

1. 本项目所有功能均属于**本地只读过滤 / 阻断非核心状态上报 / 界面增强**，不涉及篡改登录加密、支付、红包或自动发包逻辑。
2. 在 TrollStore 中使用多开或改包名包体时，建议优先使用测试小号验证；不要用低版本 IPA 直接覆盖高版本 App Store 微信数据，以免本地数据库（WCDB）版本不兼容。
3. 本项目仅供个人 iOS 逆向技术学习与研究使用，请遵守相关法律法规与软件服务协议。
