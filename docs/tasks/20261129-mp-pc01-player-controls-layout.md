# MP-PC01 播放页控件布局与一起看消息分区 实现计划

> 状态：**暂时放行**（Android 真机与双机联调暂缓；非已验收） · 计划版本：2026-11-29 r1 · 任务编号：MP-PC01 · 本文件同时是任务记录，执行记录在文末

## 1. 概要

把对话画布上已确认的播放页设计落成代码。两个阶段在同一分支依次完成；阶段 A 可以单独体验和合并。

**阶段 A：播放控件布局（T1–T5）**

- 横竖屏切换移到控件栏右下角，图标改为“全屏 / 退出全屏”。进入横屏时隐藏系统状态栏和导航栏；回到竖屏或离开播放页时恢复。
- 控件栏不再放音量条，音量统一在“更多”面板里调。手势调音量不变。
- 横屏底栏：进度条左端显示已播时间，右端显示剩余时间；弹幕热力图与进度轨道对齐；工具按钮统一为 48dp 触控区和胶囊样式。控件隐藏后，底部留一条 2dp 迷你进度线。
- 竖屏：顶栏只留锁定和更多，间距 8dp。进度行和工具行常驻，不再淡出。一起看的等待提示在控件显示时放进标题位，不再压住播放键。

**阶段 B：一起看房间消息分区（T6–T11）**

- 房间消息与片源弹幕分开显示，有三种显示方式：
  - 消息流（默认）：横屏视频左下角，最多 3 条，6 秒后淡出；
  - 飘屏：视频顶部两条轨道，片源弹幕整体下移 60dp；
  - 只显示角标：消息不上屏，聊天入口显示未读数。
- 横屏聊天改为右侧侧栏，视频区同步变窄。竖屏视频下方改为“聊天 / 详情”两个标签，默认是聊天。
- 成员名字按成员 id 固定配色，自己显示为“我”。

| 项 | 内容 |
| --- | --- |
| 工作树 | `/Users/sakurasep/Documents/Code/Project/Project Worktree/personal-mediaplayer/20261129-fix-mp-pc01-player-controls-layout` |
| 分支 | `fix/20261129-mp-pc01-player-controls-layout`，从 `main` 的 `4be4e8f` 切出，已提交 `b934933` / `ad12631` / `0ac620b`，经 PR #22 合并到 `main`（`eaca3da`） |
| 当前差异 | 阶段 A/B 实现与测试改动已提交；布局探针仅在临时目录，不提交 |
| 约定合入 | 本地 `main`；提交、推送、合并按会话授权执行 |
| 关联记录 | `docs/tasks/20261128-mp-wt05-room-chat-voice.md` 的“普通播放与一起看的控件整理”；本任务改动其中三项决定，见 D1 |

**规格以本文件为准。**对话画布里的示意图不在仓库中：图上的蓝色描边只表示“新位置”，图标是 Tabler 替身，都不作为实现依据。规格没写到的地方交主控补齐，执行者不自行发挥。

**实施摘要**：T1–T10 已落地。阶段 A 调整了横竖屏控件、方向/系统栏、音量和迷你进度；阶段 B 增加了三种房间消息显示、横屏侧栏、竖屏标签与共用聊天主体，并删除旧弹幕/眼睛开关。最终探针、widget 测试、四道门禁、release APK 构建和 macOS 实际播放冒烟已执行；Android 真机与双机联调仍缺证据，详见文末执行记录。

### 收尾决定（2026-11-30）

- 用户要求暂时不进行真机验收及其他会影响正常工作的操作；本地实现、测试、探针、macOS 冒烟、APK 与文档证据整理已完成。
- 用户进一步明确：在真机验收和双机联调完成前，暂时标记为 **暂时放行**。该状态只表示允许先使用当前本地交付，不表示 **已验收**；T5.4 与 T11.3 仍为待补验收项。
- 阶段 A/B 已通过 PR #22 合并到 `main`（`eaca3da`），并已发布正式版 `v0.4.16`。恢复验收时从 `0.4.16-pc01.3` arm64 APK 及文末完成审计中的暂缓清单继续。

### 用户体验检查（实施完成后）

1. 横屏点右下角“退出全屏”回到竖屏，状态栏和导航栏回来；竖屏点进度行最右的“全屏”进入横屏，系统栏隐藏。离开播放页后，其他页面的系统栏正常。
2. 横竖屏的控件栏都没有音量条，“更多”里可以调音量。横屏进度条左边是已播时间，右边是剩余时间。
3. 竖屏等 3 秒控件自动隐藏后，进度行和工具行仍在原处、可以点。横屏控件隐藏后，底部有一条细进度线。
4. 两台手机进同一房间：
   - 默认消息出现在视频左下角；
   - 切到飘屏后消息走顶部，片源弹幕下移；
   - 切到“只显示角标”后聊天图标出现未读数；
   - 横屏打开侧栏后视频变窄；
   - 竖屏视频下方默认是聊天标签。

**容易误解的边界**

- 桌面端没有窗口全屏，切换按钮只切换布局（沿用 S77）。
- 房间聊天和“发弹幕”本来就是同一条消息通道。本任务只改显示方式，不拆协议。
- 常驻的“已同步 · N 人”提示不在本次范围。

## 2. 交付物

| 文件 | 阶段 | 用途 |
| --- | --- | --- |
| `lib/features/player/player_page.dart` | A、B | 控件布局、迷你进度、竖屏常驻行、房间工具行、聊天侧栏、竖屏标签 |
| `lib/ui/player_tool_pill.dart`（新建） | A | 工具行胶囊 `PlayerToolPill`，播放页与房间组件共用 |
| `lib/core/device/screen_orientation.dart` | A | 锁定方向时同时切换沉浸模式 |
| `lib/ui/watch_room_chat.dart` | B | 房间消息状态、消息层、输入入口、聊天按钮、侧栏与竖屏聊天、显示方式菜单、成员配色；删除 `WatchLiveDanmaku`、`WatchDanmakuButton` |
| `lib/data/watch_together/models.dart` | B | 新增 `WatchChatDisplay` 枚举 |
| `lib/data/watch_together/watch_together_client.dart` | B | `chatDisplay` 取代 `showChat` |
| `lib/features/player/danmaku_overlay.dart` | B | 新增 `topInset` |
| `test/app/player_page_test.dart` | A、B | 更新受影响用例；新增 `control layout (PC01)` 与 `room messages (PC01)` 两组 |
| `test/core/device/screen_orientation_test.dart`（新建） | A | 平台通道调用断言 |
| `test/app/watch_room_chat_test.dart` | B | 消息流、飘屏、角标、配色、输入入口、大厅面板 |
| `test/features/player/danmaku_overlay_test.dart` | B | `topInset` 轨道 |
| `docs/tasks/20261128-mp-wt05-room-chat-voice.md` | A | 在对应小节末尾追加一行，指向本计划 D1，不改原文 |

不新增依赖；不改一起看协议、服务端、持久化键；不碰播放地址、转码和会话解析。

## 3. 现状基线（`4be4e8f`，本轮已核实）

### 3.1 代码位置

行号只用于定位，以符号名为准。

| 区域 | 入口 | 现状 |
| --- | --- | --- |
| 竖屏顶栏 | `_portraitTopBar` L562、`_headerActions` L657 | [返回 36][标题][锁定 34] 2 [更多 34] 2 [切换 34]；`actionsWidth = 3 × 34 + 2 × 2` |
| 竖屏进度行 | `_portraitDock` L829 | 黑底，内边距 LTRB(12, 4, 8, 4)；`'已播 / 总时长'`（key `player-portrait-time`）+ 波形进度（默认高 28）；整行包在 `_fade` 里 |
| 竖屏整体 | `_portraitBody` L389 | 视频框 Stack；其下依次是跳过条、`_fade(dock)`、工具行（普通播放包 `_fade`，房间不包）、`Expanded(信息区)`；锁定时 dock 和工具行整体移除 |
| 横屏底栏 | `_landscapeBottomBar` L2424 | 渐变底，内边距 LTRB(16, 8, 16, 4)；第一行“已播 / 总时长”+ 进度滑条；第二行 `_playbackTools` |
| 工具行 | `_playbackTools` L2470 | 左组可横向滚动：剧集的上一集/下一集；普通播放是 `TextButton.icon` 弹幕开关 + 倍速；房间是 `WatchDanmakuButton` + 4dp + `WatchChatButton(compact)`。右组：音轨、字幕，横屏且宽度 ≥ 560 时再加音量条 |
| 倍速 | `_rateMenu` L701 | `PopupMenuButton<double>`，子组件文字 `'${rate}x'`，内边距 h10 v8；档位 `_ratePresets`（L1220）：0.5、0.75、1.0、1.25、1.5、2.0、3.0 |
| 音轨、字幕 | `_trackControl` L1232、`_subtitleControl` L1265 | 音轨 `IconButton` 覆盖了 `padding` 与 `constraints`；字幕 `PopupMenuButton`，子组件 `Padding(all 4)` + 20 图标，触控区 28×28 |
| 进度滑条 | `_playerSliderTheme` L2170、`_progressSlider` L2180 | 轨道高 4.5，thumb 半径 9；热力图（key `danmaku-heatmap`，高 6）在滑条上方 2dp，与滑条控件同宽 |
| 音量 | `_volumeControl` L2254、`_openOptionsSheet` L1398 | 只有竖屏或宽度 < 560 时，才把音量传给“更多”面板（`_OptionsSheet` L3389 渲染“音量”行） |
| 等待提示 | `_watchStatusBar` L1707 | 居中胶囊，控件显示时 `top: 52`，隐藏时 `top: 8`；底色 `0xCC17191D`，圆角 18；key `watch-sync-status` |
| 房间消息 | `WatchLiveDanmaku`（`watch_room_chat.dart` L427） | 3 条轨道，`top = 高 × 0.20 + 轨道 × 22`，6 秒横穿；轨道满时直接丢弃；受 `showChat` 控制 |
| 房间聊天 | `WatchChatButton` L10、`_ChatPanel` L72 | 底部弹窗，最高 min(480, 屏高 × 86%)；页头有眼睛开关（`showChat`） |
| 方向服务 | `lib/core/device/screen_orientation.dart` | 只调用 `setPreferredOrientations`，不碰系统栏；全仓库没有 `setEnabledSystemUIMode` 调用 |
| 换集 | `didUpdateWidget` L205 | 连播和房间换片复用同一个 State，不触发 `dispose` |
| 系统返回 | `build` L1932 | `PopScope(canPop: false)`，返回直接 `_leave()` |
| 键盘 | L1945 | 房间播放时 `resizeToAvoidBottomInset: false` |

### 3.2 探针实测

| 问题 | 小米 10 档（393×851） | 小屏档（360×780） |
| --- | --- | --- |
| 竖屏顶栏三个圆形按钮间距 | 2dp | 2dp |
| 横屏字幕按钮触控区 | 28×28 | 28×28 |
| 竖屏房间等待胶囊与播放键 | 刚好相接：胶囊底 115，播放键顶 114.5 | 重叠约 10dp：胶囊底 111，播放键顶 101.3 |
| 房间两枚胶囊 | 白 12% 与黑 54% 两种底色，间距 4 | 同左 |
| 倍速按钮 | 47.5×36，没有 48 触控区 | 同左 |
| 热力图 | 左右各比滑条轨道宽 24 | 同左 |
| 竖屏控件淡出 | 进度行、工具行透明后仍占位，留下空黑带 | 同左 |

规划时的截图在本会话临时目录，可能被清理。实施前按附录 A 重新生成基线截图。

## 4. 关键设计决策（冻结规格）

除特别注明外，尺寸单位为 dp，颜色为 ARGB 十六进制。“Android 布局”指 Material 3 在 Android/iOS（以及 widget 测试默认平台）的 48dp 触控区；桌面端沿用 Flutter 默认（触控区不补足），不另做适配。

### D1 与 WT05 的决定变化（用户 2026-11-29 确认）

| WT05 原决定 | 本任务改为 | 用户依据 |
| --- | --- | --- |
| 锁定、更多和横竖屏切换集中在顶栏 | 顶栏只留锁定和更多；切换移到控件栏右下角 | “很多播放器右下角都是全屏按钮 点一下就竖屏 再点一下就横屏” |
| 窄屏音量滑块移到“更多” | 所有宽度都不在控件栏放音量，统一在“更多” | “音量条没必要放在播放控件” |
| 一起看并列提供发弹幕和房间聊天，保留来电入口 | 阶段 B：房间左组为 [弹幕][说点什么…][聊天图标]，来电入口保留 | 确认画布方案：“可以” |

WT05 其余决定不变。

### D2 横竖屏切换与沉浸模式

**切换按钮**

| 项 | 规格 |
| --- | --- |
| key | `player-orientation-toggle`（沿用；测试辅助函数 `switchToPortrait` 依赖它） |
| tooltip | 竖屏时 `横屏播放`，横屏时 `竖屏播放`（沿用） |
| 图标 | 竖屏 `Icons.fullscreen`，横屏 `Icons.fullscreen_exit` |
| 外观 | M3 `IconButton`，`iconSize: 20`，`color: Colors.white.withValues(alpha: 0.75)`，不覆盖 `padding`、`constraints`（Android 布局 48×48） |
| 横屏位置 | 底栏第二行右组最后一个：[音轨][字幕][切换] |
| 竖屏位置 | 进度行最右，右缘贴屏幕右边 |
| 显示条件 | 横屏随底栏出现（`state.ready && !state.locked`），所以开播完成前横屏没有切换按钮，顶栏返回键照常可用；竖屏随进度行出现（`!state.locked`）；锁定时两种布局都不显示 |
| 点击 | 仍调用 `_toggleOrientation()`；只在 T8 增加“进入竖屏时关闭侧栏”，T9 增加“以聊天标签进入竖屏时清零未读”，其余逻辑不变 |

新增方法 `Widget _orientationButton({required bool portrait})` 生成该按钮，横竖屏共用。

**沉浸模式**（`SystemScreenOrientationService`）

| 调用 | 方向 | 系统栏 |
| --- | --- | --- |
| `lock(PlaybackOrientation.landscape)` | `[landscapeLeft, landscapeRight]` | `SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)` |
| `lock(PlaybackOrientation.portrait)` | `[portraitUp]` | `SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values)` |
| `restore()` | `[]` | 同上：`manual` + 全部 overlays |

- 先设方向，再设系统栏。两次调用各自 `try`，分别吞掉 `MissingPluginException` 与 `PlatformException`（与现有 `_set` 相同）；一个失败不跳过另一个。
- 恢复用 `manual` 加全部 overlays，不用 `edgeToEdge`。原因：
  - 应用启动时的默认状态就是显示全部系统栏，`manual` 加全部 overlays 回到这一状态（T5 真机核对其他页面布局不变）；
  - `edgeToEdge` 会让 Android 14 及以下的其他页面内容延伸到导航栏下面。
- 平台通道编码已按 SDK 源码核实（`packages/flutter/lib/src/services/system_chrome.dart`）：
  - 非 `manual` 模式发送 `'SystemChrome.setEnabledSystemUIMode'`，参数为 `mode.toString()`；
  - `manual` 发送 `'SystemChrome.setEnabledSystemUIOverlays'`，参数为字符串列表；
  - 方向发送 `'SystemChrome.setPreferredOrientations'`，参数为字符串列表。
- 换集复用 State，不会经过 `dispose → restore`，沉浸状态保持。
- 切后台、画中画返回后预期仍为沉浸（Flutter 嵌入层恢复时会重新应用系统栏设置），在 T5 真机核对，不预设结论。

### D3 音量

