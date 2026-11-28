# MediaPlayer 一起看服务

独立 Dart 标准库服务，只同步房间/时间线，不代理视频。一个实例绑定一个 Emby 服务器；房间仅内存保存，重启后结束。不依赖 Tigerest 服务或账号。协议见仓库 `docs/contracts/watch-together-v1.md`。

```sh
cd services/watch_together
dart pub get
EMBY_URL='http://your-emby:8096' EMBY_SERVER_ID='your-server-id' \
  HOST=127.0.0.1 PORT=18444 dart run bin/server.dart
```

`EMBY_URL` 必须是管理员配置且信任的 Emby 地址（支持 `/emby` 前缀），不能含账号、query 或 fragment。`EMBY_SERVER_ID` 必须匹配该 Emby 的 Id。服务使用成员自己的会话核实身份和媒体版本权限，不需要 Emby 管理员 API Key。不要把服务暴露为任意上游代理。

## Emby Server 4.10.2.0 的登录核验

此版本的 `GET /Users/Me` 会返回 500。`GET /Users/{Id}` 读取指定账号的资料，管理员可读取其他账号，无法用它证明令牌归属。仓库附带的 Emby 插件从 Emby 已认证请求中取得当前用户，只返回用户 ID、昵称、管理员标记及播放权限标记。服务按该账号可见媒体库校验影片。客户端沿用已有登录。

1. 在具有 .NET 8 SDK 的机器上，准备与服务器相同版本的 Emby 程序目录（包含 `MediaBrowser.Controller.dll` 等程序集）。从仓库根目录执行：

   ```sh
   dotnet build services/emby_watch_identity/WatchIdentity.csproj -c Release -p:EmbyServerDir=/absolute/path/to/emby/system
   ```

2. 将产物 `services/emby_watch_identity/bin/Release/net6.0/MediaPlayer.WatchIdentity.dll` 复制到 **Emby 数据目录**下的 `plugins/`，安排重启 Emby 使插件加载。重启会中断当前播放。
3. 升级一起看服务至含本修复的版本，将其环境变量设为 `EMBY_IDENTITY_MODE=plugin` 并重建该容器。此模式向固定的 Emby 地址请求 `GET /MediaPlayer/WatchIdentity`。插件缺失时返回配置错误；令牌失效或用户不匹配时拒绝入房。现有支持 `/Users/Me` 的上游继续使用默认 `legacy` 模式。
4. 使用两个独立账号验证建房、加入、起播、互相暂停。需要回退时恢复原一起看镜像和环境，重建一起看容器；在维护窗口移除该 DLL 并重启 Emby。一起看容器重建会结束内存房间。

## 使用预构建镜像

MediaPlayer 发布流程额外构建一起看服务镜像，发布到 GHCR：

```text
ghcr.io/sakuralovesmile/media-player-watch-together:<MediaPlayer版本标签>
```

支持 `linux/amd64`、`linux/arm64`，Docker 自动选择宿主机架构。版本标签与客户端 Release 一致（例如 `v0.4.8-pilot.1794895367`）；测试版不会更新 `latest`，只有正式 `vX.Y.Z` 发布会更新。生产使用明确版本或工作流摘要中的 `@sha256:…`，便于回退。

```sh
# 将版本替换为已成功完成 watch-image 构建的 Release 标签。
WATCH_VERSION='v0.4.8-pilot.1794895367'
docker run -d --name media-player-watch --restart unless-stopped \
  -p 127.0.0.1:18444:18444 \
  -e EMBY_URL='http://your-emby:8096' \
  -e EMBY_SERVER_ID='your-server-id' \
  "ghcr.io/sakuralovesmile/media-player-watch-together:$WATCH_VERSION"
```

容器内的 `127.0.0.1` 指向容器自身；`EMBY_URL` 应填写容器可访问的 Emby 地址。无需挂载数据卷，也无需管理员 API Key。首次发布后，仓库维护者需在 GHCR 包设置中确认可见性为 Public，才支持匿名 `docker pull`；Private 包需要先登录 GHCR。

