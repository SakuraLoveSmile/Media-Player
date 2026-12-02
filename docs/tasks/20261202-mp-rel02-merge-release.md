# MP-REL02：合并 PR #23 / #24 并发布 v0.4.17

状态：实现中（合并与质量门已完成，等待 CI 发布与真机体验）。

## 范围

- 把两个待合并 PR 合入 `main`：PR #23（一起看房间页样式 + 搜索选片入口）、PR #24（中文与拼音模糊匹配）。
- 解决两侧重叠文件的冲突，按两边语义同时保留；随后发一个新正式版 `v0.4.17`。
- 不改搜索页以外的布局、不动一起看协议与播放器，也不重写两个 PR 已定的实现方向。

## 冲突与合并方式

- 两个分支都以 `main` 为基线（`eab4115`），互不包含，冲突集中在 4 个搜索相关文件。
- 合并顺序：先 `--no-ff` 合 PR #24（`a10423a`），再合 PR #23（`20e418b`）。
- `lib/features/search/search_controller.dart`：保留 PR #24 的服务端 / 本地索引并行合流与 `_merge`，把 PR #23 的 `episodes` 过滤与 `includeEpisodes` 并进新的 `_typesFor`（选片模式“全部”=`Movie,Series,Episode`）。
- `lib/features/search/search_page.dart`：构造控制器时同时传 `searchIndex` 与 `includeEpisodes: widget.selectionMode`。
- `test/app/search_page_test.dart`：两边各有一个装配 helper，合并成 `withServices(child, {searchIndex})` + `pumpSearch(tester, {searchIndex})`，保留 PR #23 的 `pumpSelectionSearch`。
- `test/features/search/search_controller_test.dart`：`build()` 同时接受 `searchIndex` 与 `includeEpisodes`。

## 验证

- `bash tool/check_layering.sh`：通过。
- `flutter analyze`：No issues found。
- `flutter test`：**1841 项全部通过**（PR #24 分支 1826 项 + PR #23 选片/房间页用例）。
- 真实 Emby 服务器联调：未做（与 PR #24 一样，当前没有可用会话）。

## 版本

- `pubspec.yaml`：`0.4.17+1796188827`；`AppConfig.appVersion` 同步为 `0.4.17`。
- 面向用户更新日志：`release/notes/v0.4.17.md`。