- `_playbackTools` 删除音量分支（`if (!portrait && MediaQuery.sizeOf(context).width >= 560) _volumeControl(controller)`）。
- `_openOptionsSheet` 始终传 `volumeControl`，去掉 `portrait || width < 560` 条件；`_OptionsSheet` 的“音量”行因此总是显示。`volumeControl` 是否改为非空必填由执行者决定。
- `_volumeControl` 本身保留，只在“更多”面板使用。手势调音量、音量增益、`PlayerGestureLayer` 都不变。

### D4 共用样式（规划选择）

**工具胶囊 `PlayerToolPill`**（`lib/ui/player_tool_pill.dart`）

| 属性 | 值 |
| --- | --- |
| 视觉高度 | 36 |
| 布局高度 | Android 48（可点击形态由 `TextButton` 的默认触控区补足；纯外观形态用上下各 6 的 `Padding` 补足） |
| 形状 | `StadiumBorder()` |
| 背景 | 激活 `Color(0x24FFFFFF)`；未激活（弹幕关闭）透明 |
| 前景 | 激活 `Colors.white`；未激活 `Colors.white.withValues(alpha: 0.7)`；可用 `foreground` 覆盖 |
| 水平内边距 | 12 |
| 图标 | 18；图标与文字间距 6（自建 `Row`，不用 `TextButton.icon` 的默认间距） |
| 文字 | `textTheme.labelLarge!.copyWith(fontSize: 14, fontWeight: FontWeight.w600)`，单行 |
| 固定宽度 | 可选；固定宽度时内容左对齐 |

参考实现（未运行，执行时按此落地，不改视觉参数）：

```dart
import 'package:flutter/material.dart';

/// 播放器工具行胶囊（MP-PC01 D4）：视觉高 36，Android 布局高 48。
class PlayerToolPill extends StatelessWidget {
  const PlayerToolPill({
    super.key,
    required this.label,
    this.icon,
    this.active = true,
    this.width,
    this.foreground,
    this.onPressed,
  });

  final String label;
  final IconData? icon;

  /// false：透明底、白 70% 前景（弹幕关闭态）。
  final bool active;

  /// 固定宽度；null 时随内容。固定宽度时内容左对齐。
  final double? width;

  /// 覆盖前景色（“说点什么…”用白 70%）。
  final Color? foreground;

  /// null 时只画外观并补足 48 布局高度，给 PopupMenuButton 当 child。
  final VoidCallback? onPressed;

  static TextStyle labelStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .labelLarge!
      .copyWith(fontSize: 14, fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final Color fg = foreground ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.7));
    final Color bg = active ? const Color(0x24FFFFFF) : Colors.transparent;
    final Alignment align =
        width == null ? Alignment.center : Alignment.centerLeft;
    final Widget text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: labelStyle(context).copyWith(color: fg),
    );
    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 6),
        ],
        // 横向滚动的工具行给的是无界宽度，只有固定宽度时才能用 Flexible。
        if (width == null) text else Flexible(child: text),
      ],
    );
    if (onPressed == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          height: 36,
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: align,
          decoration: ShapeDecoration(shape: const StadiumBorder(), color: bg),
          child: content,
        ),
      );
    }
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: Size(width ?? 0, 36),
        fixedSize: Size(width ?? double.infinity, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        backgroundColor: bg,
        foregroundColor: fg,
        alignment: align,
        visualDensity: VisualDensity.standard,
      ),
      child: content,
    );
  }
}
```

**工具行各控件**

| 控件 | 规格 |
| --- | --- |
| 弹幕开关 `player-danmaku-toggle` | `PlayerToolPill(key: …, icon: enabled ? Icons.speaker_notes : Icons.speaker_notes_off_outlined, label: '弹幕', active: enabled, onPressed: () => unawaited(controller.toggleDanmaku()))`；`enabled = state.danmakuSettings.enabled`；两种状态文字都是“弹幕” |
| 倍速 `player-rate-menu` | 仍是 `PopupMenuButton<double>`，tooltip、初始值、菜单项 `'${rate}x'`、回调全部不变；`child: PlayerToolPill(label: state.rate == 1.0 ? '倍速' : '${state.rate}x')` |
| 音轨 `player-track-menu` | 现有 `IconButton` 删掉 `padding: EdgeInsets.all(AppSpacing.xs)` 和 `constraints: BoxConstraints()`；保留 `iconSize: 20`、白 75%、`Icons.audiotrack` |
| 字幕 `player-subtitle-menu` | 仍是 `PopupMenuButton<int>`；子组件从 `Padding(all 4, Icon)` 改为 `SizedBox.square(dimension: 48, child: Center(child: <原图标，20，白 75%>))` |
| 切换 `player-orientation-toggle` | 见 D2 |
| 上一集、下一集 | 不变（`AppIconButton` size 34 / iconSize 18，Android 布局 48） |

间距：左组各组之间 8（`AppSpacing.sm`）；上一集与下一集之间 0；右组按钮之间 0。

### D5 横屏布局

**顶栏**：`_headerActions(portrait: false)` 返回 [锁定 40] 2 [更多 40]，删掉切换按钮。返回键、标题、`_DirectStatus`、渐变、内边距都不变。

**底栏第一行**（`_landscapeBottomBar`）

```text
Row(crossAxisAlignment: CrossAxisAlignment.end)
├─ SizedBox(height: 48) › Center › Text(position)    key: player-time-position
├─ SizedBox(width: 8)
├─ Expanded › _progressSlider(...)                   // 热力图（可选）+ 滑条
├─ SizedBox(width: 8)
└─ SizedBox(height: 48) › Center › Text(remaining)   key: player-time-remaining
```

- 文字样式沿用现有：`labelMedium`、白 90%、`FontFeature.tabularFigures()`。
- `position = formatPlaybackTime(shown)`。
- `remaining = total > Duration.zero ? '-${formatPlaybackTime(left)}' : '--:--'`；`left = total - shown`，为负时取 `Duration.zero`。
- 热力图对齐：
  - 新增常量 `static const double _progressTrackInset = 24;`；
  - `DanmakuHeatmap` 外包 `Padding(padding: EdgeInsets.symmetric(horizontal: _progressTrackInset))`；
  - `_playerSliderTheme()` 显式加 `overlayShape: const RoundSliderOverlayShape(overlayRadius: 24)`。Flutter 默认轨道左右内缩 max(overlay 半径, thumb 半径) = 24，显式固定后热力图与轨道严格对齐。

**底栏第二行** `_playbackTools(portrait: false)`

| 场景 | 左组（可横向滚动） | 右组 |
| --- | --- | --- |
| 剧集 | [上一集][下一集] 8 [弹幕] 8 [倍速] | [音轨][字幕][切换] |
| 电影 | [弹幕] 8 [倍速] | 同上 |
| 房间（阶段 A） | [发弹幕] 8 [房间聊天]，现有组件不改样式，间距由 4 改为 8 | 同上 |
| 房间（阶段 B） | 见 D8 | 同上 |

底栏渐变、外层内边距 LTRB(16, 8, 16, 4) 不变。800×600 时切换按钮右缘为 784。

**迷你进度**（仅横屏）

| 项 | 规格 |
| --- | --- |
| 位置 | 横屏 Stack 内、底栏之后：`Positioned(left: 0, right: 0, bottom: 0, height: 2)`，外包 `IgnorePointer` |
| 挂载条件 | `state.ready && !state.locked && state.duration > Duration.zero` |
| 显隐 | `AnimatedOpacity(key: Key('player-mini-progress'), opacity: _controlsVisible ? 0 : 1, duration: Duration(milliseconds: 200))`，与控件相反 |
| 底轨 | `ColoredBox(color: Colors.white.withValues(alpha: 0.22))` |
| 已播 | `Align(alignment: Alignment.centerLeft) › FractionallySizedBox(key: Key('player-mini-progress-played'), widthFactor: f) › ColoredBox(Colors.white.withValues(alpha: 0.92))`；`f = state.position.inMilliseconds / state.duration.inMilliseconds`，限制在 0–1；使用 `state.position`，不跟拖动中的值 |

不用 `LinearProgressIndicator`：M3 新样式带分段间隙和端点，外观不可控。

### D6 竖屏布局

**顶栏** `_portraitTopBar`

```text
[返回 36] 8 [标题 Expanded] [锁定 34] 8 [更多 34]
```

- `_headerActions` 返回 [锁定, `SizedBox(width: portrait ? AppSpacing.sm : AppSpacing.xxs)`, 更多]。
- `actionsWidth = 2 * button + AppSpacing.sm`（= 76），删掉旧的 `gap` 常量；`titleSpace` 公式和 `FittedBox` 回退逻辑不变。

**房间等待提示进标题位**

- 把 `_watchStatusBar` 里的胶囊抽成 `Widget _watchStatusPill(WatchSyncPhase phase)`：视觉、key `watch-sync-status`、`Semantics(liveRegion: true)`、外层 `IgnorePointer` 全部不变。
- 新增 `WatchSyncPhase? get _watchPhase`：没有 coordinator 时为 `WatchSyncPhase.loading`，否则为 `coordinator.phase`（与现有逻辑一致）。
- 竖屏：
  - `widget.watchRoomId != null && _controlsVisible && _watchPhase != null` 时，`_portraitTopBar` 的标题位显示胶囊（替换标题或 Logo），`Align(alignment: Alignment.centerLeft, heightFactor: 1)`；
  - `_portraitBody` 里独立的 `_watchStatusBar` 在原有 `widget.watchRoomId != null` 之外，再要求 `!(chrome && _controlsVisible)` 才挂载，并传 `chromeVisible: false`（即 `top: 8` 居中）；
  - 任一时刻树里只有一个 `watch-sync-status`。
- 横屏不变：控件显示时 `top: 52`，隐藏时 `top: 8`。

**顶部提示条**：`_portraitNotices` 里的续播提示 `player-resume-hint` 外包 `_fade(...)`，随控件淡出；字幕提示 `player-subtitle-notice` 不淡出（保持现状）。位置 `Positioned(left: 52, right: 8, top: 46)` 不变。

**进度行** `_portraitDock`

```text
Container(key: player-portrait-dock, color: Colors.black,
          padding: EdgeInsets.fromLTRB(12, 0, 0, 0))
└─ SizedBox(height: 48) › Row
   ├─ Text(position)          key: player-portrait-time
   ├─ SizedBox(width: 8)
   ├─ Expanded › WaveProgressBar(key: player-progress, …)   // 默认高 28，回调不变
   ├─ SizedBox(width: 8)
   ├─ Text(remaining)         key: player-portrait-remaining
   └─ _orientationButton(portrait: true)
```

- 文字样式沿用 `labelSmall`、白 90%、等宽数字；`position`、`remaining` 规则同 D5。
- 不再包 `_fade`，常驻。

**工具行**：普通播放和房间播放都不再包 `_fade`。右组为 [音轨][字幕]（切换按钮在进度行）。左组同 D5 表。锁定时进度行和工具行仍整体移除（`if (chrome)` 不变）。

### D7 房间消息显示规则（阶段 B）

**房间聊天可用** = `client.room?.roomId == widget.watchRoomId && client.room?.chatEnabled == true`。不可用时：

- 不显示“说点什么…”、聊天按钮、侧栏、房间消息层；
- 竖屏不显示标签行，直接显示原信息区；
- 侧栏若开着则关闭；
- 弹幕开关照常显示（它控制片源弹幕，与房间聊天无关）。

**显示方式** `enum WatchChatDisplay { flow, fly, badge }`

| 方式 | 菜单文案 | 横屏 | 竖屏 |
| --- | --- | --- | --- |
| `flow` | 消息流 | 视频左下角消息流 | 视频上不显示（聊天标签本身就是消息流） |
| `fly` | 飘屏 | 视频顶部两条轨道 | 同横屏 |
| `badge` | 只显示角标 | 视频上不显示；聊天按钮显示未读数 | 视频上不显示；“聊天”标签显示未读数 |

- 状态放在 `WatchTogetherClient.chatDisplay = ValueNotifier<WatchChatDisplay>(WatchChatDisplay.flow)`，取代 `showChat`。只在内存里，跟随 client 生命周期，默认消息流。
- 片源弹幕下移：`DanmakuOverlay(topInset: 房间聊天可用 && display == fly ? 60 : 0)`。横竖屏一致，与侧栏开关无关，避免开关侧栏时片源弹幕跳动。
- 自己发的消息：名字显示为“我”，从不计入未读。
- **未读**：收到他人消息时，如果“消息当前在屏”为假，未读 +1。
  - 横屏：在屏 = 侧栏打开，或 `display != badge`；
  - 竖屏：在屏 = 当前是“聊天”标签，或 `display == fly`。
- **清零**：打开侧栏、点选“聊天”标签、以“聊天”标签状态进入竖屏（此时消息就在眼前）时清零。进入横屏、切换显示方式不清零。
- **角标**：Flutter `Badge`，`isLabelVisible: unread > 0`，文字 `unread > 99 ? '99+' : '$unread'`。
- 消息流和飘屏用墙钟计时，视频暂停时照常出现和消失；锁定界面时照常显示。
- 侧栏打开时，消息流和飘屏都不显示（侧栏里能看到消息）；打开期间到达的消息事后不补播。
- 切换显示方式时，清空正在显示的消息流和飘屏队列。
- **来电**：
  - 横屏控件隐藏时左上角的来电提示（现有 `WatchChatButton(compact: true, controlsVisible: false)`，横屏 Stack `left: 12, top: 54`）样式和出现条件不变，点击改为打开侧栏；
  - 横屏控件显示时，底栏聊天按钮在任何非 idle 通话阶段变成带文字的胶囊（D8）；
  - 竖屏在工具行弹幕开关后显示同一胶囊，只在非 idle 通话阶段出现，点击选中“聊天”标签。

### D8 房间消息视觉与组件（阶段 B）

**成员配色**（`lib/ui/watch_room_chat.dart` 顶层）

```dart
const List<Color> watchMemberPalette = <Color>[
  Color(0xFF5DCAA5), Color(0xFFF0997B), Color(0xFFAFA9EC),
  Color(0xFFEF9F27), Color(0xFF85B7EB), Color(0xFFED93B1),
];

/// 32 位 FNV-1a，按 UTF-16 code unit 计算，对色板长度取模。
int watchMemberColorIndex(String memberId) {
  var h = 0x811C9DC5;
  for (final int c in memberId.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h % watchMemberPalette.length;
}

Color watchMemberColor(String memberId) =>
    watchMemberPalette[watchMemberColorIndex(memberId)];
```

校验向量（本轮用 Python 按同一算法核算）：`'a'` → 4（hash `0xe40c292c`），`'self'` → 1，`'other'` → 3，`'m1'` → 3，`'m2'` → 2，`'member-3'` → 5。

**文本格式**

| 位置 | 格式 | 样式 |
| --- | --- | --- |
| 视频上（消息流、飘屏） | `名字：内容`（全角冒号） | `Text.rich`：名字 span 用成员色、`w600`；内容 span 白色 |
| 列表（侧栏、竖屏聊天、大厅面板） | `名字  内容`（两个半角空格） | `Text.rich`：名字 span 用成员色、`w600`；内容 span 继承当前文字样式（大厅可能是浅色主题，不能写死白色） |

自己的名字显示为“我”，颜色仍按自己的 memberId 取。

**消息流**（横屏）

| 项 | 规格 |
| --- | --- |
| key | `watch-message-flow`；`display == flow` 时容器始终存在，没有消息时为空 |
| 位置 | `AnimatedPositioned(left: 12, bottom: b, duration: 200ms)`；`h = max(84, 视频区高度 × 0.24)`；`b = 控件显示 ? max(124, h) : h`；控件显示 = `_controlsVisible && state.ready && !state.locked` |
| 宽度 | 最大为视频区宽度 × 0.4 |
| 指针 | `IgnorePointer` |
| 排列 | `Column(crossAxisAlignment: start, mainAxisSize: min)`，旧的在上、新的在下，条目间距 4 |
| 数量 | 最多 3 条；第 4 条到达时最旧一条立即移除（无动画） |
| 进入 | 250ms 淡入，同时自下方 6dp 上移，曲线 `Curves.easeOutCubic` |
| 退出 | 停留满 6 秒后 300ms 淡出，再移除 |
| 条目外观 | 背景 `Color(0x8C000000)`，圆角 12，内边距 h10 v4，13sp，最多 2 行，超出省略 |

