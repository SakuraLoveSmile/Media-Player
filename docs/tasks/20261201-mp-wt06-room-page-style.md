# MP-WT06：一起看房间页样式与搜索选片入口

状态：已验收。用户选择“精致卡片”方向，并要求一起看选片直接进入搜索页；保留现有功能与普通搜索行为。用户已完成真机体验并确认提交、创建 PR。

## 范围

- 修改房间页、一起看选片编排、搜索页选片模式及对应路由和测试。
- 不改协议、持久化、共享聊天/语音/同步控件或播放器样式；普通搜索行为保持不变。
- 使用现有 `ColorScheme/TextTheme`、`AppSpacing/AppRadii/AppMetrics`，支持明暗主题、动态主题色和宽屏。

## 实现

- 页面内容宽屏居中，最大宽度 840；未进房时创建/加入卡片在宽屏两列、窄屏纵向。
- 同步服务、房间码、当前影片、成员、更换影片和房间操作统一为带图标标题、边框和状态标签的卡片。
- 房间码作为视觉主卡；主要/次要/危险操作分层；错误、等待和掉队状态使用 tonal 提示。
- 保留全部现有 key、启用条件和成员副标题文案；重连标签缩短为“重连中”，完整句子可换行显示。
- 同步服务地址保存成功后自动收起为摘要，保留“修改地址”“恢复房间”和“重连”入口；清空地址后重新展开。
- 一起看选片入口通过 `/search?pick=watch` 直接进入应用搜索页；选片模式支持电影、剧集、单集，隐藏底部导航和无关类型。
- 搜索返回剧集后继续使用原有季→单集→片源流程；电影/单集直接解析片源。普通搜索仍使用原类型和详情/剧集导航。

## 验证

- 定向组件测试：搜索相关 51/51 通过，覆盖普通搜索回归、选片模式返回、Episode 类型、季/单集/片源、取消和失败路径；房间页样式回归 19/19 通过。
- 分层检查通过；Flutter 静态分析无问题；全量 Flutter 测试 1814 项通过。
- macOS 隔离客户端正常启动；导出 840px 与 390px 实际 Flutter 渲染核对，卡片层级、单双列切换、成员行及服务区收起状态无溢出。搜索选片链路由 widget 测试覆盖，并已在 PKG110 真机安装体验。

## 真机安装（2026-12-01）

- 设备：PKG110（Android 17，arm64）。
- 构建：`build/app/outputs/flutter-apk/app-debug.apk`，SHA-256 `8c4330f3163e8f2fd3ef20a2ccfc6aa45698be00f6f88496733d9fc722fd5281`。
- 签名与设备原应用一致，`adb install -r` 返回 `Success`，保留原有应用数据。
- 安装后版本为 `0.4.16`（versionCode `1796008961`），已启动并确认进程存在。用户于 2026-12-01 完成真机体验。

## 提交与 PR

- 分支：`feat/20261201-mp-wt06-watch-room-search`
- 功能提交：`a0fc18f`
- PR：https://github.com/SakuraLoveSmile/Media-Player/pull/23

## CI 失败修复（2026-12-02）

- `analyze-test`：`test/data/offline/offline_repository_test.dart` 的 “resume refuses another account and redirect never forwards token” 是既有 flake，与本次页面/搜索改动无关——main 的 46258695452（2026-11-29）已以同一报错失败，push 运行 a0fc18f 的 lib/test 与本次一致却通过。
- 根因：`OfflineRepository.resume` 先判在途传输、后判会话。条目已记为 `failed` 但传输仍在收尾（最后一次 index 写入排队中）的瞬间，换账号重试会被 `_active` 短路成 no-op，既不报错也不重下。
- 修复：`resume` 改为先判完成、再判会话、最后判在途；用例改为用 `_RenameGate` 卡住含 `"status":"failed"` 的 index 写入，让该窗口确定出现（旧顺序必失败、新顺序必通过）。
- `android`：`media_kit_libs_android_video` 在 gradle 配置阶段从 GitHub Release 下载 libmpv jar，本次返回 HTTP 618。构建步骤改为只对网络类签名（HTTP 响应码错误/连接重置/超时/ConnectException/SocketTimeoutException/MD5 校验失败）最多重试 3 次，编译与打包错误仍立即失败。
