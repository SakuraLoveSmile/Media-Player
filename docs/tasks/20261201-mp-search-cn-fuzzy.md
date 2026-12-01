# 20261201 普通搜索中文与拼音模糊匹配

- 状态：待体验
- 基线：`main@eab4115be82c1d26440fcde820c700515ef5d421`
- 分支：`codex/feat/20261201-mp-search-cn-fuzzy-chinese-fuzzy-search`
- 工作树：`/Users/sakurasep/Documents/Code/Project/Project Worktree/personal-mediaplayer/20261201-feat-mp-search-cn-fuzzy-chinese-fuzzy-search`
- 交付约束：应用户授权已提交并创建草稿 PR #24；未合并、未发布，工作树保留供用户体验。

## 范围

- 普通搜索支持中文精确、前缀、包含、跳字、错字，以及全拼、拼音首字母匹配。
- 支持简繁体、大小写、空格和标点归一化；`bhzj`、`binghai`、`冰战`、`冰海占记` 均可匹配《冰海战记》。
- 服务端 `SearchTerm` 结果与本地标题索引结果并行获取、按分数合并、按 id 去重，最多 60 条。
- 不改搜索页布局、样式、播放、收藏、一起看协议或服务端。

## 匹配规则

- 标题预计算归一化文本、无声调全拼和首字母；无法转换的单字保留原字符并降级。
- 匹配级别：精确 > 前缀 > 包含 > 子序列 > 错字容错。
- 字段权重：中文标题 > 全拼 > 首字母；同分按名称、id 稳定排序。
- 单字只做包含匹配；跳字与首字母匹配要求至少 2 个字符；错字容错要求至少 3 个字符。
- 错字容错默认允许 1 次编辑，查询长度达到 8 时允许 2 次编辑。

## 本地索引与安全边界

- 新增 `pinyin: ^3.3.0`，无 codegen、无 mock 框架。
- `LibraryService.listSearchableItems` 分页读取 `/Users/{userId}/Items`，不发送 `SearchTerm`。
- 普通搜索索引类型为 `Movie,Series,BoxSet,Person`，每页 200 条，循环取完并按 id 去重。
- scope 为当前 `activeServerId + userId`；快照位于 Application Support 的 `search_index_v1/`，文件名是 scope 的 SHA-256。
- 快照版本为 1，包含 scope、构建时间和条目；临时文件写入后原子替换。损坏、旧版本或 scope 不匹配时忽略。
- 缓存有效期 24 小时；新鲜缓存直接复用，过期重建失败回退旧缓存，首次构建失败由控制器静默降级。
- 条目只保存 `id/name/type/imageTag/productionYear/played/isFavorite/unplayedItemCount`。
- 不保存授权 URL、token、header，不写入现有安全 KeyValueStore，也不进入备份白名单。

## 搜索合并

- 服务端与本地索引并行执行，继续使用 `_seq` 丢弃过期应答。
- 服务端有结果时立即展示；服务端为空且本地仍在构建时保持加载态。
- 本地命中排在前面；重复 id 保留服务端返回的更完整 `MediaItem`，但采用本地排序位置。
- 本地索引失败不影响服务端结果；服务端失败且本地有命中时展示本地结果，否则保留原错误文案。

## 验证证据

定向测试已通过：

- `test/data/library/search_text_index_test.dart`：8 项。
- `test/data/library/library_search_index_test.dart`：8 项。
- `test/data/library/library_repository_test.dart`：54 项，包含无 `SearchTerm` 的分页索引查询。
- `test/features/search/search_controller_test.dart`：20 项，包含并行合并、慢索引、失败降级、过期应答与 60 条上限。
- `test/app/search_page_test.dart`：14 项，包含 `bhzj` / `冰海占记` 与类型筛选。

合同质量门已依次通过：

- `(cd services/watch_together && /Users/sakurasep/devsdk/flutter/bin/dart pub get)`：通过。
- `/Users/sakurasep/devsdk/flutter/bin/flutter pub get`：通过。
- `bash tool/check_layering.sh`：`layering ok`。
- `/Users/sakurasep/devsdk/flutter/bin/flutter analyze`：`No issues found!`。
- `/Users/sakurasep/devsdk/flutter/bin/flutter test`：`1826` 项全部通过。
- `/Users/sakurasep/devsdk/flutter/bin/flutter build macos --debug`：通过，产物 `build/macos/Build/Products/Debug/Media Player.app`；仅有现有 media_kit / screen_brightness 插件警告。

## 未验证项与体验步骤

- 仅自动化验证通过，真实服务器体验未做；当前代理未获得可用的已登录 Emby 会话。
- 体验时在普通搜索依次输入 `bhzj`、`binghai`、`冰战`、`冰海占记`，确认均能找到《冰海战记》。
- 切换电影、剧集、合集、演员筛选，确认本地结果继续按类型收敛。
- 切换服务器或用户后确认标题索引不会串用。

## 保留与后续合入

- 功能提交：`d2acdc7 feat(search): 增加中文与拼音模糊匹配`。
- PR：[#24](https://github.com/SakuraLoveSmile/Media-Player/pull/24)（草稿，待体验）。
- 工作树保留原因：供用户按上述步骤体验；提交和 PR 已获授权，合并尚未授权。
- 后续合入节点：用户体验确认并明确授权合并后，在目标分支复跑质量门，再按项目约定清理本任务 worktree 并复查 `git worktree list`。