**飘屏**

| 项 | 规格 |
| --- | --- |
| 轨道 | 两条，`top: 8` 和 `top: 34`（相对视频区） |
| 文字 | 15sp、`FontWeight.w600`、单行 |
| 外观 | 背景 `Color(0x66000000)`，1dp 成员色描边，圆角 10，内边距 h8 v2 |
| 速度 | 匀速 `v = 视频区宽度 W / 6 秒`；从右缘外（x = W）进入，完全离开左缘（x = −条目宽）后移除 |
| 选轨 | 优先轨道 0；某轨道最后一条的右缘 ≤ W − 24 时，该轨道可以放下一条 |
| 排队 | 两条轨道都不可用时进入等待队列，不丢弃；队列已有 20 条时，先丢最旧的等待项再入队 |
| 测宽 | 新条目宽度用 `TextPainter` 按同一样式测量，加上内边距和描边 |
| 指针 | `IgnorePointer` |

**片源弹幕 `topInset`**（`DanmakuOverlay`）

- 新增 `final double topInset;`，默认 0。
- `_areaHeight = max(0, (fullArea ? h : h * 0.5) - topInset)`；`_laneCount` 公式不变（至少 1 条）。
- 滚动弹幕（`_positioned` 最后一行）和顶部固定弹幕（mode 5）的 `top` 加上 `widget.topInset`；底部固定弹幕（mode 4）不变。
- `didUpdateWidget` 里 `topInset` 变化与 `fullArea` 变化一样调用 `_applyCapacity()`。

**横屏房间工具行**（左组）

```text
[弹幕 player-danmaku-toggle] 8 [说点什么… watch-compose] 8 [聊天 watch-chat-toggle]
```

- 弹幕开关与普通播放同一实现（D4）。
- `WatchComposeButton`（key `watch-compose`）：
  - `PlayerToolPill(label: '说点什么…', width: 200, foreground: Colors.white.withValues(alpha: 0.7), onPressed: 打开快速输入)`，无图标；
  - 快速输入沿用现有底部弹窗（`_MessageInput(quick: true)`，送达后关闭）；
  - 侧栏打开时不显示（侧栏底部已有输入框）。
- `WatchChatToggle`（key `watch-chat-toggle`）：
  - idle：48dp `IconButton`，图标 `Icons.chat_bubble_outline`（侧栏打开时 `Icons.chat_bubble`），`iconSize: 22`，白色，tooltip `房间聊天`；
  - 其他通话阶段：`PlayerToolPill(icon: Icons.call, label: <现有阶段文案>)`，文案为 语音来电 / 等待接听 / 语音连接中 / 通话中；
  - 两种形态都包 `Badge`（D7 规则）；key 由组件内部加在可见时最外层的 `Badge` 上；
  - `showIdle: false` 且处于 idle 时返回 `SizedBox.shrink()`，树里没有这个 key；
  - 横屏点击切换侧栏开关。

**竖屏房间工具行**：左组 `[弹幕] 8 [WatchChatToggle(showIdle: false)]`，后者只在非 idle 通话阶段出现，点击选中“聊天”标签；右组 [音轨][字幕]。

**横屏聊天侧栏**

| 项 | 规格 |
| --- | --- |
| 宽度 | `clamp(可用宽度 × 0.38, 300, 420)`；800 宽时为 304，视频区剩 496 |
| 布局 | 房间横屏 body 改为 `Row[Expanded(原横屏 Stack), AnimatedContainer(key: watch-chat-panel, width: 打开 ? 宽度 : 0, duration: 250ms, curve: Curves.easeOutCubic, color: Color(0xFF17191D))]`；普通播放不加 `Row` |
| 内容 | 只在打开时构建，外包 `ClipRect › OverflowBox(alignment: Alignment.centerLeft, minWidth: 宽度, maxWidth: 宽度)`，动画中不溢出 |
| 主题 | 外包 `Theme(data: buildAppTheme(Brightness.dark))` |
| 页头 | `Padding(LTRB(16, 8, 4, 0))`：标题 `房间聊天 · N 人`（N = `room.members` 中 `connected` 的人数；N 为 0 时只显示 `房间聊天`），16sp、w600、白色、单行省略；`WatchChatDisplayMenu`；关闭按钮 `IconButton(key: watch-chat-close, icon: Icon(Icons.close), tooltip: '关闭', color: Colors.white)` |
| 主体 | 语音行（沿用 `_ChatPanel` 的 `voiceControls`，仅 Android 且 `room.voiceEnabled`）；倒序消息列表（水平内边距 16，条目上下 3）；底部内联 `_MessageInput`（非 quick） |
| 键盘 | 整体底部加 `MediaQuery.viewInsetsOf(context).bottom` 内边距（房间播放的 Scaffold 不随键盘缩放） |
| 紧凑 | 沿用现有规则：可用高度 < 200 时隐藏页头、语音行和语音错误 |

- 打开：点 `watch-chat-toggle`，或横屏控件隐藏时点左上角来电提示。打开时未读清零。
- 关闭：
  - 页头关闭按钮；
  - 再次点 `watch-chat-toggle`；
  - 系统返回：先关侧栏，不离开页面；
  - 切到竖屏：自动关闭。
- 关闭时调用 `FocusManager.instance.primaryFocus?.unfocus()`。
- 侧栏打开时，房间消息层和“说点什么…”都不显示。

**显示方式菜单** `WatchChatDisplayMenu`（key `watch-chat-display`）

- `PopupMenuButton<WatchChatDisplay>`，tooltip `房间消息显示方式`。
- child：`SizedBox(height: 48) › Padding(horizontal: 8) › Row(mainAxisSize: min)[Text(当前文案, 13sp, 白 80%), Icon(Icons.arrow_drop_down, size: 18, 白 80%)]`。
- 菜单项用 `CheckedPopupMenuItem`，顺序 flow、fly、badge，文案 消息流 / 飘屏 / 只显示角标，当前值打勾；选中即写 `client.chatDisplay.value`。

**竖屏标签**（房间聊天可用时，替换 `Expanded(child: _portraitInfoPanel(...))`）

```text
Expanded › Column
├─ SizedBox(height: 48) › Row
│  ├─ 标签「聊天 · N 人」   key: watch-tab-chat（外包 Badge）
│  ├─ 标签「详情」          key: watch-tab-info
│  ├─ Spacer
│  └─ WatchChatDisplayMenu
├─ Divider(height: 1, thickness: 1, color: Color(0x1AFFFFFF))
└─ Expanded › 选中聊天 ? WatchChatPane : _portraitInfoPanel(...)
```

- 标签：`InkWell` 内 `Padding(horizontal: 16)`，文字 14sp；选中时白色 w600，文字下方 2dp `colorScheme.primary` 下划线（与文字同宽）；未选中白 55%、w400。
- “聊天”标签文字 `聊天 · N 人`（N 为 0 时 `聊天`）。
- 默认选中“聊天”；切换横竖屏保留所选标签。

**竖屏聊天** `WatchChatPane`：语音行（同侧栏）+ 倒序消息列表 + 底部输入条。

| 输入条 `watch-pane-compose` | 规格 |
| --- | --- |
| 尺寸 | 高 40，圆角 20，背景 `Color(0x1AFFFFFF)`，外边距 LTRB(12, 8, 12, 12)，内边距 h16 |
| 内容 | 左侧 `说点什么…`（14sp，白 60%），右侧 `Icons.send`（20，白 60%，仅装饰） |
| 点击 | 整条可点，打开与 `watch-compose` 相同的快速输入弹窗 |

**文案变化**（T10 执行）：`_MessageInput` 提示 `发条房间弹幕` → `说点什么…`；发送按钮 tooltip `发送弹幕` → `发送`。其他文案（房间已结束、正在重新连接…、错误提示）不变。

**视频 Stack 层级**（横竖屏一致）：`controller.surface` → `DanmakuOverlay` → 房间消息层 → `PlayerGestureLayer` → 其余现有层。删除 `WatchLiveDanmaku` 及两处使用。

**组件清单**（都在 `lib/ui/watch_room_chat.dart`）

| 组件 | 职责与接口 |
| --- | --- |
| `WatchRoomMessages`（`ChangeNotifier`） | `WatchRoomMessages(WatchTogetherClient client, {required bool Function() isOnScreen})`；订阅 `client.liveChat`；他人消息到达且 `isOnScreen()` 为假时 `unread += 1` 并通知；`markRead()` 清零；自己的消息不计数；`dispose` 取消订阅 |
| `WatchRoomMessageLayer` | 参数 `client`、`display`、`chromeVisible`；自行订阅 `liveChat`，管理消息流与飘屏的计时和动画；`display == badge` 时什么都不画；`display` 变化时清空；`dispose` 取消所有计时器和订阅 |
| `WatchComposeButton` | 参数 `client`、`roomId`；房间聊天不可用时返回 `SizedBox.shrink()` |
| `WatchChatToggle` | 参数 `client`、`roomId`、`messages`、`onPressed`、`open`（默认 false）、`showIdle`（默认 true） |
| `WatchChatPanel` | 横屏侧栏内容；参数 `client`、`roomId`、`onClose` |
| `WatchChatPane` | 竖屏“聊天”标签内容；参数 `client`、`roomId` |
| `WatchChatDisplayMenu` | 参数 `client` |
| `watchMemberPalette`、`watchMemberColorIndex`、`watchMemberColor`、`watchChatDisplayLabel` | 配色与菜单文案 |

- 新增内部 `_RoomChatBody`（语音行、列表、可选内联输入、紧凑规则），供 `WatchChatPanel`、`WatchChatPane` 和 T10 之后的大厅 `_ChatPanel` 共用。
- `WatchChatButton` 新增可选参数 `VoidCallback? onOpen`：非空时点击调用它，不弹底部面板；大厅页不传，行为不变。
- 大厅 `_ChatPanel` 的连带变化（T10）只有两处：去掉眼睛开关（它控制的播放页覆盖层已被显示方式菜单取代）；消息行改用共用的着色行。标题（18sp）、高度约束、关闭按钮、语音行不变。

### D9 必须保留

- 中间三键尺寸与位置：竖屏 44/28、56/40、44/28；横屏 56/34、72/54、56/34。
- 返回键、标题、Logo、`_DirectStatus`（`null` 显示“直连状态未确认”，契约 §10.9 f）。
- 跳过片头/片尾按钮位置（横屏 `right: 12, bottom: 140`；竖屏 `_portraitSkipBar`）、“接下来”卡片位置。
- 手势层、锁定与解锁、画中画、开播加载、S79 开播时隐藏控件。
- “更多”面板其余内容和顺序；字幕边距计算（`_syncSubtitleMargin` 等）。
- 片源弹幕外观和全部设置项（只新增 `topInset`）。
- 大厅页 `WatchChatButton`（`lib/features/watch_together/watch_together_page.dart:282`）。
- `_MessageInput` 的失败提示与“送达后才关闭”。
- 房间内倍速固定 1x，没有按住加速。

### D10 已比较并否决 / 不在本次

| 方案 | 结论与原因 |
| --- | --- |
| 拆分房间聊天与弹幕的协议 | 不做：需要改服务端并部署，属于另行授权的公网服务操作 |
| 横屏聊天沿用底部弹窗 | 否决：弹窗最高占屏 86%，几乎盖住画面 |
| 竖屏聊天标签内直接放输入框 | 否决：房间播放 `resizeToAvoidBottomInset: false`，键盘会盖住输入框；改用快速输入弹窗 |
| 常驻“已同步 · N 人”提示 | 不在本次 |
| 桌面窗口全屏 | 不在本次：没有 `window_manager` 依赖，S77 只切换布局 |
| 音量弹出层、跳过倒计时、双击快进、章节刻度、拖动预览 | 不在本次 |

### D11 key 清单

| 状态 | key |
| --- | --- |
| 沿用 | `player-orientation-toggle`、`player-portrait-dock`、`player-portrait-time`（语义改为只显示已播）、`player-progress`、`player-rate-menu`、`player-danmaku-toggle`、`player-track-menu`、`player-subtitle-menu`、`player-quick-lock`、`player-options-menu`、`watch-sync-status`、`danmaku-heatmap`、`player-volume`（只在“更多”面板） |
| 阶段 A 新增 | `player-time-position`、`player-time-remaining`、`player-portrait-remaining`、`player-mini-progress`、`player-mini-progress-played` |
| 阶段 B 新增 | `watch-message-flow`、`watch-compose`、`watch-chat-toggle`、`watch-chat-panel`、`watch-chat-close`、`watch-chat-display`、`watch-tab-chat`、`watch-tab-info`、`watch-pane-compose` |

## 5. 实现步骤

### 5.1 分工、波次与写入归属

| 角色 | 负责 |
| --- | --- |
| 主控 | 维护本文件和执行记录；每个波次结束时核对差异、跑全量门禁；真机、macOS 和双机验证；用户交付 |
| 专家 A（播放页） | T1、T3、T4、T8、T9、T10 |
| 专家 B（平台与房间组件） | T2、T6 |
| 专家 C（弹幕层） | T7 |
| 验证专家 | T5、T11 的新增测试组、探针截图、门禁复跑 |

| 波次 | 内容 | 启动条件 |
| --- | --- | --- |
| 1 | T1（A）与 T2（B）并行 | 开工准备完成（见 5.2） |
| 2 | T3 → T4（A），与 T6（B）、T7（C）并行 | T1 已新建 `lib/ui/player_tool_pill.dart`（T6 依赖它） |
| 3 | T5 | 波次 2 全部完成，主控全量门禁通过 |
| 4 | T8 → T9 → T10（A，串行） | T5 完成；T6、T7 已交付 |
| 5 | T11 | T10 完成 |

| 文件 | 波次 1–2 | 波次 3 | 波次 4 | 波次 5 |
| --- | --- | --- | --- | --- |
| `player_page.dart` | A | 只读 | A | 只读（需修复时交回 A） |
| `player_page_test.dart` | A | 验证专家，只新增 PC01 用例（新组，外加 `danmaku (S17)` 组内一条） | A | 同上 |
| `player_tool_pill.dart` | A（T1 新建后冻结） | 只读 | 只读 | 只读 |
| `screen_orientation.dart` 与其新测试 | B | 只读 | 只读 | 只读 |
| `watch_room_chat.dart`、`models.dart`、`watch_together_client.dart`、`watch_room_chat_test.dart` | B（T6，只新增） | 只读 | A（T8–T10） | 只读 |
| `danmaku_overlay.dart` 与其测试 | C | 只读 | 只读 | 只读 |
| 本计划文件 | 主控 | 主控 | 主控 | 主控 |

- 并行专家在同一工作树里只跑自己文件的测试；全量门禁只由主控在波次结束时跑，避免同时运行 `flutter test` 互相等锁。
- 阶段 B 的组件先“只新增、不切换”（T6），由 T8–T10 一次性接入并删除旧组件。这样波次 2 的并行工作不会改变阶段 A 交付时的用户界面。
- subagent 策略：每一步改动都集中在一两个文件，且同一文件内修改相互依赖，各专家亲自完成，不再拆子 agent。验证专家亲自生成截图和复跑门禁。

### 5.2 开工准备（主控）

1. 在工作树核对：分支 `fix/20261129-mp-pc01-player-controls-layout`，HEAD `4be4e8f`（或用户已授权的新基线），工作区只有未跟踪探针，计划版本为本文件 r1。
2. 按附录 A 用探针生成实施前截图到 `<临时目录>/probe-before/`。
3. 把探针移出 `test/`（附录 A）。之后每次截图时再临时放回。