维护者可在 GitHub Actions 的 **watch-image → Run workflow** 填写已有版本标签，单独补建镜像，不重建三个客户端；补建旧版本时保持 `update_latest` 关闭（默认），避免覆盖当前正式版。正式发布与 Pilot 发布自动调用相同工作流，源代码固定到发布验证解析的 SHA。每次发布前先分别启动 amd64、arm64 镜像并检查健康接口；服务或镜像工作流的 PR/main 变更只构建检查，不推送镜像。工作流摘要提供版本地址和镜像 digest。

也可自行构建：

```sh
docker build -t media-player-watch .
docker run -d --name media-player-watch --restart unless-stopped \
  -p 127.0.0.1:18444:18444 \
  -e EMBY_URL='http://your-emby:8096' -e EMBY_SERVER_ID='your-server-id' \
  media-player-watch
```

供其他设备使用时，在自己管理的反向代理配置 HTTPS 与 WebSocket Upgrade，指向本地18444；客户端配置该 HTTPS 服务地址。HTTP只适合受信任局域网调试，公网不要明文发送会话。此仓库不自动部署、不修改防火墙。原生客户端不带 Origin；浏览器Origin默认拒绝。

检查 `GET /watch/v1/health` 应返回 `{"data":{"enabled":true,"protocol":1}}`。默认普通房间4人、Emby管理员创建20人、最多50房间；房间24小时到期，断线座位60秒，全员断线保留5分钟，ready等待15秒。服务端不记录会话/票据/房间码/媒体业务日志，不落盘保存成员身份。

本地测试从仓库根运行：

```sh
/Users/sakurasep/devsdk/flutter/bin/flutter test --no-pub test/data/watch_together/server_test.dart
```

测试使用回环HTTP/WebSocket和注入身份/媒体验证器，不访问真实 Emby。生产连通性、真实多账号权限和跨网络音视频同步需部署者另行验收。

## 错误码排查表

上游失败与鉴权失败都会以 `{ "error": { "code": "...", "message": "..." } }` 返回，`message` 是固定安全文案，不含上游 URL、token 或异常正文。按返回的 `code` 逐项排查：

| code | HTTP 状态 | 含义 | 运维排查建议 |
| --- | --- | --- | --- |
| `EMBY_TIMEOUT` | 503 | 上游连接、请求或读响应超时 | 检查容器到 Emby 的网络与端口连通性、Emby 是否过载或磁盘/转码队列卡住；必要时用构造参数调大上游超时 |
| `EMBY_UNREACHABLE` | 503 | 无法建立到 Emby 的连接（TLS/DNS/连接被拒/HTTP 层错误） | 从容器内测试 `EMBY_URL`（含 `/emby` 前缀）、核对协议与端口、确认证书对域名有效且容器信任该 CA；容器内 `127.0.0.1` 指向容器自身 |
| `EMBY_UPSTREAM_ERROR` | 502 | Emby 返回非 200（401/403/404 已单独归因） | 查看 Emby 日志与响应体，确认 Emby 服务健康、反代未拦截；核对服务与 Emby 的版本兼容性 |
| `EMBY_BAD_RESPONSE` | 502 | 响应不是预期 JSON、顶层形状不符或超过 1MiB | 确认 `EMBY_URL` 指向 Emby 本体而不是欢迎页/门户页或另一套 API；检查反代是否改写了响应 |
| `EMBY_CONFIG` | 503 | 配置的身份接口返回 404，通常是地址配置错误 | 核对 `EMBY_URL`（含 `/emby` 前缀）与 `EMBY_SERVER_ID` 是否指向同一台 Emby；核对身份模式及对应接口，插件模式还需检查 Emby 已加载 DLL |
| `EMBY_UNAVAILABLE` | 503 | 其它未归因的上游异常 | 查看服务日志中的错误类型与 Emby 侧状态；保持与上一可用镜像一致的配置 |
| `AUTH_INVALID` | 401 | Emby 会话已失效、身份或服务器 ID 不匹配、上游 401/403 | 让成员在客户端重新登录绑定的 Emby；确认 `EMBY_SERVER_ID` 与该服务器一致 |
| `ITEM_FORBIDDEN` | 403 | 成员对该影片或版本无权限，或条目路径 404、无可用播放源、时长不可用 | 在 Emby 中确认该成员可播放此影片与所选版本；确认影片未被删除或移出媒体库 |

