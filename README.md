# 猜词助手 (Word Guess Assistant)

<p align="center">
  <img src="assets/logo/app_logo.svg" width="96" height="96" alt="猜词助手 Logo" />
</p>

<p align="center">
  <a href="https://github.com/TfiyuenLau/Word-Guess-Assistant-Flutter/actions/workflows/ci.yml"><img src="https://github.com/TfiyuenLau/Word-Guess-Assistant-Flutter/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
  <a href="https://github.com/TfiyuenLau/Word-Guess-Assistant-Flutter/actions/workflows/release.yml"><img src="https://github.com/TfiyuenLau/Word-Guess-Assistant-Flutter/actions/workflows/release.yml/badge.svg" alt="Release" /></a>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter 3.x" />
  <img src="https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white" alt="Dart 3.x" />
  <img src="https://img.shields.io/badge/Platforms-Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Linux%20%7C%20Windows%20%7C%20Web-4CAF50" alt="Platforms" />
  <img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT" />
</p>

<p align="center">
  基于纯 Flutter / Dart 构建的跨平台多人社交推理猜词派对游戏，支持 4~12 人动态博弈、4 位房间号 WebRTC 跨网直连与无外网局域网 TCP 联机。
</p>

---

## 核心特性

- **移动端优先 + 全端响应式布局**：手机端提供全屏沉浸式体验，桌面与 Web 端随窗口尺寸自适应切换单/双栏布局；默认采用清爽**浅色**主题，首页右上角「设置中心」集成 **5 套 Material 3 主题**（浅色、暗夜、赛博、深海、森林）实时热切与本地持久化。
- **本地 JSON 词库 + AIGC 实时出题双模式**：
  - **本地词库（`assets/word_bank.json`）**：内置 64 组经筛选的中文双词与白板提示，涵盖 `食物`、`家具`、`科技数码`、`自然植物`、`日常生活`、`交通出行`、`文体娱乐`、`文化历史` 8 大分类与两档相似度，完全脱离硬编码、全平台开箱即用。
  - **AIGC 实时生成**：房主控制台支持一键切换至 `AIGC` 模式并输入任意主题词，通过兼容 OpenAI Chat Completions Tool Calling 的接口（默认 `ChatAnywhere` + `deepseek-v4.1-flash-1017`，推荐搭配开源免费项目 [GPT_API_free](https://github.com/chatanywhere/GPT_API_free) 获取免费 API Key）实时生成双词与提示。
- **全屏即时通讯式对局体验**：房间内采用纯聊天流交互，点击玩家头像即可弹出本地推理标记框，已出局玩家标记 `OUT` 并禁用操作，阶段切换自动弹窗确认，房主通过悬浮控制按钮推进流程。
- **双模联机架构（含跨局域网对称 NAT 穿透）**：
  - **4 位房间号（WebRTC 跨网联机）**：全平台（含纯静态 Web）可用，内置 EMQX 国际/国内双节点自动探测与断线重连、多组 STUN 与可选自定义信令/TURN 配置；当跨运营商或 4G/5G 对称 NAT 导致 UDP 打洞受阻时，**自动无缝降级为 WSS/MQTT 房间中继通道**，房内顶栏实时展示 `P2P` / `中继` 连接状态，确保跨局域网 100% 稳定开黑。
  - **纯离线局域网（TCP 直连）**：桌面与移动端基于原生 `dart:io` Socket（4 字节大端帧长前缀 + UTF-8 JSON），输入房主 `IP + 端口` 即可在无外网环境下直连开黑。
- **18 款重绘矢量 SVG 头像、全平台专属 LOGO 与内嵌中文字体**：内置 `特工角色` / `萌系动物` / `赛博朋克` 三大分类共 **18 款**纯矢量重绘头像（每类 6 款铺满网格），配备全 6 平台专属应用图标，并内置开源 `NotoSansSC`（Regular/Bold）常用中文字体子集与 Windows UTF-8 编译配置，彻底杜绝 Windows 发行版字体缺失与中文乱码；房主控制台支持一键 `+1` / `+3` / `补至8人` 填充 AI 机器人。
- **权威房主引擎与防作弊脱敏**：统一纯 Dart 博弈引擎与自解析 JSON 协议（免 `protoc` 编译链），房主广播全量快照时自动擦除词对与他人的真实身份，支持断线重连恢复身份与中途加入观战。

---

## 界面预览

### 移动端主流程（默认浅色）

<table>
  <tr>
    <td align="center">
      <img src="assets/screenshots/home_mobile.png" width="240" alt="主界面（专属 LOGO / 房间号与局域网切换）" /><br />
      <sub>主界面（专属 LOGO / 房间号与局域网切换）</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/avatar_picker_mobile.png" width="240" alt="18 款重绘矢量头像选择器" /><br />
      <sub>18 款重绘矢量头像选择器</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/settings_mobile.png" width="240" alt="统一设置中心（主题 / AIGC / 跨网联机）" /><br />
      <sub>统一设置中心（主题 / AIGC / 跨网联机）</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="assets/screenshots/host_console_mobile.png" width="240" alt="房主发词控制台（本地词库 / AIGC 双模式）" /><br />
      <sub>房主发词控制台（本地词库 / AIGC 双模式）</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/identity_card_mobile.png" width="240" alt="查看盲盒底牌词语" /><br />
      <sub>查看盲盒底牌词语</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/room_chat_mobile.png" width="240" alt="全屏 IM 对局与描述发言" /><br />
      <sub>全屏 IM 对局与描述发言</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="assets/screenshots/player_mark_mobile.png" width="240" alt="点击头像本地推理标记" /><br />
      <sub>点击头像本地推理标记</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/room_voting_mobile.png" width="240" alt="白天匿名投票阶段" /><br />
      <sub>白天匿名投票阶段</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/settlement_mobile.png" width="240" alt="终局战报与全员身份揭晓" /><br />
      <sub>终局战报与全员身份揭晓</sub>
    </td>
  </tr>
</table>

### 桌面端响应式布局与主题切换

<table>
  <tr>
    <td align="center">
      <img src="assets/screenshots/home_desktop.png" width="280" alt="桌面端双栏主界面" /><br />
      <sub>桌面端双栏主界面</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/room_desktop_light.png" width="280" alt="桌面端浅色对局" /><br />
      <sub>桌面端浅色对局</sub>
    </td>
    <td align="center">
      <img src="assets/screenshots/room_desktop_dark.png" width="280" alt="桌面端暗夜主题" /><br />
      <sub>桌面端暗夜主题</sub>
    </td>
  </tr>
</table>

---

## AIGC 出词与免费 API Key 推荐

应用内置两种并行出词模式：**离线本地 JSON 词库**（[`assets/word_bank.json`](assets/word_bank.json)，随安装包打包）与 **AIGC 实时生成**（[`lib/services/llm_word_service.dart`](lib/services/llm_word_service.dart)）。

- **OpenAI Tool Calling 实现**：AIGC 模式将房主输入的任意主题词嵌入 Prompt，并通过标准 OpenAI Chat Completions Function Calling（声明 `submit_word_pair` 工具并显式指定 `tool_choice`）结构化输出「好人词、卧底词与白板共性提示」；同时内置代理绕行与域名容错（当 `api.chatanywhere.tech` 遇代理或网络 TLS 握手中断时自动切换至 `api.chatanywhere.org`）。
- **免费 AIGC API Key 推荐**：推荐使用开源项目 [**GPT_API_free**](https://github.com/chatanywhere/GPT_API_free) 免费领取 API Key（与本项目默认接口地址完全兼容，支持 `deepseek-v4.1-flash-1017` 等模型）。
- **快速启用步骤**：
  1. 在 [GPT_API_free](https://github.com/chatanywhere/GPT_API_free) 获取免费 API Key；
  2. 点击应用首页右上角 **设置** 按钮，保持默认 API 地址（`https://api.chatanywhere.tech/v1/chat/completions`）与默认模型（`deepseek-v4.1-flash-1017`），填入你的 API Key 并保存（亦可随时替换为任意兼容 OpenAI 格式的自建/中转接口）；
  3. 房主在控制台切换至 **AIGC**，输入任意主题词即可实时发词开局。

---

## 游戏规则与流程

### 1. 4~12 人动态身份配比

每局严格锁定 **1 名天使** 与 **1 名白板**，卧底与好人数量随总人数自动平衡：

| 总人数 | 卧底 (Spy) | 天使 (Angel) | 白板 (Blank) | 好人 (Good) |
| :---: | :---: | :---: | :---: | :---: |
| **4 人** | 1 | 1 | 1 | 1 |
| **5 人** | 1 | 1 | 1 | 2 |
| **6 人** | 2 | 1 | 1 | 2 |
| **7 人** | 2 | 1 | 1 | 3 |
| **8 人** | 2 | 1 | 1 | 4 |
| **9 人** | 3 | 1 | 1 | 4 |
| **10 人** | 3 | 1 | 1 | 5 |
| **11 人** | 3 | 1 | 1 | 6 |
| **12 人** | 4 | 1 | 1 | 6 |

### 2. 核心玩法机制

1. **准备阶段与盲盒发词**：
   - **好人 / 卧底**：发词后仅展示各自底牌词语，身份区统一为盲盒隐藏，无法直接获知自己所属阵营。
   - **天使**：同时看到好人词与卧底词（顺序随机打乱），需在不暴露身份的前提下暗中引导好人。
   - **白板**：全程无底牌词，仅获得题目方向提示，需通过他人的描述伪装融入。
2. **第 1 轮描述发言**：所有存活玩家在聊天流中提交首轮线索描述；同轮内再次发送将**原地修改**自己的首轮发言，避免刷屏。
3. **白天匿名投票**：存活玩家各自选择 1 名目标投票，**单次提交即锁定**；系统仅向投票本人返回私密回执，不在公共频道刷屏播报进度。单人最高票者出局，平票或无人投票则无人出局并直接入夜。
4. **白板逆袭**：若白板在白天被投票出局，立即进入「白板猜词」阶段；白板需同时输入好人词与卧底词（不限顺序），**双词全部命中则白板立即独赢**，猜错或跳过则彻底出局并延续对局。
5. **夜晚盲动与自爆**：进入夜晚后，所有存活玩家均可点击夜间行动（每夜限一次）：卧底出刀可淘汰目标；好人、天使或白板在夜晚误操作提交行动将触发**自爆**。夜间行动结果统一延迟至**天亮时客观播报出局名单**，绝不泄露死因。
6. **第 2 轮起复盘线索**：从第 2 轮起禁言不再重新描述，系统在天亮播报后自动重现所有玩家的第 1 轮线索，直接推进下一轮表决。
7. **胜负判定**：
   - **好人获胜**：所有卧底出局，且白板已出局。
   - **卧底获胜**：存活卧底数 ≥ 存活好人数（含天使），或场上总存活 ≤ 2 人且仍有卧底。
   - **白板获胜**：白天被投出后同时猜中双词，或场上好人与卧底全部出局、白板作为唯一阵营存活。
8. **终局战报复盘**：对局结束后弹出战报弹窗，完整揭晓好人词、卧底词、方向提示与全员真实身份。

### 3. 状态机流转图

```mermaid
flowchart TD
    prep["准备阶段 (4-12人)"] -->|"房主发词开局"| desc1["第 1 轮描述发言 (同轮可原地修改)"]
    desc1 -->|"全员发言或房主推进"| vote["白天匿名投票 (单次锁定)"]
    vote -->|"投出白板"| blank["白板逆袭猜词 (猜好人词与卧底词)"]
    vote -->|"平票 / 无人投票 / 投出非白板"| night["夜晚盲动 (卧底出刀 / 非卧底自爆)"]
    vote -->|"触发阵营胜负"| endGame["终局战报复盘"]
    blank -->|"同时猜中双词 (白板独赢)"| endGame
    blank -->|"猜错或跳过且未分胜负"| night
    blank -->|"猜错且触发胜负"| endGame
    night -->|"天亮客观播报且未分胜负"| descN["第 2+ 轮重现首轮线索 (禁言投票)"]
    night -->|"天亮播报后触发胜负"| endGame
    descN -->|"进入下一轮表决"| vote
```

---

## 项目结构

```text
.github/
└── workflows/
    ├── ci.yml                         # CI 质量检查（静态分析、测试覆盖率、Web 构建验证）
    └── release.yml                    # 多平台构建打包与 GitHub Release 自动发布

assets/
├── avatars/                           # 18 款重绘矢量 SVG 头像（characters / animals / cyber，每类 6 款）
├── fonts/                             # 内嵌开源 NotoSansSC (Regular / Bold) 常用中文字体子集
├── logo/                              # 原创矢量应用主 LOGO（app_logo.svg）
├── screenshots/                       # README 展示用 9 张移动端 + 3 张桌面端截图（不打包进应用体积）
└── word_bank.json                     # 64 组 8 分类离线 JSON 双词题库（打包至全平台资源）

lib/
├── main.dart                          # 应用入口、JSON 词库预加载、Riverpod 注入与主题装配
├── models/
│   ├── game_models.dart               # 阶段枚举、角色常量、Player、IdentityAssignment 与战报模型
│   ├── protocol_messages.dart         # 4 字节帧长前缀 + UTF-8 JSON 统一编解码与消息信封
│   └── word_bank.dart                 # 基于 assets/word_bank.json 的离线词库加载器（全端兼容）
├── core/
│   ├── game_engine.dart               # 纯 Dart 权威博弈引擎（配比/盲盒/公投/逆袭/夜间/胜负/脱敏）
│   └── mock_bots.dart                 # 虚拟 AI 玩家生成与自动发言/投票/夜晚行动/猜词模拟
├── services/
│   └── llm_word_service.dart          # 基于 OpenAI Tool Calling 的 AIGC 实时双词生成服务
├── network/
│   ├── game_transport.dart            # 抽象双工传输接口（Host / Client）
│   ├── lan/
│   │   ├── lan_transport.dart         # 条件导出入口（自动隔离 Web 与原生 dart:io）
│   │   ├── lan_transport_stub.dart    # Web 端占位降级实现
│   │   ├── lan_transport_io.dart      # 原生 TCP 4 字节帧头 Server / Client
│   │   └── lan_discovery_io.dart      # 原生局域网 UDP 辅助发现模块
│   └── p2p/
│       ├── mini_mqtt_client.dart      # 纯 Dart WebSocket MQTT 3.1.1 客户端（mqtt 子协议、SUBACK 确认与断线回调）
│       ├── p2p_signaling.dart         # 4 位房间号信令调度（EMQX 双节点探测、自动重连与房间中继路由）
│       └── webrtc_transport.dart      # 基于 flutter_webrtc 的星型 DataChannel、TURN 配置与对称 NAT 自动中继兜底
├── controllers/
│   ├── game_controller.dart           # Riverpod 房间调度中枢（建房/重连/观战/连接状态/首轮修改与线索重现）
│   ├── settings_controller.dart       # AIGC 接口与跨网联机（自定义信令 / TURN / 中继兜底）持久化控制器
│   └── theme_controller.dart          # Material 3 5 套主题管理（默认浅色）与全端中文字体回退装配
└── ui/
    ├── screens/
    │   ├── home_screen.dart           # 大厅页面（应用 LOGO、头像昵称、设置/规则入口、房间号/局域网切换）
    │   └── room_screen.dart           # 全屏 IM 聊天室对局界面（响应式单/双栏、P2P/中继状态徽章、房主 FAB）
    ├── widgets/
    │   └── avatar_widget.dart         # 18 款重绘矢量 SVG 头像渲染与 OUT 灰度徽章
    └── modals/
        ├── avatar_picker_dialog.dart  # 分类头像选择弹窗（角色 / 动物 / 赛博，每类 6 款）
        ├── blank_guess_dialog.dart    # 白板双词逆袭猜词弹窗
        ├── host_console_dialog.dart   # 房主控制台（本地词库 / AIGC 双模式出题、推进、机器人填充）
        ├── identity_card_dialog.dart  # 个人底牌与词语查看弹窗
        ├── night_action_dialog.dart   # 夜晚行动目标选择弹窗
        ├── phase_notice_dialog.dart   # 阶段切换自动确认提示弹窗
        ├── player_mark_dialog.dart    # 点击头像本地身份推理标记弹窗
        ├── player_roster_sheet.dart   # 房间玩家列表与标记状态抽屉
        ├── rule_dialog.dart           # 简洁游戏规则弹窗
        ├── settlement_dialog.dart     # 终局战报全员底牌揭晓弹窗
        ├── settings_dialog.dart       # 统一设置中心（5 套主题 + AIGC 接口 + 跨网联机高级配置）
        └── vote_dialog.dart           # 白天匿名投票弹窗

test/
├── game_controller_flow_test.dart     # 控制器状态流、首轮修改与线索重现测试
├── game_engine_test.dart              # 博弈引擎规则、白板逆袭与夜晚自爆脱敏测试
├── lan_socket_test.dart               # 原生 TCP 粘包/半包编解码与本地环回测试
├── mock_bots_game_flow_test.dart      # AI 机器人增量生成与完整对局闭环测试
├── p2p_and_security_test.dart         # MQTT 协议包、双节点探测、TURN/中继兜底与快照防作弊脱敏测试
├── theme_and_avatar_test.dart         # 默认浅色主题、5 套配色、CJK 字体链与 18 款 SVG 资源测试
├── visual_audit_test.dart             # 移动端与桌面端响应式视觉渲染测试
├── widget_test.dart                   # 主界面与弹窗交互组件测试
└── word_bank_and_llm_test.dart        # JSON 词库校验、LlmSettings 持久化与 AIGC Tool Calling 测试
```

---

## 快速开始与多平台构建

### 1. 环境要求

- **Flutter 3.x** 与 **Dart 3.x**（`pubspec.yaml` 要求 `sdk: ^3.13.7`）
- 对应目标平台的原生编译工具链（如 Linux GTK3、Android SDK、Windows MSVC 等）

### 2. 拉取代码与安装依赖

```bash
git clone https://github.com/TfiyuenLau/Word-Guess-Assistant-Flutter.git
cd Word-Guess-Assistant-Flutter

# 国内网络环境可选配置官方镜像
export PUB_HOSTED_URL="https://pub.flutter-io.cn"
export FLUTTER_STORAGE_BASE_URL="https://storage.flutter-io.cn"

flutter pub get
```

### 3. 静态分析与自动化测试

```bash
flutter analyze
flutter test
```

### 4. 多平台运行与打包

- **Linux 桌面端**

  ```bash
  flutter run -d linux
  flutter build linux --release
  # 构建产物位于 build/linux/x64/release/bundle/word_guess_assistant_flutter
  ```

- **Web 端（纯静态部署，支持 4 位房间号 WebRTC P2P）**

  ```bash
  flutter run -d web-server --web-port 8080
  flutter build web --release
  # 构建产物位于 build/web/
  ```

- **Android 移动端**

  ```bash
  flutter build apk --release
  # 构建产物位于 build/app/outputs/flutter-apk/app-release.apk
  ```

- **Windows 桌面端**

  ```bash
  flutter run -d windows
  flutter build windows --release
  ```

- **macOS 桌面端**

  ```bash
  flutter run -d macos
  flutter build macos --release
  # 构建产物位于 build/macos/Build/Products/Release/word_guess_assistant_flutter.app
  ```

- **iOS 移动端**

  ```bash
  flutter build ios --release --no-codesign
  # 未签名构建产物位于 build/ios/iphoneos/Runner.app
  ```

---

## 自动化构建与发版 (GitHub Actions)

项目内置两套 GitHub Actions 工作流，覆盖日常质量门禁与多平台制品发布。

### 1. CI 质量检查 (`ci.yml`)

每次向 `master` / `main` 分支推送或提交 Pull Request（以及手动触发 `workflow_dispatch`）时自动运行：

- **静态分析与测试**：执行 `flutter pub get`、`flutter analyze` 与 `flutter test --coverage`，并上传 `coverage-lcov`（`coverage/lcov.info`）测试覆盖率报告。
- **Web 构建验证**：执行 `flutter build web --release`，确保纯静态 Web 端可正常打包。

### 2. 多平台发行包统一构建 (`release.yml`)

前置校验（`verify` 任务执行 `flutter analyze` 与 `flutter test`）通过后，默认并行构建全 **6 大平台**（Android / Windows / Linux / Web / macOS / iOS）产物并汇总生成 `SHA256SUMS.txt`（聚合制品 `release-bundle`）：

| 平台 | 运行环境 | Artifact 名称 | 发行包产物命名 | 备注 |
| :--- | :--- | :--- | :--- | :--- |
| **Android** | `ubuntu-latest` | `android-dist` | `word-guess-assistant-<version>-android-universal.apk`<br>`word-guess-assistant-<version>-android-arm64-v8a.apk`<br>`word-guess-assistant-<version>-android-armeabi-v7a.apk`<br>`word-guess-assistant-<version>-android-x86_64.apk`<br>`word-guess-assistant-<version>-android.aab` | 含通用 APK、分 ABI APK 与 AAB；未配置密钥时回退调试签名 |
| **Windows (x64)** | `windows-latest` | `windows-dist` | `word-guess-assistant-<version>-windows-x64.zip` | 内含完整 Release 运行时与 `libwebrtc.dll` |
| **Linux (x64)** | `ubuntu-latest` | `linux-dist` | `word-guess-assistant-<version>-linux-x64.tar.gz` | 打包 `bundle/` 可执行文件及 GTK/WebRTC 依赖库 |
| **Web** | `ubuntu-latest` | `web-dist` | `word-guess-assistant-<version>-web.zip` | 纯静态站点打包，可直接部署至任意静态托管 |
| **macOS** | `macos-latest` | `macos-dist` | `word-guess-assistant-<version>-macos-unsigned.zip` | 默认随发版构建；未配置苹果开发者签名证书时产出未签名（Ad-hoc）`.app` 压缩包 |
| **iOS** | `macos-latest` | `ios-dist` | `word-guess-assistant-<version>-ios-unsigned.ipa` | 默认随发版构建；未配置苹果开发者签名证书时使用 `--no-codesign` 产出未签名 `.ipa` |

> [!NOTE]
> **macOS / iOS 未签名产物说明**：当前 CI 未配置苹果开发者签名证书与描述文件，因此 `build-macos` 产出 Ad-hoc 签名的 `.zip`（首次打开若遇门禁拦截需在系统设置或通过 `xattr` 放行），`build-ios` 使用 `--no-codesign` 产出未签名 `.ipa`（需自签或配合 AltStore 等工具安装至 iOS 设备）。两个平台任务在 `v*` 标签发版与 `workflow_dispatch` 中均默认启用并严格校验结果（仅当手动取消勾选 `include_macos` / `include_ios` 时跳过）。

### 3. 发版方式

- **推送 `v*` 标签自动发布**：推送符合 `v*` 格式的标签（如 `git tag v1.0.0 && git push origin v1.0.0`），工作流将自动完成校验、全量 6 平台（Android、Windows、Linux、Web、macOS、iOS）打包、生成 `SHA256SUMS.txt` 并发布 GitHub Release（`Word Guess Assistant <tag>`）。
- **Actions 页面手动触发 (`workflow_dispatch`)**：在仓库 **Actions → Release → Run workflow** 可手动触发，支持以下输入参数：

| 输入参数 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `version_tag` | `string` | `''` | 自定义版本标签（如 `v1.0.0`）；留空则使用 `v<pubspec>-build.<run_number>` |
| `include_macos` | `boolean` | `true` | 是否构建未签名 macOS `.zip`（默认启用，取消勾选可跳过） |
| `include_ios` | `boolean` | `true` | 是否构建未签名 iOS `.ipa`（默认启用，取消勾选可跳过） |
| `create_release` | `boolean` | `false` | 勾选后同步发布 GitHub Release；未勾选时仅上传 Workflow Artifacts（`v*` 标签推送始终自动发布） |

### 4. Android 正式签名配置（可选）

如需在 CI 中产出正式签名版 APK 与 AAB，请在仓库 **Settings → Secrets and variables → Actions** 中配置以下 4 个 Repository Secrets：

| Secret 名称 | 说明 | 对应 `android/key.properties` 字段 |
| :--- | :--- | :--- |
| `ANDROID_KEYSTORE_BASE64` | `.jks` 签名文件的 Base64 编码字符串 | 解码写入 `android/app/upload-keystore.jks`（`storeFile=upload-keystore.jks`） |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore 密码 | `storePassword` |
| `ANDROID_KEY_PASSWORD` | Key 密码 | `keyPassword` |
| `ANDROID_KEY_ALIAS` | Key 别名 | `keyAlias` |

当以上 4 个 Secrets 全部配置时，工作流会自动生成 `android/key.properties` 启用正式签名；若未配置或配置不完整，[`android/app/build.gradle.kts`](android/app/build.gradle.kts) 会安全回退至 `debug` 调试签名，确保 Fork 仓库与开箱构建零门槛运行。

---

## 常见问题 (FAQ)

### Q1: Linux 编译时报错找不到 GTK 或 `libwebrtc.so` 等系统库？

若环境中激活了 Conda 或 CUDA 工具链，其自带的 `x86_64-conda-linux-gnu-ld` 可能会接管默认链接器并忽略系统库路径。项目的 [`linux/CMakeLists.txt`](linux/CMakeLists.txt) 已自动检测 `/usr/bin/ld` 并注入 `-fuse-ld=/usr/bin/ld`，通常无需手动修改 `PATH` 即可正常编译。

### Q2: 局域网直连无法连上房间怎么办？

1. 请确保房主与所有玩家处于同一局域网网段，且未开启公共 Wi-Fi 的 **AP 隔离（Client Isolation）**；
2. 检查房主设备系统防火墙是否放行了设定的 TCP 端口（默认 `8888`）；
3. 户外或聚会无路由器时，可由房主开启手机个人热点供他人连接后输入热点分配的局域网 IP，或直接切换至 **4 位房间号（WebRTC P2P）** 模式跨网直连。

### Q3: 跨局域网（不同 Wi-Fi / 4G / 5G）联机时打洞失败怎么办？

P2P 模式默认优先通过 `wss://broker.emqx.io:8084/mqtt` 与国内备用节点 `wss://broker-cn.emqx.io:8084/mqtt` 进行跨节点自动探测与 WebRTC 直连；若双方处于对称 NAT 或严格防火墙导致 UDP 打洞超时，系统会自动切换为 **WSS/MQTT 房间中继通道**（传输层 TLS 加密，房间顶栏显示「中继」徽章），无需公网 IP 即可完成跨网对局。高隐私场景或低延迟需求可在首页 **设置 → 跨网联机（高级）** 中填写自建 WSS 信令节点或 TURN 服务器。

---

## 开源协议

本项目基于 MIT License 开源，欢迎提交 Issue 与 Pull Request。