### Step 1（T1）：切换按钮移到右下角，音量移出控件栏，新增共用工具胶囊

**负责人**：专家 A。
**文件与入口**：`player_page.dart` 的 `_headerActions`、`_portraitTopBar`、`_playbackTools`、`_portraitDock`、`_openOptionsSheet`；新建 `lib/ui/player_tool_pill.dart`；`test/app/player_page_test.dart`。
**输入与依赖**：D2 切换按钮、D3、D4 胶囊参考实现、D6 顶栏。可以直接开始。

实现要点：

1. 新建 `lib/ui/player_tool_pill.dart`，内容按 D4 参考实现。本步只新增，不接入；写完即冻结，T3 和 T6 共用。
2. `_headerActions` 删除切换按钮，返回 [锁定, `SizedBox(width: portrait ? AppSpacing.sm : AppSpacing.xxs)`, 更多]。
3. `_portraitTopBar`：`actionsWidth = 2 * button + AppSpacing.sm`，删掉 `gap`。
4. 新增 `_orientationButton({required bool portrait})`（D2 外观）：
   - 横屏放进 `_playbackTools` 右组末尾（`!portrait` 时）；
   - 竖屏放进 `_portraitDock` 的 `Row` 末尾，dock 右内边距改为 0。dock 的其余重排留到 T4。
5. `_playbackTools` 删除音量分支；`_openOptionsSheet` 始终传 `volumeControl`（D3）。
6. 测试更新：
   - L790 `pins the video box to the top with the full overlay`：从“视频内”的 key 列表移除 `player-orientation-toggle`；新增断言它是 `player-portrait-dock` 的后代，且 `right` ≈ 400。
   - L830 `the top bar round actions are uniform and right-aligned`：keys 改为 [`player-quick-lock`, `player-options-menu`]；保留 34×34 和同顶断言；新增 `rects[1].left - rects[0].right` ≈ 8；`rects.last.right` ≈ 392。
   - L2870 `the volume slider is scaled for the engine`：先 `openOptions(tester)`，`ensureVisible` 后在面板内拖动 `player-volume`；断言不变。
   - L3360 `the single-row control bar fits the options button`：`player-volume` 改为 `findsNothing`；测试名改为 `the single-row control bar fits without a volume slider`。
   - L3377 `the options sheet opens forced-dark from the control bar`：新增 `find.text('音量')` 与 `find.byKey(const Key('player-volume'))` 各 `findsOneWidget`。

**分派方式**：专家 A 亲自完成；改动集中在 `player_page.dart` 的相邻函数，不拆。
**完成检查**：`flutter test test/app/player_page_test.dart` 全部通过；S77 组（L1699–1800）和 L1626 的连播用例不改即通过——若失败，先核对是否在开播完成前断言了横屏切换按钮（D2：开播前横屏没有切换按钮），不改 D2。800×600 横屏下切换按钮右缘为 784。

### Step 2（T2）：横屏沉浸，回竖屏或离开时恢复系统栏

**负责人**：专家 B。
**文件与入口**：`lib/core/device/screen_orientation.dart`；新建 `test/core/device/screen_orientation_test.dart`。
**输入与依赖**：D2 沉浸模式表。可以直接开始，与 T1 并行（不同文件）。

实现要点：

1. `lock` 和 `restore` 依次调用 `_setOrientations(...)`、`_setSystemUi(...)` 两个私有方法，各自 `try`，分别吞掉两种异常。
2. 更新类注释：说明横屏隐藏系统栏，竖屏和 `restore` 恢复。
3. 接口不变：`ScreenOrientationService` 的两个方法签名不变，`FakeScreenOrientationService` 不动。
4. 新测试用 `TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, …)` 记录 `MethodCall`，`tearDown` 里清除：

   | 调用 | 期望的 `(method, arguments)` 序列 |
   | --- | --- |
   | `lock(landscape)` | `('SystemChrome.setPreferredOrientations', ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'])`，`('SystemChrome.setEnabledSystemUIMode', 'SystemUiMode.immersiveSticky')` |
   | `lock(portrait)` | `('SystemChrome.setPreferredOrientations', ['DeviceOrientation.portraitUp'])`，`('SystemChrome.setEnabledSystemUIOverlays', ['SystemUiOverlay.top', 'SystemUiOverlay.bottom'])` |
   | `restore()` | `('SystemChrome.setPreferredOrientations', [])`，`('SystemChrome.setEnabledSystemUIOverlays', ['SystemUiOverlay.top', 'SystemUiOverlay.bottom'])` |

   另加两个用例：handler 对每次调用都抛 `PlatformException(code: 'refused')`，以及都抛 `MissingPluginException()`。两种情况下 `lock` 和 `restore` 都正常完成，且两次调用都被尝试（记录到 2 条）。

**分派方式**：专家 B 亲自完成；单文件小改动，不拆。
**完成检查**：`flutter test test/core/device/screen_orientation_test.dart` 通过；`player_page_test.dart` 不受影响（页面测试用假件）。

### Step 3（T3）：横屏底栏样式统一与迷你进度

**负责人**：专家 A（T1 之后）。
**文件与入口**：`player_page.dart` 的 `_rateMenu`、`_playbackTools`、`_trackControl`、`_subtitleControl`、`_landscapeBottomBar`、`_progressSlider`、`_playerSliderTheme`、`_body()` 横屏 Stack；测试。
**输入与依赖**：D4、D5。依赖 T1 的 `PlayerToolPill`。

实现要点：

1. 弹幕开关、倍速改为 D4 的 `PlayerToolPill` 形态；音轨、字幕按 D4 调整。
2. 左组间距按 D5 表：剧集在下一集之后 8；弹幕与倍速之间 8；房间两个现有组件之间 8。
3. 第一行改为 D5 结构；热力图左右内缩 24；滑条主题加 `overlayShape`。
4. 横屏 Stack 在底栏之后加迷你进度（D5）。
5. 测试更新：
   - L1802 `the toolbar rate menu drives playback at each selected speed`：`expect(find.text('1.0x'), findsOneWidget)` 改为 `expect(find.text('倍速'), findsOneWidget)`；循环和末尾 `2.0x` 断言不变。
   - L677 `controls auto-hide after idle and a tap brings them back`：两处遍历 `AnimatedOpacity` 时，排除 key 为 `player-mini-progress` 的那个（它与控件相反，是本次有意设计），写法 `find.byWidgetPredicate((w) => w is AnimatedOpacity && w.key != const Key('player-mini-progress'))`；另加断言：隐藏后它的 `opacity` 为 1，点开后为 0。

**分派方式**：专家 A 亲自完成。
**完成检查**：`flutter test test/app/player_page_test.dart` 通过；探针横屏 `movie`、`episode`、`room` 场景（小米 10 档）的输出里没有 `OVERLAP` 行。

### Step 4（T4）：竖屏常驻行、进度行拆分、等待提示进标题位

**负责人**：专家 A（T3 之后）。
**文件与入口**：`player_page.dart` 的 `_portraitBody`、`_portraitDock`、`_portraitTopBar`、`_portraitNotices`、`_watchStatusBar`；测试。
**输入与依赖**：D6。

实现要点：

1. `_portraitBody`：进度行和工具行去掉 `_fade`（普通和房间播放都去），保留 `if (chrome)`。
2. `_portraitDock` 改为 D6 结构。
3. `_portraitNotices` 的续播提示包 `_fade`。
4. 抽出 `_watchStatusPill` 与 `_watchPhase`；竖屏按 D6 让胶囊在控件显示时进标题位，独立胶囊只在控件隐藏或锁定时挂载。横屏调用不变。
5. 测试准备（内容都不变，只挪位置，供 T5、T8、T9 的新用例复用）：
   - 把 `portrait player (S78)` 组里的 `portraitSurface(WidgetTester tester, Size size)`、`episodeItem()` 两个函数提升到 `main()` 顶层；
   - 把 L436 用例里的 `const WatchRoom(...)` 字面量提取为文件级常量 `const WatchRoom waitingRoom = WatchRoom(...)`，放在 `runtime` 常量附近；L436 改为 `RoomOnlyWatch(waitingRoom)`。
6. 测试更新：
   - L967 `hangs a two-row dock off the video edge`：`find.text('00:00 / 01:30:00')` 改为 `player-portrait-time` 的文字 `00:00`、`player-portrait-remaining` 的文字 `-01:30:00`；dock 的后代应包含 `player-portrait-time`、`player-progress`、`player-portrait-remaining`、`player-orientation-toggle`；新增 dock 高度为 48。
   - L436 `the waiting bar stays inside the video in both layouts`：竖屏部分新增 `watch-sync-status` 恰好一个，且其 `bottom` ≤ `player-play-toggle` 的 `top`；原有“中心在视频内”的断言保留。横屏部分和 `发弹幕`、`房间聊天` 断言在阶段 A 保持不变。
   - L1418 `the portrait chrome auto-hides and a tap restores it` 不需要改：进度行和工具行不再有 `AnimatedOpacity`，续播提示（若存在）随控件变化。

**分派方式**：专家 A 亲自完成。
**完成检查**：同上测试通过；探针竖屏 `room waiting` 场景在两档里胶囊与播放键不重叠。

### Step 5（T5）：阶段 A 验证与交付体验

**负责人**：验证专家负责新增测试组、截图和门禁复跑；主控负责真机、macOS、执行记录和交付。
**输入与依赖**：T1–T4、T6、T7 完成（T6、T7 只新增，不影响界面），主控全量门禁已通过。

1. 在 `player_page_test.dart` 末尾新增 `group('control layout (PC01)', …)`。剧集条目用 `episodeItem()`（剧集条目不在房间里时总会显示上一集、下一集两个按钮，只是可用状态不同）；横屏用测试默认的 800×600 画面（不调用 `portraitSurface`，与现有横屏用例一致）；竖屏用例先 `portraitSurface(tester, size)`，再 `pumpPlayer(tester, legacyRoute: true, …)`，最后 `switchToPortrait(tester)`，与 S78 组一致。两个辅助函数和 `waitingRoom` 都由 T4 提升到顶层：
   - a. 横屏 800×600、剧集条目：
     - 工具行每个按钮（上一集、下一集、弹幕、倍速、音轨、字幕、切换）宽高都 ≥ 48；
     - 两两矩形不重叠（`Rect.overlaps` 为假）；
     - 下一集到弹幕、弹幕到倍速的间距为 8（±0.5）；
     - 切换按钮是最右的一个，`right` ≈ 784；
     - `player-volume` 为 `findsNothing`。
   - b. 竖屏 400×800 与 360×780：
     - dock 高 48；切换按钮在 dock 内，`right` ≈ 屏宽；
     - 等 4 秒自动隐藏后，`player-subtitle-menu` 与 `player-orientation-toggle` 仍可命中（`hitTestable()` 找到）；点切换按钮能回到横屏；
     - 400×800、剧集条目、倍速设为 1.25x 后，工具行左组 `SingleChildScrollView` 的 `position.maxScrollExtent == 0`；
     - 360×780 无溢出异常（`tester.takeException()` 为 null）。
   - c. 有弹幕时，`danmaku-heatmap` 的左右边各比 `player-progress` 内缩 24（±0.5）。这条放进 `danmaku (S17)` 组，测试名带 `(PC01)` 后缀：它要用组内的 `enabledStore()`、`matchedService()`，打开方式照抄 L3915 的 S44 用例。
   - d. 迷你进度：控件显示时 `opacity` 为 0；等自动隐藏后为 1；`engine.emit(const PlaybackSnapshot(position: Duration(minutes: 45), duration: Duration(minutes: 90)))` 并 `pump` 后，`player-mini-progress-played` 宽度为视频区宽度的 50%（±1）。
   - e. 房间等待（竖屏 400×800 与 360×780；`final watch = RoomOnlyWatch(waitingRoom)`，`addTearDown(watch.dispose)`，用 `pumpPlayer(tester, legacyRoute: true, room: 'room', watchTogether: watch)` 打开后 `switchToPortrait`，与 L436 一致）：`watch-sync-status` 恰好一个，底边 ≤ `player-play-toggle` 顶边；等控件自动隐藏后仍恰好一个，`top` ≈ 视频顶 + 8。
   - f. 时长未知：用不带 `runTimeTicks` 的 `MediaItem(id: 'item-1', name: '测试影片', type: 'Movie')` 打开，`player-time-remaining` 显示 `--:--`，且 `player-mini-progress` 为 `findsNothing`。
2. 探针截图：按附录 A，生成小米 10 档与小屏档、横竖屏、`movie`/`episode`/`room`/`room waiting`/`episode hidden`/`episode x1.3` 场景截图到 `<临时目录>/probe-after-a/`，与 `probe-before` 逐张对照，输出中没有 `OVERLAP` 行。截图后把探针移回临时目录。
3. 主控跑附录 B 门禁四步，全部通过。
4. 真机（主控）：按附录 B 构建 release 包，安装到用户的小米 10 与一加 Ace 5（以 `adb devices` 实际连接为准），检查：
   - 横竖屏往返各 3 次：横屏系统栏隐藏，边缘滑动临时呼出后自动收起；回竖屏和离开播放页后系统栏恢复；媒体库、设置页布局与改动前一致；
   - 横屏切后台再回来、进画中画再回来，仍是沉浸；
   - 刘海或挖孔区域没有遮挡控件；边缘返回手势不误触右下角按钮；
   - 竖屏工具行在系统字体放大一档时不截断（超出时可横向滚动）。
   记录机型、系统版本（`adb shell getprop ro.build.version.release`）、安装包 SHA-256 和设备上回读的 `versionName`。
5. macOS 冒烟：`/Users/sakurasep/devsdk/flutter/bin/flutter run -d macos`，横竖布局切换正常、无溢出、切换按钮在右下（桌面无窗口全屏）。
6. 在 WT05 记录“普通播放与一起看的控件整理”小节末尾追加一行：“2026-11-29 起其中三项决定由 MP-PC01 调整，见 `docs/tasks/20261129-mp-pc01-player-controls-layout.md` D1。”
7. 写执行记录；阶段 A 状态改为 **待体验**，向用户说明体验检查第 1–3 条。
8. 若用户授权先单独提交或合入阶段 A：只暂存阶段 A 文件（`player_page.dart`、`player_page_test.dart`、`player_tool_pill.dart`、`screen_orientation.dart` 及其测试、WT05 记录、本文件）；提交前用 `git stash push -- <T6、T7 改动的文件>` 暂存阶段 B 改动，在纯阶段 A 状态复跑门禁，再 `git stash pop`。T6、T7 只改已有文件，可以这样暂存。

**完成检查**：上述 1–5 全部有证据；任何一项未完成，阶段 A 保持 **实现中**。

### Step 6（T6）：房间消息组件（只新增，不切换）

**负责人**：专家 B（波次 2，与阶段 A 并行）。
**文件与入口**：`lib/ui/watch_room_chat.dart`、`lib/data/watch_together/models.dart`、`lib/data/watch_together/watch_together_client.dart`、`test/app/watch_room_chat_test.dart`。
**输入与依赖**：D7、D8 组件清单和视觉。启动条件：`lib/ui/player_tool_pill.dart` 已存在（T1）。

实现要点：