上游请求超时默认 8 秒，同时作用于连接、请求与读响应；在自建或自测场景可通过 `EmbyWatchVerifier` 的 `timeout` 构造参数调整，生产环境建议先用默认值并修复网络。错误体、服务日志与客户端反馈附件都不会出现上游 URL、token 或房间码；不要为了排查把它们写进配置的 URL。

客户端把可疑上游失败显示为具体中文文案，并提供「重试」；反馈附件中的 `watch.*` 事件只带事件名、`status`、`durationMs`、`code`，可用来判断是超时、连不上还是上游报错。


## 客户端使用

1. 每位成员在 MediaPlayer 登录此服务绑定的同一个 Emby 服务器，各用自己的账号。
2. 从首页“一起看”或设置底部“一起看”进入，填写服务 HTTPS 地址并确认信任；地址可填写站点根路径（自动补 `/watch/v1`）或完整API前缀。
3. 选择电影/剧集单集及版本创建房间，或从详情/季页的“一起看”按钮带入选片；将六位房间码告诉朋友。
4. 成员加入后点“开始放映”，加载就绪后统一开始；任何成员可播放/暂停/拖动/换片。退出播放器保留房间，点“离开房间”才退房；房主可移出成员或解散。

Nginx 需要区分房间 API 的普通 HTTP 请求和 WebSocket 握手。在 `http` 上下文加入下面的映射。若站点配置文件由 `http` 下的 `include` 引入，可以放在该文件的 `server` 块前。

```nginx
map $http_upgrade $mp_watch_connection {
    default upgrade;
    ''      close;
}
```

将下面的 `location` 放入已配置证书的 HTTPS `server`，使普通建房和加入请求能够传递 JSON 请求体。

```nginx
location /watch/v1/ {
    proxy_pass http://127.0.0.1:18444;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $mp_watch_connection;
    proxy_set_header Host $host;
    proxy_read_timeout 90s;
    proxy_send_timeout 90s;
    client_max_body_size 16k;
}
```

同步服务需要能访问配置的 Emby；客户端还需能独立访问自己的 Emby 播放端点。房间服务不分发视频，因此不能代替 Emby 外网访问配置。服务不支持通用任意账号/任意Emby上游。

### 房间聊天与 Android 语音

同房弹幕随服务启动即可使用，文字只在内存中保留到房间结束。双人通话通过房间连接交换 WebRTC 信令。要启用跨网络通话，请部署使用 TURN REST 临时凭证的 coturn，并给一起看容器配置以下两项。

| 配置项 | 值 |
| --- | --- |
| `WATCH_TURN_URLS` | 逗号分隔的 TURN 地址，例如 `turn:watch.example.com:3478?transport=udp,turn:watch.example.com:3478?transport=tcp` |
| `WATCH_TURN_SECRET_FILE` | 容器内只读密钥文件路径，例如 `/run/secrets/watch-turn`。文件内容与 coturn 的 `static-auth-secret` 相同，至少 32 字符 |

仅接受通话的两个成员会收到临时凭证。部署时启用 coturn 的 `use-auth-secret`，限制配额和带宽，禁止向内网、回环和组播地址中继。服务器位于 NAT 后面时，配置公网与内网地址映射。允许 TCP/UDP 3478 及配置的 UDP 中继端口范围进入主机和云防火墙。上线验证应强制使用 relay 候选，核对两端双向数据；随后用手机验证实际通话和挂断后麦克风释放。两项配置均省略时，房间提供文字聊天。
