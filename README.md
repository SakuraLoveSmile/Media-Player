# Media Player

跨 Android / Windows / macOS 的 Emby 媒体库客户端。M0–M2 已完成（macOS + Android 签核，Windows 为 M2-W 待验收），F4 已接入反馈组件与在线更新。

- 技术栈：Flutter 3.47.7 + media_kit/libmpv
- 目标：局域网 HTTP 直连 Emby；公网经 frp HTTPS；LAN 下视频不转码
- 当前进度：
  - macOS：直连 H.264 1080p、HEVC Main10 4K、HEVC 4K MKV 通过
  - Android 真机（Mi 10）：HEVC 4K MKV 直连通过
  - Windows 11 x64：release 构建直连 HEVC 4K MKV、H.264 1080p MKV 通过（`directPlay=True`，无转码）
  - 工程：B1 三平台 CI 绿；B3 探测/登录/持久化/重启恢复在真实 Emby 通过（见 `docs/b3-notes.md`）
  - F1：双地址登录页在 macOS 实机登录成功并重启恢复（见 `docs/f1-notes.md`）
  - B4：视图/分页/详情/季集/图片在真实 Emby 通过（见 `docs/b4-notes.md`）
  - F2：媒体库页在 macOS 实机加载 13 个视图与真实海报（见 `docs/f2-notes.md`）
  - B5 + F3：macOS release 与 Android（Mi 10）真机直连起播、暂停跨心跳、退出位置落盘、续播误差 <1s、退出会话归零（见 `docs/b5-notes.md`）
  - M2：macOS + Android 已签核（见 `docs/m2-signoff.md`）；Windows 拆为 M2-W，验收条件见契约 §8.1
  - F4：反馈组件（feedback_widget 0.17.0，唤醒后示范手绘圈选，宿主托管入口/唤醒/边缘反射设置、关闭前确认未提交内容，含宿主诊断日志采集）+ 设置页 + 在线更新（检查/下载/三平台安装）已实现并发布 `v0.4.15`（见 `docs/f4-notes.md`）；真机更新体验待确认
  - WAN：公网 HTTPS 直连在 OnePlus 实机验证；0.4.6 同步卡片地址到登录配置，0.4.7 修复 http:// 公网地址导致 PlaybackInfo 301 的播放失败
  - MP-TT01 / MP-WT01：离线下载/播放、MPV 画质设置、自建服务一起看（已合入 main，验证与测试版发布记录见 `docs/tasks/20261114-mp-wt01-watch-together.md`）
  - MP-PC01：播放器横竖屏控件与一起看消息分区已发布 `v0.4.16`；Android 真机与双机联调暂缓（见 `docs/tasks/20261129-mp-pc01-player-controls-layout.md`）
  - MP-WT06 + MP-SEARCH-CN：一起看房间页卡片化与搜索选片入口、中文/拼音模糊搜索已发布 `v0.4.17`；模糊搜索的真实服务器体验待确认（见 `docs/tasks/20261201-mp-wt06-room-page-style.md`、`docs/tasks/20261201-mp-search-cn-fuzzy.md`）
  - PGS、HDR：待验证

## 文档

- [技术栈决策](docs/adr/0001-tech-stack.md)
- [Emby 客户端契约](docs/contracts/emby-client-contract-v1.1.md)
- [M0 签核](docs/m0-signoff.md)
- [B2 直连 PoC](docs/b2-poc.md)
- [开发环境与构建](docs/dev-setup.md)
- [F4 反馈与在线更新](docs/f4-notes.md)
- [发布与在线更新流程](docs/release.md)

## 构建

```bash
export LANG=en_US.UTF-8
~/devsdk/flutter/bin/flutter pub get
~/devsdk/flutter/bin/flutter build macos --release
~/devsdk/flutter/bin/flutter build apk --release --split-per-abi
~/devsdk/flutter/bin/flutter build windows --release
```

必须使用 `~/devsdk/flutter`（3.47.7）；PATH 中的 3.41.3 不可复现。详见 `docs/dev-setup.md`。

## 反馈与在线更新

- 反馈：亮色灵感球 + 视口截图（登录页地址/用户名自动遮罩），设置页「问题反馈」可主动呼出；
  「灵感球样式」（小把手/贴边/隐藏；隐藏只作用于闲置收起状态）与「唤醒灵感球」
  （双指长按/三指上滑/双指双击）保存在本机，与反馈面板内的同名设置共用一份宿主偏好。
  release 构建默认连接生产反馈服务（debug 默认关闭）。
- 更新：release 构建启动时静默检查 GitHub Releases，设置页「检查更新」可手动触发；
  默认接受正式 Release（`vX.Y.Z`）；设置切到「预览版」可检查 `vX.Y.Z-pilot.<build>` 测试版。下载后校验 SHA-256，再按平台安装。
- 发布：打 `vX.Y.Z` 标签并推送后，`.github/workflows/release.yml` 构建三平台产物并创建
  Release（资产名是更新契约）；每个版本在 `release/notes/vX.Y.Z.md` 手写面向用户的更新说明，
  它会同时显示在 GitHub Release 和应用内更新弹窗（见 `docs/release.md`）。

## Windows 冒烟

- 工程：`spike/windows_smoke/`
- CI：`.github/workflows/windows-smoke.yml`（`windows-latest` 构建并上传 artifact）
- 使用说明见 `spike/windows_smoke/README.md`

## 约束

- 不提交任何服务器地址、账号、密码或 token。
- 播放层必须封装在 `PlaybackEngine` 后，可替换。