1. `models.dart`：在 `WatchChatMessage` 附近新增 `enum WatchChatDisplay { flow, fly, badge }`。
2. client：新增 `final chatDisplay = ValueNotifier<WatchChatDisplay>(WatchChatDisplay.flow);`，在 `dispose` 里释放。`showChat` 本步保留（旧的 `WatchLiveDanmaku` 和大厅眼睛开关仍在用），T10 删除。
3. `watch_room_chat.dart` 新增 D8 组件清单里的全部组件、配色函数、`watchChatDisplayLabel` 和 `_RoomChatBody`；`WatchChatButton` 加可选 `onOpen`（默认 null，行为不变）。
4. 新增私有函数 `_showQuickComposer(BuildContext context, WatchTogetherClient client, String roomId)`，弹窗参数照抄 `WatchDanmakuButton` 现有实现（`isScrollControlled: true`、`useSafeArea: true`、`barrierColor: Colors.black26`、`showDragHandle: false`、底部 `viewInsets` 内边距、`SafeArea(top: false)`、`_MessageInput(quick: true)`）。`WatchComposeButton` 和 `WatchChatPane` 的输入条都调用它；`WatchDanmakuButton` 本步不动，T10 随类删除。
5. 本步不删除、不改动现有 `WatchLiveDanmaku`、`WatchDanmakuButton`、`_ChatPanel` 和 `_MessageInput` 文案，保证播放页和大厅界面不变、现有测试照常通过。
6. 飘屏实现建议用 `SingleTickerProviderStateMixin` + `Ticker`，每帧按经过时间推进位置。
7. 新增测试（不依赖 T10 才改的文案，用 key、`find.byType(TextField)`、`find.byIcon(Icons.send)` 定位；被测组件放在 `MaterialApp › Scaffold` 里，与现有用例一致）：
   - `room messages flow over the video, expire after 6 s and stay in the transcript`：`Stack` 里放 `Positioned.fill(WatchRoomMessageLayer(client: c, display: WatchChatDisplay.flow, chromeVisible: false))` 和 `Align(alignment: Alignment.centerRight, child: SizedBox(width: 304, height: 500, child: WatchChatPanel(client: c, roomId: 'room', onClose: () {})))`；`c.deliver('你好')` 后 `甲：你好` 与 `甲  你好` 各一个；依次 `pump(6s)`、`pump(300ms)`、`pump()` 后 `甲：你好` 消失，`甲  你好` 仍在。
   - `the flow keeps the three newest messages`：连发“消息1”到“消息4”，`甲：消息1` 为 `findsNothing`，其余各一个。
   - `fly mode queues messages instead of dropping them`：`SizedBox(width: 800, height: 450)` 内 `display: WatchChatDisplay.fly`；一次发 5 条；首帧最多 2 条可见；以 100ms 步长 `pump` 30 秒并记录出现过的文字，5 条都出现过。
   - `badge mode counts unread until the chat opens`：`m = WatchRoomMessages(c, isOnScreen: () => false)`，界面放 `WatchChatToggle(client: c, roomId: 'room', messages: m, onPressed: () {})`；发 2 条后 `m.unread == 2`，`watch-chat-toggle` 下有文字 `2`；`m.markRead()` 后为 0 且角标消失；再发 100 条显示 `99+`。
   - `own messages read as 我 and never count as unread`：给 `_ChatClient` 加可选 `selfId` 并覆盖 `memberId`；`selfId: 'a'`、`isOnScreen: () => false` 时发一条，`unread == 0`；消息层显示 `我：你好`，面板显示 `我  你好`。
   - `the display menu switches modes`：界面放 `WatchChatDisplayMenu(client: c)`；点 `watch-chat-display`，再点菜单里的 `飘屏`，`c.chatDisplay.value == WatchChatDisplay.fly`。
   - `the composer button opens the quick composer and closes after delivery`：界面放 `WatchComposeButton(client: c, roomId: 'room')`；点 `watch-compose`，键盘可见、出现一个 `TextField`；`c.failNextSend = true` 后点 `Icons.send`，显示 `连接中断` 且弹窗仍在；`receiveAction(TextInputAction.send)` 后送达、弹窗关闭。
   - `member colours are stable`：D8 校验向量。

**分派方式**：专家 B 亲自完成；组件之间共享状态和样式，拆开会重复理解同一套规则。
**完成检查**：`flutter test test/app/watch_room_chat_test.dart test/app/watch_together_page_test.dart test/app/player_page_test.dart` 通过；`git diff` 中没有删除或改动现有公开组件的行为。

### Step 7（T7）：片源弹幕 `topInset`

**负责人**：专家 C（波次 2）。
**文件与入口**：`lib/features/player/danmaku_overlay.dart`、`test/features/player/danmaku_overlay_test.dart`。
**输入与依赖**：D8 “片源弹幕 `topInset`”。可以直接开始。

实现要点：

1. 按 D8 新增参数并修改 `_areaHeight`、两处 `top`、`didUpdateWidget`。
2. 测试辅助函数 `pumpOverlay` 增加 `double topInset = 0` 参数并传给组件。
3. 新增测试（800×400 的弹幕框，行高 28.8）：
   - `a top inset moves the lanes below the room lanes`：12 条同时出现的滚动弹幕、`topInset: 60` 时可见 4 条（(200 − 60) / 28.8 向下取整）；第一条滚动弹幕和一条 mode 5 弹幕的 `top - box.top` 都 ≈ 60。
   - `a top inset also shrinks the full area`：`fullArea: true`、`topInset: 60` 时 12 条里可见 11 条（(400 − 60) / 28.8 向下取整）。
   - `bottom pinned comments ignore the top inset`：mode 4 弹幕距框底仍为 32（±1）。

**分派方式**：专家 C 亲自完成。
**完成检查**：`flutter test test/features/player/danmaku_overlay_test.dart` 通过，原有用例不改。

### Step 8（T8）：横屏房间整合与聊天侧栏

**负责人**：专家 A（波次 4）。
**文件与入口**：`player_page.dart` 的 `_body()` 横屏部分、`_playbackTools`、`_bootstrap`（`_watchClient` 赋值处，约 L1535）、`_reload`、`dispose`、`build` 的 `PopScope`、`_toggleOrientation`；测试。
**输入与依赖**：D7、D8；T6、T7 已交付。

实现要点：

1. 状态：
   - `WatchRoomMessages? _roomMessages`：在 `_bootstrap` 赋值 `_watchClient` 处，`_roomMessages?.client != watch` 时销毁旧的、新建 `WatchRoomMessages(watch, isOnScreen: () => _roomMessagesOnScreen)`；`_reload` 不销毁（同一 client 的换片和重试保留未读）；`dispose` 销毁。
   - `bool _chatPanelOpen = false`。
   - `bool get _roomMessagesOnScreen` 按 D7 未读规则计算（T9 补竖屏分支前，竖屏先返回 `true`）。
   - `_watchClient` 赋值时监听 `watch` 与 `watch.chatDisplay`（回调只做 `if (mounted) setState(() {})`），在 `_reload` 置空前和 `dispose` 中移除。
2. 横屏 Stack：
   - `WatchLiveDanmaku` 的位置换成 `WatchRoomMessageLayer`，挂载条件为房间聊天可用、侧栏关闭且 `display != badge`；层级按 D8；
   - `DanmakuOverlay` 传 `topInset`（D7）；
   - 左上角来电提示传 `onOpen: _openChatPanel`。
3. 横屏工具行左组按 D8：[弹幕] 8 [说点什么…] 8 [聊天]；侧栏打开时去掉“说点什么…”。竖屏工具行本步不动（仍是旧组件）。
4. 侧栏：`widget.watchRoomId != null` 时横屏 body 用 D8 的 `Row` 结构（页面生命周期内结构固定，避免视频表面重建）；`_openChatPanel()` 置 `_chatPanelOpen = true` 并 `markRead()`；`_closeChatPanel()` 置 false 并取消焦点。
5. `PopScope`：`onPopInvokedWithResult: (didPop, _) { if (didPop) return; if (_chatPanelOpen) { _closeChatPanel(); return; } _leave(); }`。
6. `_toggleOrientation` 进入竖屏时关闭侧栏。
7. 测试：
   - 给 `RoomOnlyWatch` 加与 `_ChatClient` 相同的 `incoming` 广播流（覆盖 `liveChat`）和 `deliver(String memberId, String name, String text)`，在 `dispose` 里关闭流；新用例都用 `RoomOnlyWatch(waitingRoom)`（T4 已提取的文件级常量，`chatEnabled: true`），打开方式同 L436。
   - L436 横屏部分：`发弹幕` 改为 `findsNothing`；`watch-compose`、`watch-chat-toggle`、`player-danmaku-toggle` 各 `findsOneWidget`；`find.text('房间聊天')` 改为 `find.byTooltip('房间聊天')`。竖屏部分本步不改。
   - 新组 `room messages (PC01)`：
     - `the chat panel narrows the video and the system back closes it first`：点 `watch-chat-toggle` 并 `pumpAndSettle` 后 `watch-chat-panel` 宽 304、`player-gesture-area` 宽 496、`watch-compose` 为 `findsNothing`；`systemBack(tester)` 后 `watch-chat-panel` 宽 0、`find.byType(WatchChatPanel)` 为 `findsNothing`，`player-gesture-area` 仍在。
     - `switching to portrait closes the chat panel`：打开后 `switchToPortrait`，再切回横屏，侧栏是关闭的。
     - `fly mode moves the source danmaku below the room lanes`：`watch.chatDisplay.value = WatchChatDisplay.fly` 后 `DanmakuOverlay.topInset == 60`；改回 flow 后为 0。
     - `flow shows room messages at the lower left`：`watch.deliver('other', '乙', '你好')` 后 `watch-message-flow` 内有 `乙：你好`。
     - `badge mode counts unread on the chat toggle`：badge 下 `deliver('other', …)` 后 `watch-chat-toggle` 下有 `1`；打开侧栏后消失；关闭后 `deliver('self', …)` 不出现角标。

**分派方式**：专家 A 亲自完成；页面状态、层级和侧栏互相牵连，同一文件串行。
**完成检查**：`flutter test test/app/player_page_test.dart test/app/watch_room_chat_test.dart` 通过；在侧栏开关动画中间帧 `pump(Duration(milliseconds: 120))` 时无溢出异常。

### Step 9（T9）：竖屏房间整合与“聊天 / 详情”标签

**负责人**：专家 A（T8 之后）。
**文件与入口**：`player_page.dart` 的 `_portraitBody`、`_playbackTools`（竖屏房间分支）、`_roomMessagesOnScreen`；测试。
**输入与依赖**：D7、D8 竖屏部分；T8 完成。

实现要点：

1. 新增 `enum _PortraitTab { chat, info }` 和 `_PortraitTab _portraitTab = _PortraitTab.chat`。
2. 竖屏 Stack：`WatchLiveDanmaku` 换成 `WatchRoomMessageLayer`，只在房间聊天可用且 `display == fly` 时挂载；`DanmakuOverlay` 传 `topInset`。
3. 竖屏工具行房间左组改为 `[弹幕] 8 [WatchChatToggle(showIdle: false, onPressed: 选中聊天标签)]`。
4. 房间聊天可用时，信息区替换为 D8 标签结构；选中“聊天”时 `markRead()`；`_toggleOrientation` 进入竖屏且当前是聊天标签时 `markRead()`。
5. `_roomMessagesOnScreen` 补竖屏分支（D7）。
6. 测试：
   - L436 竖屏部分：`发弹幕`、`房间聊天` 文字断言改为：`watch-compose` 与 `watch-chat-toggle` 为 `findsNothing`；`player-danmaku-toggle`、`watch-tab-chat`、`watch-pane-compose` 各 `findsOneWidget`。
   - 新增到 `room messages (PC01)` 组（先 `portraitSurface(tester, const Size(400, 800))`，房间夹具与打开方式同 T8，再 `switchToPortrait`）：
     - `portrait rooms open on the chat tab`：默认有 `watch-pane-compose`；点 `watch-tab-info` 后出现 `player-portrait-details`、`watch-pane-compose` 消失；400×800 与 360×780 都无溢出异常。
     - `portrait unread shows on the chat tab while details is open`：选中详情，flow 下 `deliver('other', …)` 后 `watch-tab-chat` 下有 `1`；点 `watch-tab-chat` 后消失。
     - `portrait flow stays off the video and fly runs inside it`：flow 下 `deliver` 后 `watch-message-flow` 为 `findsNothing`；fly 下 `deliver` 后文字矩形在视频框内。
     - `the selected tab survives an orientation round trip`：选中详情，切横屏再切回，仍是详情。

**分派方式**：专家 A 亲自完成。
**完成检查**：同 T8 的测试命令通过。

### Step 10（T10）：切换收尾——删除旧组件、大厅面板共用主体、文案

**负责人**：专家 A（T9 之后）。
**文件与入口**：`lib/ui/watch_room_chat.dart`、`lib/data/watch_together/watch_together_client.dart`、`test/app/watch_room_chat_test.dart`。
**输入与依赖**：D8 文案变化与大厅连带变化；T9 完成（播放页已不再使用旧组件）。

实现要点：

1. 删除 `WatchLiveDanmaku`、`WatchDanmakuButton`；client 删除 `showChat` 及其 `dispose`。
2. `_ChatPanel` 改用 `_RoomChatBody`：去掉眼睛开关，消息行改用着色行；标题、高度约束、关闭按钮、语音行不变。
3. `_MessageInput` 文案按 D8 修改。
4. 测试：
   - 删除 L74 `quick danmaku opens the keyboard and only closes after delivery`（组件已删除），把它的文案断言并入 T6 的输入入口用例：输入框提示为 `说点什么…`，发送按钮 tooltip 为 `发送`；弹窗关闭后 `find.text('说点什么…')` 为 `findsOneWidget`（只剩按钮）。
   - 重写 L105 为 `messages stay in the transcript whatever the display mode`：用 `ValueListenableBuilder` 把 `c.chatDisplay` 传给 `WatchRoomMessageLayer`，旁边放 `WatchChatPanel`；`deliver('你好')` 后两处各一个；通过 `watch-chat-display` 菜单切到 `只显示角标`，在面板输入框发送“暂停也能聊”，列表有 `甲  暂停也能聊`，视频上没有 `甲：暂停也能聊`；切回消息流后仍没有（不补播）。
   - 新增 `the lobby chat panel lists coloured rows without the overlay toggle`：`WatchChatButton(client: c, roomId: 'room')` 打开面板，`甲  你好` 存在，`find.byTooltip('隐藏聊天弹幕')` 为 `findsNothing`，名字 span 颜色等于 `watchMemberColor('a')`。
5. 运行 `grep -rn "showChat\|WatchLiveDanmaku\|WatchDanmakuButton" lib test`，结果应为空。

**分派方式**：专家 A 亲自完成。
**完成检查**：`flutter test test/app/watch_room_chat_test.dart test/app/watch_together_page_test.dart test/app/player_page_test.dart` 通过；上述 grep 为空。

### Step 11（T11）：阶段 B 验证与双机联调

**负责人**：验证专家负责截图和门禁复跑；主控负责双机联调、执行记录和交付。
**输入与依赖**：T8–T10 完成。

1. 更新探针目标表（附录 A），生成两档、横竖屏的 `room` 场景截图到 `<临时目录>/probe-after-b/`，另截横屏侧栏打开、竖屏聊天标签、竖屏详情标签三张；输出中没有 `OVERLAP` 行。截图后把探针移回临时目录。
2. 主控跑附录 B 门禁四步，全部通过。
3. 双机联调**需先得到用户确认**：它使用现网一起看服务和测试账号。确认后，两台手机进同一房间，检查：
   - 消息流、飘屏、只显示角标三种方式；
   - 横屏侧栏开关和系统返回；
   - 竖屏标签与未读；
   - 自己显示“我”；同一成员在两台手机上颜色一致；
   - 房间开启语音时，来电胶囊和左上角来电提示都能打开聊天并接听。
4. 写执行记录；阶段 B 状态改为 **待体验**，向用户说明体验检查第 4 条。

**完成检查**：上述 1–3 有证据；双机联调未获确认或未完成时，阶段 B 保持 **实现中**，并在交付中说明。

## 6. 风险与规避

| 风险 | 触发条件 | 规避 |
| --- | --- | --- |
| 个别系统沉浸恢复不完整（系统栏不回来，或回来后布局跳动） | 回竖屏、离开播放页、切后台返回 | T5 两台真机逐项验证并记录系统版本；按“事不过二”处理，没有真机证据前不加额外恢复逻辑 |
| 边缘返回手势误触右下角按钮 | Android 手势导航 | 底栏右内边距 16 加 `SafeArea`；T5 真机检查 |
| 360 宽竖屏工具行放不下 | 剧集 + 较长倍速文案、字体放大 | 胶囊内边距 12、图标间距 6；左组保留横向滚动兜底；400 宽 `maxScrollExtent == 0` 测试，360 宽看截图和真机 |
| 侧栏动画中溢出 | 250ms 开关动画 | `ClipRect + OverflowBox` 固定内容宽度；T8 测动画中间帧 |
| 竖屏键盘遮挡输入 | 房间播放不随键盘缩放 | 竖屏用快速输入弹窗（自带 `viewInsets`） |
| 打开侧栏时视频画面重排闪动 | 视频区宽度变化 | T11 真机观察；明显闪动时记为已知问题交用户决定，本任务不改播放引擎 |
| 平板或折叠屏忽略方向锁 | targetSdk 36 且屏宽 ≥ 600dp（Flutter 文档注明） | 平台限制，沿用 S77 现状，只记录 |
| 删除 `showChat` 漏改 | 其他引用 | 已 grep：只有 `watch_room_chat.dart` 和 client 使用；T10 再 grep 为空 |
| 测试改动面扩大 | 更新受影响用例时 | 只改本计划列出的用例；其他用例失败先查实现偏差，不改断言 |
| 探针混入门禁或提交 | 未跟踪探针留在 `test/` | 缺少基准图会让全量 `flutter test` 失败，T10 后还会因引用已删除类型而无法编译；门禁前移出，提交前确认不在仓库内 |
| 飘屏刷屏时延迟很大 | 短时间大量消息 | 等待队列上限 20，超出丢最旧的等待项 |

## 7. 执行约定

- 开始前核对分支、HEAD、工作区改动和计划版本；保留用户和其他任务的改动，不整树覆盖。
- 按冻结规格执行；局部命名和函数组织沿项目惯例自主处理；影响体验或规格缺口交主控补齐，只暂停受影响部分。
- 共享文件遵守 5.1 的唯一写入者；依赖未满足的步骤不提前假设结果。
- 提交、推送、合并、发布按当前会话授权执行；授权提交不代表授权推送或合并。双机联调使用现网服务，需另行确认；不部署服务端。
- 不改播放地址、转码和会话解析；截图、日志、执行记录里不出现服务器地址、token 或凭据。
- 同一阻塞经过两次依据不同的尝试仍未解决时停止，报告预期、实际、尝试方法、关键证据和需要的决定（事不过二）。
- 不伪造结果；mock、构建成功和截图不等于真机证据；历史通过不当作本次重跑。
- 不使用 `--no-verify`，不降低门禁；修改测试预期时在执行记录写明依据。
- 常规状态只用：未开始、实现中、待体验、已验收；用户可另行明确“暂时放行”作为临时处置标记，不改变验收结论，只有用户能确认已验收。
- 汇报先说现在能用什么、实际验证了什么、还有什么影响使用。

## 附录 A 布局探针

`test/zz_layout_probe_test.dart` 是规划时写的临时 widget 测试，未跟踪，不提交。

**用途**：在指定设备档和场景下渲染播放页，输出 PNG 截图，并把关键控件的矩形两两比较，写出 `OVERLAP`（重叠）和 `TIGHT`（间距过小）行到同名 `.txt`。

**运行**（工作树根目录；探针需临时放在 `test/` 下）：

```bash
/Users/sakurasep/devsdk/flutter/bin/flutter test test/zz_layout_probe_test.dart --update-goldens --dart-define=PROBE_OUT=<输出目录>
```

**要点**（探针丢失时按此重建）：

- 字体：
  - 用 `loadFont` 把 `/System/Library/Fonts/Supplemental/Arial Unicode.ttf` 注册到 `Roboto`、`FlutterTest`、`Ahem`、`Arial`、`Helvetica`、`sans-serif`、`.SF NS`、`.AppleSystemUIFont`、`Helvetica Neue`、`system-ui` 等字体族，让中文按真实字宽渲染；
  - 把 `/Users/sakurasep/devsdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf` 注册为 `MaterialIcons`。
- 设备档（`tester.view.physicalSize`、`devicePixelRatio`、`FakeViewPadding`）：
  - 小米 10：393×851dp，DPR 2.75；竖屏 padding 上 32、下 16；横屏上 24、下 16、左 32；
  - 小屏：360×780dp。
- 场景：`movie`、`episode`、`room`、`room waiting`、`episode hidden`（等控件自动隐藏）、`episode x1.3`（文字放大 1.3 倍），横竖屏各一份。
- 截图：用 `matchesGoldenFile(Uri.file('$outDir/$name.png'))` 配合 `--update-goldens` 输出；`outDir` 来自 `--dart-define=PROBE_OUT`。
- 几何比较忽略父子包含关系（例如进度行包含时间文字）；`OVERLAP` 只报告不同控件之间的相交。
- T10 删除 `WatchDanmakuButton` 后，探针目标表必须先更新：
  - 去掉 `find.byType(WatchDanmakuButton)`、`find.byType(WatchChatButton)` 和音量图标；
  - 加入 D11 的阶段 A、B 新增 key。

**放置规则**：

- 截图时临时放回 `test/`，截完立即移到临时目录：`mv test/zz_layout_probe_test.dart <临时目录>/`。
- 跑附录 B 的门禁时探针不能在 `test/`。原因：没有基准图时全量 `flutter test` 会失败；T10 之后它还会因引用已删除的类型让 `flutter analyze` 报错。
- 提交前确认它不在仓库内。

## 附录 B 门禁与构建命令

门禁（工作树根目录，按顺序）：

```bash
cd "/Users/sakurasep/Documents/Code/Project/Project Worktree/personal-mediaplayer/20261129-fix-mp-pc01-player-controls-layout"
```

```bash
(cd services/watch_together && /Users/sakurasep/devsdk/flutter/bin/dart pub get)
```

```bash
bash tool/check_layering.sh
```

```bash
/Users/sakurasep/devsdk/flutter/bin/flutter analyze
```

```bash
/Users/sakurasep/devsdk/flutter/bin/flutter test
```

真机测试包（沿用 WT05 做法：测试版号带任务后缀，记录 SHA-256，并在设备上回读版本）：

```bash
/Users/sakurasep/devsdk/flutter/bin/flutter build apk --release --split-per-abi --build-name=0.4.16-pc01.3
```

```bash
shasum -a 256 build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

```bash
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

- 每次重新构建，版本号末位加一（`pc01.2`、`pc01.3`…）。
- 回读版本：`adb shell dumpsys package <applicationId> | grep versionName`；`applicationId` 见 `android/app/build.gradle*`。
- 安装若因签名不一致失败，不要卸载设备上的已有版本（会清除用户数据），停下来问用户。

## 执行记录

- 2026-11-29 规划完成（r1）。主 agent 阅读了播放页、房间聊天、弹幕层、方向服务的源码与相关测试，用探针在 `4be4e8f` 上实测布局几何；FNV 校验向量与 `SystemChrome` 通道编码已核实。未改业务代码，未运行门禁。状态：未开始。
- 2026-11-29 实施中。T1–T4 已落地，播放页既有用例在本轮修复测试定位后 132/132 通过；T2 平台通道与异常用例 5/5、T7 弹幕轨道用例 15/15 通过。main 后续的 S83 seek 可靠性增量已补回本工作树，PC01 新测试组与房间整合仍在进行。状态：实现中；尚未完成门禁、截图、macOS、Android 真机或双机验收。
- 2026-11-29 T1–T10 实现完成。横竖屏切换按钮、系统栏沉浸/恢复、更多面板音量、48dp 工具胶囊、横屏时间/热力图/迷你进度、竖屏常驻控件与等待标题位均已落地；房间消息流/飘屏/角标、未读、输入、来电入口、横屏侧栏、竖屏聊天/详情标签、成员配色和共用聊天主体已整合，`WatchLiveDanmaku`、`WatchDanmakuButton`、`showChat` 已删除。未新增依赖，未改协议、服务端、持久化键、播放地址、转码或会话解析；`lib` 与 `test` 对三个旧符号的搜索为空。分支仍为 `fix/20261129-mp-pc01-player-controls-layout`，基线 `4be4e8f`，未提交、推送或合并；`player_controller.dart` 相对主线 `5b13f21` 无差异，保留 S83 增量。
- 2026-11-29 最终测试：四个 PC01 相关测试文件 189/189 通过；按附录 B 顺序重跑 `dart pub get`、`bash tool/check_layering.sh`、`flutter analyze`、`flutter test`，分别为 `Got dependencies!`、`layering ok`、`No issues found! (ran in 5.3s)`、`+1775: All tests passed!`。`git diff --check` 通过，临时探针已移出 `test/`。
- 2026-11-29 最终布局探针：基线保留在 `/tmp/mp-pc01-probe-before/`，阶段 A/B 对照在 `/tmp/mp-pc01-probe-after-a/`、`/tmp/mp-pc01-probe-after-b/`，正式源码恢复后重跑在 `/tmp/mp-pc01-probe-after-final/`。收尾审查发现旧 `after-a` 文本仍含 `DECORATIVE_OVERLAP` 字样（同一冻结基线接触，不是新增重叠）；旧目录已保留为 `/tmp/mp-pc01-probe-after-{a,b}-pre-audit*`，并用最终源码把 `after-a`、`after-b` 各重跑为完整 27 场景。两目录分别有 27 张 PNG + 27 个 TXT，探针各 `+27: All tests passed!`，文本均为 0 条 `OVERLAP`；`after-final` 共 54 个 PNG/TXT，27/27 通过。几何比较会先与被测节点的 `RenderClipRect` 和 `Scrollable` 可见区域求交，避免把裁切内容误报为重叠；唯一 `BASELINE_DECORATION_CONTACT` 为 `small_p_episode_x13` 中续播提示与播放键的 56.0×1.8dp 接触（冻结 `top:46`，基线已有且未改），不计为新增重叠。
- 2026-11-29 macOS 实际冒烟：`flutter run -d macos --no-pub` 完成构建并启动 Dart VM，前台附加失败后直接启动 `build/macos/Build/Products/Debug/Media Player.app` 继续核对。真实媒体播放持续推进；竖屏顶栏仅返回/锁定/更多，进度与工具行、音量/字幕/方向按钮可见；点右下角进入横屏后进度、左右时间、左右工具组和退出全屏按钮可见；再点横屏右下角返回竖屏，两种布局均无溢出，桌面仅切换布局。检查期间曾临时把自动隐藏改为 60 秒，结束后已恢复 3 秒，`player_page.dart` SHA-256 回到 `47090bd95a1bc08c9747c38c7350780ec5ea2cfd73486e4ee2932f8febabecb8`，冒烟进程已退出。
- 2026-11-29 Android 构建：修复 Android 36 私有方法 `setImmersive` 与 `Activity` 同名冲突（Dart 通道名不变）后，release APK 构建成功。arm64 包为 `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`，applicationId `cn.sakuralovesmile.mediaplayer`，versionName `0.4.16-pc01.1`，versionCode `1795512761`，targetSdk 36、compileSdk 37、native ABI arm64-v8a，SHA-256 `d9aa9d474817242900fc5b7226a8aa4efcb8536b2de83ecc1684f222d5a8fa02`。本次 `adb devices -l` 仅显示 `List of devices attached`，没有可安装/回读版本的设备，因此不把构建成功当作真机证据。
- 2026-11-29 通话入口回归补强：新增 `a voice call replaces the landscape chat toggle`、`the hidden-chrome incoming prompt opens the sidebar`、`the portrait voice pill selects the chat tab` 三条 `room messages (PC01)` widget 测试，覆盖 D7/D8 的通话阶段胶囊、隐藏控件时左上角来电提示和竖屏来电后选中聊天标签；只改测试，未改生产源码。`player_page_test.dart` 158/158 通过；按附录 B 原顺序复跑得到服务 `dart pub get` 的 `Got dependencies!`、`layering ok`、`No issues found! (ran in 5.6s)`、`+1780: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r3.log`。现有 `0.4.16-pc01.2` APK 与当前生产源码仍一致。
- 2026-11-29 阶段状态：阶段 A 的 T5.1–T5.3 与 T5.5 已有测试、探针和 macOS 证据，T5.4 因无 Android 设备未完成，阶段 A 保持 **实现中**；阶段 B 的 T11.1–T11.2 已有探针和门禁证据，T11.3 未获双机联调确认且无连接设备，阶段 B 保持 **实现中**。下一步需连接小米 10 与一加 Ace 5、完成 T5.4 真机项，并另行确认后完成 T11.3 双机联调；只有用户可确认 **已验收**。
- 2026-11-29 收尾回归修复：新增的飘屏匀速测试先在旧实现上失败（800dp 宽、100ms 应移动 13.333dp，旧实现首个 100ms 移动 13.333dp、第二个累计移动 26.667dp），原因是把 `Ticker` 自启动以来的累计时长当成帧间增量；改为记录 `_lastFlyElapsed` 并按回调差值推进。新增的三条两行消息流测试先在旧实现上失败（固定高度导致 `RenderFlex overflowed by 62 pixels`），改为让 Column 按子项自适应、保留规格中的底部偏移。修正后相关五个测试文件 203/203 通过；两条新增回归测试均在修正前先行失败、修正后转绿，最终通过日志为 `/tmp/mp-pc01-final-focused-r2.log`。
- 2026-11-29 修复后门禁与探针：按附录 B 原顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 5.5s)`、`+1777: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r2.log`。`/tmp/mp-pc01-probe-after-{a,b,final}/` 已从修正后的源码全部重跑，各有 27 张 PNG + 27 个 TXT，探针均 `+27: All tests passed!`，均为 0 条 `OVERLAP`；修正前目录保留为 `/tmp/mp-pc01-probe-after-{a,b,final}-pre-flow-fix/`。唯一 `BASELINE_DECORATION_CONTACT` 仍为 `small_p_episode_x13` 的既有续播提示/播放键 56.0×1.8dp 接触。
- 2026-11-29 最新 Android 构建：release `0.4.16-pc01.2` 三个 ABI 均构建成功。applicationId `cn.sakuralovesmile.mediaplayer`，versionCode `1795512761`，targetSdk 36、compileSdk 37、minSdk 24。arm64-v8a 为 52,506,623 字节，SHA-256 `39869c602ee7483d2312117c0535bb2735131796e5676b4211090eb391eed9d1`；armeabi-v7a 为 43,708,797 字节，SHA-256 `8d0ccdfb73d484408d0d8b5b88810acb6cc8a48ed9611885d131d45248fa1b32`；x86_64 为 61,658,370 字节，SHA-256 `2e5b15ea64fb38095aa4a795539435b06740a353957c0286a8197b41d1da541c`。APK 元数据来自 `aapt dump badging`；三个包均通过 `apksigner verify`（APK Signature Scheme v2），证书 DN 为 `C=US, O=Android, CN=Android Debug`，证书 SHA-256 为 `766b6a19522b4da7a46729ee552ec0b16ca9a6fedf3d6e9affd4acd6a92cad98`。这是测试版 debug 证书签名，若设备已有不同签名版本，按附录 B 停止而不卸载。`adb devices -l` 仍无设备，未安装或回读真机版本。
- 2026-11-29 聊天不可用收尾补强：新增 `disabling chat closes the landscape sidebar and controls` 与 `disabling chat restores portrait details without tabs` 两条 `room messages (PC01)` widget 测试，覆盖 D7 的侧栏关闭、房间控件/消息层移除、片源弹幕恢复 `topInset: 0`、竖屏恢复详情区，以及重新启用聊天后侧栏不重新打开。首轮只断言“不可见”的版本在移除 `_watchRoomChanged` 关闭逻辑的变异体上仍通过，因此补充内部关闭状态断言后，同一变异体按预期失败（恢复聊天后期望侧栏宽 0，实际 304）；生产逻辑恢复后两条用例 2/2 通过，`player_page.dart` SHA-256 仍为 `47090bd95a1bc08c9747c38c7350780ec5ea2cfd73486e4ee2932f8febabecb8`。`player_page_test.dart` 160/160 通过；按附录 B 原顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 4.9s)`、`+1782: All tests passed!`，完整日志 `/tmp/mp-pc01-final-gates-r4-full.log`。本轮只改测试与本记录，生产源码未变，现有 `0.4.16-pc01.2` APK 仍与当前实现对应。
- 2026-11-29 房间消息规则补强：新增 `unread survives display and landscape changes but clears in portrait chat`、`messages keep expiring while the player is locked`、`messages received in the sidebar are not replayed` 三条集成测试，覆盖 D7 的“切换显示方式/进入横屏不清零、以聊天标签进入竖屏清零”“锁屏照常计时”“侧栏期间消息事后不补播”；既有飘屏用例补充侧栏开关前后 `topInset` 始终为 60 的断言。移除 `_toggleOrientation` 中进入竖屏聊天标签的 `markRead` 后，未读用例按预期失败（聊天标签仍显示角标 1），恢复后 `room messages (PC01)` 18/18 通过，`player_page.dart` SHA-256 仍为 `47090bd95a1bc08c9747c38c7350780ec5ea2cfd73486e4ee2932f8febabecb8`。按附录 B 原顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 5.1s)`、`+1785: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r5.log`。另核对主工作区 HEAD 仍为 `5b13f21` 且工作区干净；对 PC01 探针/门禁文本与执行记录扫描 URL、IPv4、鉴权头/密钥赋值均无匹配。本轮只改测试与本记录，生产源码未变，现有 `0.4.16-pc01.2` APK 仍与当前实现对应。
- 2026-11-29 APK 原生桥接审计：用 Java 17 运行 `apkanalyzer dex code --class cn.sakuralovesmile.mediaplayer.MainActivity`，直接读取 SHA-256 `39869c602ee7483d2312117c0535bb2735131796e5676b4211090eb391eed9d1` 的 arm64 release APK，反汇编证据 `/tmp/mp-pc01-apk-mainactivity.txt`（SHA-256 `e021b2b02931a81da07b45333cb390d9eeb7eeeb0f9d0d1136068a1f094b3a30`）。R8 已把私有助手内联到通道处理方法：方法名仍为 `setImmersive`；dex 字符串表含 `media_player/system_ui`、`media_player/pip`、`setImmersive`、`enterPip`；`setImmersive` 分支在 SDK ≥ 30 时调用 `Window.getInsetsController`、`WindowInsets.Type.statusBars/navigationBars`、`hide/show`，并把 `systemBarsBehavior` 设为 2（`BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE`）或 1（`BEHAVIOR_DEFAULT`）；旧平台 fallback 为 `setSystemUiVisibility(0x1006)`，即 `IMMERSIVE_STICKY | FULLSCREEN | HIDE_NAVIGATION`，恢复时为 0，随后 `result.success(null)`。这确认发布包包含修复后的原生路径，但仍是静态包证据，不能替代 T5.4 Android 真机或 T11.3 双机验证。
- 2026-11-29 探针视觉复核：将 `probe-before` 与 `probe-after-final` 的 24 个共同场景按机型、方向制成 8 张前后对照图，并另制 1 张侧栏/聊天/详情附加场景图，保存在 `/tmp/mp-pc01-probe-visual-audit/`，逐张检查两档横竖屏的 movie、episode、room、room waiting、episode hidden、episode x1.3 以及侧栏、聊天标签、详情标签。未发现新增裁切、遮挡、错位或工具行截断；确认横屏已播/剩余时间与热力图对齐、方向键位于右组末尾、竖屏顶栏仅锁定/更多、自动隐藏后进度/工具行常驻、等待提示进入标题位、隐藏态保留 2dp 迷你线，横屏侧栏会收窄视频且竖屏默认聊天。此项补强截图的视觉审查证据，但仍是 widget 探针，不能替代 T5.4 Android 真机或 T11.3 双机验证。

- 2026-11-29 定向覆盖率审计：在 PC01 工作树运行四个相关测试文件并生成 `/tmp/mp-pc01-focused.lcov`，199/199 通过；将 `git diff --unified=0` 的新增行与 lcov 未命中行求交，`player_page.dart`、`watch_room_chat.dart`、`screen_orientation.dart`、`danmaku_overlay.dart`、`player_tool_pill.dart`、`models.dart`、`watch_together_client.dart` 的 PC01 新增行未命中数均为 0。全文件行覆盖发现方向服务的 Android 原生通道异常捕获尚未走到，因此新增 `native immersive PlatformException keeps the portable calls` 与 `native immersive MissingPluginException keeps the portable calls` 两条用例，验证原生桥接失败时 `SystemChrome` 的方向/系统栏调用仍完成、`restore` 仍尝试原生恢复。移除生产代码中的原生 `try/catch` 后两条用例按预期分别抛出 `PlatformException` 与 `MissingPluginException`；恢复后 `screen_orientation_test.dart` 7/7 通过，`/tmp/mp-pc01-orientation.lcov` 为 21/21 行覆盖，`screen_orientation.dart` SHA-256 回到 `6045a3048ac23910256d927d98b474fe564a2e467462990ec4a1b16531641780`。本轮只新增测试，生产源码未变；按附录 B 顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 4.8s)`、`+1787: All tests passed!`，完整日志 `/tmp/mp-pc01-final-gates-r6.log`。

- 2026-11-29 约束审计：当前 15 个已修改/未跟踪文件全部命中本计划交付物白名单，无额外文件；`pubspec.yaml`、`pubspec.lock` 与 `services/watch_together` 的 diff 均为空。对 `lib` 与 `android` 的新增行扫描 `X-Emby-Token`、`api_key`、`DirectStreamUrl`、`MediaSourceId`、`transcode`、`SharedPreferences` 均无匹配；`lib`/`test` 对 `WatchLiveDanmaku`、`WatchDanmakuButton`、`showChat` 的搜索仍为空。该审计只证明改动范围与禁改项未被触碰，不替代真机或双机验收。
- 2026-11-29 房间消息状态转换审计：按 D7 核对横屏侧栏/三种显示方式与竖屏聊天/详情/三种显示方式的交叉矩阵，未发现生产逻辑偏差；补强既有两条集成测试，断言“竖屏详情 + 飘屏可见时不产生未读”和“横屏隐藏控件的来电提示打开侧栏后清零未读”。首次飘屏断言仍停留在聊天标签，变异体因此未失败；补上切回详情后，移除 `_roomMessagesOnScreen` 的 `display == fly` 分支会按预期出现角标 1。移除 `_openChatPanel` 的 `markRead()` 也会让来电提示用例按预期保留角标 1。生产源码恢复后两条用例 2/2 通过，`player_page.dart` SHA-256 仍为 `47090bd95a1bc08c9747c38c7350780ec5ea2cfd73486e4ee2932f8febabecb8`。本轮只扩展测试与本记录；按附录 B 顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 4.8s)`、`+1787: All tests passed!`，完整日志 `/tmp/mp-pc01-final-gates-r7.log`，现有 `0.4.16-pc01.2` APK 仍与当前生产源码对应。
- 2026-11-30 D9 保留项审计：逐项核对播放中间三键、竖屏顶栏与锁定/更多间距、横屏快进快退、竖屏跳过条、下一集、更多面板顺序与字幕偏移，未发现生产偏差。新增 `transport keeps its orientation sizes and center`，锁定横屏 `(size, iconSize)` 为 `(56,34)/(72,54)/(56,34)`、竖屏为 `(44,28)/(56,40)/(44,28)`，并断言播放键在两种方向均与视频区水平居中、Material 实际点击目标不小于 48dp。首版把竖屏 44dp 配置误当作渲染尺寸，因 Material 最小点击目标扩展为 48dp 而失败；仅修正测试断言，未改生产尺寸。将横屏播放键 72 变异为 71 后，测试按预期报 `Expected: <72.0> Actual: <71.0>`；恢复后测试 1/1 通过，`player_page.dart` SHA-256 回到 `47090bd95a1bc08c9747c38c7350780ec5ea2cfd73486e4ee2932f8febabecb8`。按附录 B 顺序对当前状态复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 5.0s)`、`+1788: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r8.log`（SHA-256 `741b8c09f39dcb4fec832e729ddb511e58e19d9eba06cdbd4f883cf85d15d4ac`）；`git diff --check` 通过，15 个改动文件仍在交付物白名单内。本轮只新增测试与本记录，生产源码未变，现有 APK 仍与实现对应。
- 2026-11-30 D4 工具胶囊契约补强：新增 `tool pills keep their stadium shape and visual contract`，对可点击弹幕胶囊与只读倍速胶囊断言外层 48dp 高度、`StadiumBorder`、14sp/w600 标签、36dp 视觉内容高度，以及启用色 `0x24FFFFFF` / 停用透明；点击弹幕后同时核对 active 状态与背景反转。将两处 `StadiumBorder` 变异为 `RoundedRectangleBorder` 后，测试按预期报 `Expected: <Instance of 'StadiumBorder'> Actual: RoundedRectangleBorder`；恢复后测试 1/1 通过，`player_tool_pill.dart` SHA-256 回到 `6bbdacca4032d89d9c20976bc18c04848aed2112892cda2fac2473049c97cd88`。按附录 B 顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 4.8s)`、`+1789: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r9.log`（SHA-256 `78fd8026ecd1ecefe521efa1242aac105f4e98e1415c641380096f9ee4952166`）；`git diff --check` 通过。本轮只新增测试与本记录，生产源码未变，现有 APK 仍与实现对应。
- 2026-11-30 D2/D4 精确契约补强：既有方向切换用例新增横屏 `Icons.fullscreen_exit`、竖屏 `Icons.fullscreen` 断言；新增 `fixed-width tool pills align their content left`，对可点击与只读的 120dp 胶囊核对 48dp 总高度、12dp 左边距、18dp 图标、6dp 图标/文字间距和左对齐。交换方向图标后，方向用例按预期出现 `U+0E2CC` / `U+0E2CB` 不符；把固定宽度分支改成居中后，胶囊用例按预期得到左边距 33.9 而非 12。两处生产变异均已恢复，`player_page.dart` 与 `player_tool_pill.dart` SHA-256 分别回到 `47090bd95a1bc08c9747c38c7350780ec5ea2cfd73486e4ee2932f8febabecb8` 与 `6bbdacca4032d89d9c20976bc18c04848aed2112892cda2fac2473049c97cd88`，两条用例恢复后 2/2 通过。按附录 B 顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 4.6s)`、`+1790: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r10.log`（SHA-256 `ab9dea4ef25500c7f3b14888646a2908a59c69ea78141f8846d6c9e1ea1ae4ef`）；`git diff --check`、依赖/服务禁改 diff 与 `player_controller.dart` 主线一致性检查均通过。本轮只新增测试与本记录，生产源码未变，现有 APK 仍与实现对应。

- 2026-11-30 D8 飘屏精确契约补强：差异审计确认 flow 空容器与 badge 不显示视频消息已由既有切换用例覆盖，新增 `fly waiting queue keeps only the newest twenty messages` 与 `fly lanes preserve the 24 dp gap and prefer lane zero`。前者连续投递 23 条，验证前两条在轨、等待队列只丢弃最旧的第 3 条且其余 21 条最终全部出现；后者验证第三条在第一条右缘距视频右缘 24dp 时进入优先轨道 0。将队列上限 20 变异为 19 后，用例按预期报消息 4 被多丢；将间距 24 变异为 23 后，按预期得到 23.133dp 而非 24±0.1dp。两处生产变异均已恢复，`watch_room_chat.dart` SHA-256 回到 `453185c46d90a62ce6727874828e6e7735dd11145df117697c6ac06b08c639d5`，聊天套件 18/18 通过。按附录 B 顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 4.4s)`、`+1792: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r11.log`（SHA-256 `34babf29721217ebcc58e46e53d775fb135b060b8580d0a3033c2b6909ba8325`）；`git diff --check`、依赖/服务禁改 diff 与 `player_controller.dart` 主线一致性检查均通过。本轮只新增测试与本记录，生产源码未变，现有 APK 仍与实现对应。

- 2026-11-30 D8 侧栏与竖屏输入条契约补强：新增 `chat panel counts only connected members in its title`，用 2 名在线、1 名离线成员验证标题为 `房间聊天 · 2 人`，并核对 16sp/w600/白色、单行省略；仅有离线成员时标题为 `房间聊天`。新增 `chat panel hides its header below 200 dp`，验证 200dp 显示页头/显示方式/关闭按钮，199dp 隐藏三项但保留内联输入。扩展 `portrait pane compose opens the shared quick composer`，核对输入条内容高 40dp（含外边距总高 60dp）、外边距 LTRB(12,8,12,12)、水平内边距 16、背景 `0x1AFFFFFF`、圆角 20、提示 14sp/白 60%、发送图标 20/白 60%。将人数统计改为全部成员、紧凑边界改为 `<= 200`、输入条高度改为 39 后，三条用例分别按预期失败（找不到 2 人标题、200dp 页头消失、总高 59）。生产变异均已恢复，`watch_room_chat.dart` SHA-256 回到 `453185c46d90a62ce6727874828e6e7735dd11145df117697c6ac06b08c639d5`，聊天套件 20/20 通过。按附录 B 顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 4.7s)`、`+1794: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r12.log`（SHA-256 `5a5265607994a31014c92879844a1a8d551cb91f15d8d8f4a6f9ee3f940a6718`）；`git diff --check`、依赖/服务禁改 diff 与 `player_controller.dart` 主线一致性检查均通过。本轮只新增测试与本记录，生产源码未变，现有 APK 仍与实现对应。

- 2026-11-30 D8/竖屏标签精确契约补强：新增 flow 几何与气泡样式、fly 双轨/气泡/文本样式、显示菜单 48dp 与顺序、竖屏聊天/详情标签 14sp/w600/分隔线/2dp 选中下划线测试。测试发现真实主题缺陷：`_portraitRoomRegion` 使用 PlayerPage State 的 context，拿不到 `build` 返回的强制暗色 Theme，选中下划线错用父主题 `#3E5F90`；用 descendant `Builder` 改为暗色主题 `#A8C8FF`。四项独立变异均按预期失败：flow 宽度系数 `.4→.41` 得到 328 而非 320、fly 边框 `1→2`、菜单图标 `18→17`、移除下划线 `Builder` 后颜色回到 `#3E5F90`。生产变异均恢复，`player_page.dart` SHA-256 为 `36aa37d69a0db791315e9ebfa88f0a805688db0f13876682b521af61fb5d1320`，`watch_room_chat.dart` 为 `453185c46d90a62ce6727874828e6e7735dd11145df117697c6ac06b08c639d5`。聊天套件 22/22、播放页套件 167/167 通过；按附录 B 顺序复跑得到 `Got dependencies!`、`layering ok`、`No issues found!`、`+1797: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r13.log`（SHA-256 `23837561ff152a86c059185f3ca31ebc4db9a8d3325595584290cdd34ddb6eba`）。
- 2026-11-30 最终探针与视觉复核：主题修复后从当前源码重跑 `/tmp/mp-pc01-probe-after-r13/`，27/27 通过，27 张 PNG + 27 个 TXT，0 条 `OVERLAP`；日志 `/tmp/mp-pc01-probe-r13.log`（SHA-256 `00b879f0d809bbed3869f73e26a9bdb05aeb83e35673e96f98510bf3eda78e27`）。按机型/方向制作 `/tmp/mp-pc01-probe-visual-audit-r13/` 四张总览并逐张检查全部 27 个场景，未发现新增裁切、遮挡、错位或工具行截断；两张竖屏房间图确认选中下划线为暗色主题浅蓝。该证据仍是 widget 探针，不替代 Android 真机或双机验证。
- 2026-11-30 当前 release APK：`0.4.16-pc01.3` 三个 ABI 均构建成功。applicationId `cn.sakuralovesmile.mediaplayer`，versionCode `1795512761`，minSdk 24、targetSdk 36、compileSdk 37。arm64-v8a 为 52,506,623 字节，SHA-256 `6a4a29e5a37fec1beb2b1518d492cfb7857fbe3f512aa503d73e0e05130d2b96`；armeabi-v7a 为 43,708,797 字节，SHA-256 `55e76863a3d28ebaec4ca4ed1451d781b9b1a491904941f508e8be2f2f5bbc07`；x86_64 为 61,658,370 字节，SHA-256 `7806d9800b3c0205c2fc35b51403dc1e0e4616306f4f77c5d3052525bb35c94b`。`aapt dump badging` 核对元数据；三个包均通过 `apksigner verify`（APK Signature Scheme v2），证书 DN `C=US, O=Android, CN=Android Debug`，证书 SHA-256 `766b6a19522b4da7a46729ee552ec0b16ca9a6fedf3d6e9affd4acd6a92cad98`。arm64 DEX 仍含 `setImmersive`、`Window.getInsetsController`、status/navigation bars 的 `hide/show` 与 transient behavior。当前 `adb devices -l` 与 `adb mdns services` 均为空，未安装、未回读真机版本。
- 2026-11-30 当前 macOS 冒烟：从主题修复后的源码重新构建并启动 debug app，实际播放从 02:53 持续推进到 03:47、04:25；横屏进度/左右时间/左右工具组/右下退出全屏按钮可见，点击后切竖屏，顶栏仅返回/锁定/更多、常驻进度与工具行及右下进入全屏按钮可见，再切回横屏，两种布局均无溢出。冒烟后应用已退出。构建日志 `/tmp/mp-pc01-macos-r13.log`（SHA-256 `8eca37779262a80bfd18b27a640d80c9534002c5313a35c52f7fc81b02ad40c5`）。
- 2026-11-30 覆盖率复核更正：此前“PC01 新增行未命中均为 0”的表述过宽，当前以完整测试覆盖率 `/tmp/mp-pc01-full-coverage-r13.lcov` 复核，`player_page.dart` 为 1927/2112（91.24%），新增可执行行仍有 11 条未命中，位于连续播放会话重置、聊天面板切换分支、非房间详情回退、续播提示与弹幕回调；不宣称新增行 100% 覆盖。`watch_room_chat.dart` 的未命中主要是 macOS widget 测试无法进入的 `Platform.isAndroid` 语音控件分支及房间结束/语音错误展示。定向四文件 211/211 与完整 1797/1797 均通过，覆盖率只作补充证据，不替代真机、双机或视觉验收。
- 2026-11-30 消息层边界补强：新增 `changing the message client clears and resubscribes`，验证切换 client 时清空旧消息、取消旧订阅、旧 client 迟到消息不显示、新 client 消息正常显示；新增 `the chat pill labels every non-idle voice phase`，逐一验证来电/等待接听/连接中/通话中四种胶囊文案与点击入口。分别取消重新订阅、把“等待接听”改为“等待对方”后，两条用例均按预期失败；生产源码恢复后聊天套件 24/24 通过，`watch_room_chat.dart` SHA-256 仍为 `453185c46d90a62ce6727874828e6e7735dd11145df117697c6ac06b08c639d5`。

- 2026-11-30 消息层边界补强后的最终门禁：两条新增用例恢复后聊天套件 24/24 通过；按附录 B 顺序再次复跑得到 `Got dependencies!`、`layering ok`、`No issues found! (ran in 5.2s)`、`+1799: All tests passed!`，日志 `/tmp/mp-pc01-final-gates-r14.log`（SHA-256 `0a146f8deed357c65a59b2bfe18f98ebb54976925f63ce1ca513767913dddd0e`）。两项变异日志 `/tmp/mp-pc01-chat-r14-mutation.log`（SHA-256 `cadd4221cf86044bfa1295dce3ce8bda55a44feb44b53e0108e0857e4f8f04d0`）。本轮只新增测试与本记录，生产源码和 `0.4.16-pc01.3` APK 未变。
- 2026-11-30 证据脱敏分类：复查最终门禁、覆盖率、探针、APK 与 macOS 日志及本任务记录，敏感标记命中均为既有单测使用的合成 fixture 地址、`api_key` 参数名或审计术语；没有真实服务器地址、授权头值、token 或凭据。原始日志保留在 `/tmp` 供哈希核对，未写入仓库。
- 2026-11-30 最终规格人工复核：独立审查代理因服务 403 未产出结果后，按 D1–D11、T5–T11 逐项对照当前源码、测试、探针、门禁、APK 与 macOS 证据，并复查 D9 保留项，未发现新的本地实现偏差。T5.4 仍因无 Android 连接设备未完成，T11.3 仍因未获双机联调确认且无设备未完成；阶段 A、阶段 B 与目标均保持未完成。
- 2026-11-30 收尾：按用户要求，暂时不进行真机验收及其他会影响正常工作的操作。本地实现、1799/1799 全量测试、27 场景探针、macOS 冒烟、`0.4.16-pc01.3` APK 和执行记录均已收尾；T5.4 与 T11.3 转为暂缓验收项，阶段 A/B 保持 **实现中**。本轮只更新文档与任务状态，未运行设备操作、提交、推送、合并或发布。
- 2026-11-30 暂时放行：用户明确要求在真机验收和双机联调完成前，暂时标记为 **暂时放行**。当前状态改为暂时放行，但验收结论仍为未验收；T5.4 与 T11.3 保留为待补项。阶段 A/B 已按用户授权提交为 `b934933`，未推送、未合并。
- 2026-11-30 合并与发布准备：解决 main S83 与本任务控件改动的两处冲突后，PR #22 的四项 CI 检查通过，L3 深度安全审查无发现；PR #22 已合并到 `main`（`eaca3da`）。本次按用户授权准备 `v0.4.16`，版本为 `0.4.16+1796008961`，更新说明见 `release/notes/v0.4.16.md`；T5.4 与 T11.3 仍暂缓，任务状态保持 **暂时放行**，不表示已验收。
- 2026-11-30 `v0.4.16` 发布前门禁：按附录 B 顺序运行服务 `dart pub get`、`bash tool/check_layering.sh`、`flutter analyze`、`flutter test`，结果分别为 `Got dependencies!`、`layering ok`、`No issues found! (ran in 7.3s)`、`+1799: All tests passed!`；日志 `/tmp/mp-pc01-release-gates.log`，SHA-256 `44c3e82cce5ccbd811adcc5742ae29c64eb8651f21ad83d82e09404ddeb95da5`。`git diff --check` 通过。
- 2026-11-30 `v0.4.16` 正式发布：发布提交 `8a9a761` 推送后 `app-ci` 运行 `46347203231` 通过；新提交的 L3 深度安全审查无发现。标签 `v0.4.16` 指向 `8a9a7618e3486b69dd0f3c5149e212d6856a80e0`，Release 流水线 `46348556879` 的校验、Android、Windows、macOS、GHCR 与发布 job 全部成功。GitHub Release 为 `https://github.com/SakuraLoveSmile/Media-Player/releases/tag/v0.4.16`，`publishedAt=2026-11-30T03:48:50Z`，非 draft、非 prerelease，正文与仓库更新日志一致。独立下载并复算的三个资产 SHA-256 均与 GitHub `digest` 相同：`MediaPlayer-android.apk` 154,966,148 字节 / `4ea2f38210bc1af47d23b09a3b5d24fc60d96d541de4b30c8eb16452edee2aa4`；`MediaPlayer-macos.zip` 57,346,811 字节 / `88ca73da6e1fd6be57d463af439cc0f2e2005b8824f2a3fe1dcbc7983a207dc8`；`MediaPlayer-windows-x64.zip` 44,484,762 字节 / `74347b93c17c021d2ff3ddfe149d03000abe9a6673359f7ae09929978fb749c5`。APK 元数据为 `versionName=0.4.16`、`versionCode=1796008961`、targetSdk 36、三个 ABI，签名证书 SHA-256 `766b6a19522b4da7a46729ee552ec0b16ca9a6fedf3d6e9affd4acd6a92cad98`；macOS `Info.plist` 为 `0.4.16` / `1796008961`，Windows zip 含 `media_player.exe`。GHCR `ghcr.io/sakuralovesmile/media-player-watch-together` 的 `v0.4.16`、`sha-8a9a7618e3486b69dd0f3c5149e212d6856a80e0` 与 `latest` 均解析到同一多架构索引摘要 `sha256:c3d395b3f2e49b16881cdf129aec9d791e20bc9598f25919d92d7790ad49beb6`。T5.4 与 T11.3 仍暂缓，任务状态保持 **暂时放行**，不表示已验收。

### 完成审计（2026-11-30）

| 要求 | 当前证据 | 结论 |
| --- | --- | --- |
| D1：WT05 三项决定变化 | `docs/tasks/20261128-mp-wt05-room-chat-voice.md:58` 已追加指定指向 | 本地有证据 |
| D2：方向键位置、图标、tooltip、显示/锁定条件 | `player_page.dart` 的 `_orientationButton` 与两处挂载；`control layout (PC01)` 方向图标/位置/锁定用例；27 场景探针 | 本地有证据 |
| D2：横屏沉浸、竖屏/离开恢复、独立异常处理 | `screen_orientation.dart` 7 个平台通道用例；`MainActivity.kt`；arm64 APK DEX 的 `setImmersive`/`hide`/`show` 静态证据；macOS 横竖往返 | 本地有证据；Android 系统栏真机行为见 T5.4 |
| D3：控件栏无音量，更多始终有音量 | `_playbackTools` 无音量分支，`_openOptionsSheet` 始终传 `volumeControl`；探针与播放页测试 | 本地有证据 |
| D4：48dp 布局/36dp 视觉、StadiumBorder、配色、12/18/6/14sp、固定宽度左对齐 | `player_tool_pill.dart`；`tool pills keep their stadium shape and visual contract`、`fixed-width tool pills align their content left` 及生产变异检查 | 本地有证据 |
| D5：横屏时间左右分布、热力图 ±24、2dp 迷你进度与 200ms 淡入 | `control layout (PC01)` 的时间/热力图/迷你进度用例；两档横屏探针 | 本地有证据 |
| D6：竖屏进度行最右方向键、48dp 常驻行、隐藏后仍交互、等待状态进标题 | 竖屏 dock/自动隐藏/等待状态测试；两档竖屏探针；macOS 实机冒烟 | 本地有证据 |
| D7：flow/fly/badge、未读、切显示/方向/锁屏/侧栏不补播、来电入口 | `room messages (PC01)` 18 条集成用例与状态矩阵；横竖屏房间探针 | 本地有证据 |
| D8：消息几何/样式、配色、`我`、输入、菜单、侧栏/标签、语音胶囊、共用聊天主体 | `watch_room_chat_test.dart` 24 条用例，含 flow/fly 精确样式、菜单度量、20 条队列、24dp 跟车、client 重订阅、四种语音文案与变异检查；侧栏/聊天/详情探针 | 本地有证据 |
| D9：三键、标题/直连、跳过/下一集、手势/锁定/PIP、更多顺序/字幕边距、弹幕设置、大厅入口、输入失败、房间 1x | D9 逐项源码审计；三键尺寸/居中测试；相关既有测试在全量 1799 中通过；macOS 实际播放 | 本地有证据 |
| D10：不做协议拆分/底部聊天弹窗/标签内输入/常驻同步提示/桌面全屏/额外播放功能 | 当前 diff 无服务端、协议、持久化键、依赖或窗口管理改动；禁止项扫描为空 | 本地有证据 |
| D11：沿用/新增 key | 测试与探针按 key 定位；27 个 TXT 输出对应控件几何 | 本地有证据 |
| T5.1：指定 `control layout (PC01)` 测试组 | `player_page_test.dart` 当前 167/167；三键、方向、dock、迷你进度、等待、未知时长等用例 | 本地有证据 |
| T5.2：两档 × 横竖 × 六场景截图 | `/tmp/mp-pc01-probe-after-r13/` 27 PNG + 27 TXT，0 条 `OVERLAP`；四张总览逐张复核 | 本地有证据 |
| T5.3：附录 B 四道门禁 | `/tmp/mp-pc01-final-gates-r14.log`：`Got dependencies!`、`layering ok`、`No issues found!`、`+1799: All tests passed!` | 本地有证据 |
| T5.4：小米 10 / 一加 Ace 5 真机 | `adb devices -l` 与 `adb mdns services` 均为空；没有安装、三次横竖往返、系统栏、后台/PIP、刘海/边缘手势、字体放大或设备版本回读证据 | **暂时放行，真机验收暂缓** |
| T5.5：macOS 冒烟 | 当前 debug 构建实际播放 02:53→03:47→04:25，横竖往返、方向键与常驻行可见、无溢出；日志 `/tmp/mp-pc01-macos-r13.log` | 本地有证据 |
| T5.6：WT05 指向 | WT05 指定追加行存在 | 本地有证据 |
| T5.7：执行记录 | 本文件文末执行记录含 r13/r14 证据与已知覆盖缺口 | 本地有证据 |
| T5.8：授权后单独提交/合入阶段 A | 用户后续授权提交全部改动；已提交 `b934933` / `ad12631` / `0ac620b`，经 PR #22 合并到 `main`（`eaca3da`），并发布 `v0.4.16` | 提交、合并与发布已完成 |
| T6：新增消息组件、client 状态与测试 | `models.dart`、`watch_together_client.dart`、`watch_room_chat.dart`；24 条聊天测试 | 本地有证据 |
| T7：片源弹幕 `topInset` | `danmaku_overlay.dart` 与 3 条轨道测试；房间探针 | 本地有证据 |
| T8：横屏侧栏、返回优先关闭、来电/未读/不补播 | 横屏集成用例、动画中间帧与侧栏探针 | 本地有证据 |
| T9：竖屏聊天/详情、默认聊天、未读与 fly 规则 | 竖屏集成用例、标签精确视觉测试与两张竖屏房间探针 | 本地有证据 |
| T10：删除旧组件、大厅共用主体、文案 | `lib`/`test` 对 `WatchLiveDanmaku`、`WatchDanmakuButton`、`showChat` 搜索为空；大厅测试在全量门禁中通过 | 本地有证据 |
| T11.1：阶段 B 两档房间与三张附加探针 | `/tmp/mp-pc01-probe-after-r13/` 含全部场景，0 条 `OVERLAP` | 本地有证据 |
| T11.2：阶段 B 四道门禁 | 同一份 r14 门禁日志，1799/1799 | 本地有证据 |
| T11.3：授权双机联调 | 未获用户确认且无设备；没有三显示方式、侧栏/返回、未读、`我`、跨机配色或语音入口的双机证据 | **暂时放行，双机联调暂缓** |
| 构建与静态交付 | `0.4.16-pc01.3` 三 ABI 元数据、SHA-256、v2 签名、DEX；`git diff --check`；PR #22 合并后主工作区 HEAD `eaca3da` 且干净；探针不在仓库 | 本地有证据 |
| `v0.4.16` 正式发布 | Release `46348556879` 全部 job 成功；三个资产独立下载复算的 SHA-256 与 GitHub `digest` 一致；APK/macOS 版本与签名/结构已核对；GHCR 三个标签同摘要 | 线上有证据 |
| 约束与状态 | 15 个改动文件命中白名单；依赖/服务 diff 为空；未碰播放地址、转码、会话解析或持久化键；已通过 PR #22 合并（`eaca3da`）并发布 `v0.4.16` | **暂时放行**；未验收，只有用户可确认 **已验收** |
