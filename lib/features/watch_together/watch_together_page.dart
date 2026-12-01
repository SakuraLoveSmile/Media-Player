import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/network/url_normalizer.dart';
import '../../core/router/app_routes.dart';
import '../../data/library/library_service.dart';
import '../../data/models/media_item.dart';
import '../../data/watch_together/watch_together_client.dart';
import '../../ui/app_controls.dart';
import '../../ui/app_page.dart';
import '../../ui/theme/app_tokens.dart';
import 'watch_media_picker.dart';
import '../../ui/watch_progress_sync_controls.dart';
import '../../ui/watch_room_chat.dart';

class WatchTogetherPage extends ConsumerStatefulWidget {
  const WatchTogetherPage({
    super.key,
    this.initialItemId,
    this.initialSourceId,
  });
  final String? initialItemId;
  final String? initialSourceId;
  @override
  ConsumerState<WatchTogetherPage> createState() => _WatchTogetherPageState();
}

class _WatchTogetherPageState extends ConsumerState<WatchTogetherPage> {
  final _url = TextEditingController();
  final _code = TextEditingController();
  WatchTogetherClient? _client;
  LibraryService? _library;
  WatchMediaSelection? _selection;
  String? _error;
  bool _fromProgress = false;
  bool _serviceExpanded = false;

  /// Replays the most recent user action so a transient upstream failure can be
  /// retried in place instead of sending the user back through the picker.
  Future<void> Function()? _retry;
  bool _busy = false;
  bool _openingPlayer = false;
  String? _seenRoom;
  bool _wasConnected = false;
  int _lastLaunchRevision = -1;

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    _client?.removeListener(_changed);
    final voice = _client?.voice;
    if (voice != null) unawaited(voice.hangup().catchError((_) {}));
    if (!_openingPlayer) _client?.reportStatus('away');
    _url.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      final services = await ref.read(bootstrapProvider.future);
      if (!mounted) return;
      final client = services.watchTogether;
      if (client == null) {
        setState(() => _error = '一起看服务暂不可用');
        return;
      }
      _client = client;
      _library = services.library;
      _url.text = UrlNormalizer.display(client.baseUrl?.toString() ?? '');
      client.addListener(_changed);
      if (widget.initialItemId != null) {
        final item = await services.library.item(widget.initialItemId!);
        if (!mounted) return;
        _selection = WatchMediaSelection(
          item,
          widget.initialSourceId ?? item.mediaSources.firstOrNull?.id,
        );
      }
      _changed();
    } catch (_) {
      if (mounted) setState(() => _error = '无法初始化一起看，请检查登录与服务器连接');
    }
  }

  void _changed() {
    if (!mounted) return;
    final client = _client!;
    final room = client.room;
    if (room != null && _seenRoom != room.roomId) {
      _seenRoom = room.roomId;
      _lastLaunchRevision = room.playback.revision;
      _wasConnected = false;
    }
    // REST admission precedes the websocket handshake. Only the connected
    // lobby can announce participation, once per connection rather than once
    // per snapshot (which would otherwise echo its own status forever).
    final announce =
        room != null &&
        client.connected &&
        !_wasConnected &&
        !_openingPlayer &&
        ModalRoute.of(context)?.isCurrent == true;
    _wasConnected = client.connected;
    if (announce) {
      client.reportStatus('loading');
    }
    setState(() {});
    if (room != null &&
        client.connected &&
        !_openingPlayer &&
        ModalRoute.of(context)?.isCurrent == true &&
        (room.playback.state == 'waiting' ||
            room.playback.state == 'playing') &&
        room.playback.revision > _lastLaunchRevision) {
      _lastLaunchRevision = room.playback.revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_enterPlayer());
        }
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _retry = action;
    // A new attempt supersedes both the page banner and the client's copy of
    // the previous failure, so a stale reason cannot linger at the top.
    _client?.clearError();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(() => _error = _client?.error ?? '操作失败，请检查服务地址、登录与网络后重试');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _retryLast() {
    final action = _retry;
    if (action == null || _busy) return;
    unawaited(_run(action));
  }

  void _dismissError() {
    _client?.clearError();
    if (mounted) setState(() => _error = null);
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> _configure() => _run(() async {
    final value = _url.text.trim();
    if (value.isEmpty) {
      await _client!.configure(null);
      if (mounted) {
        _url.text = '';
        _serviceExpanded = true;
      }
      return;
    }
    final url = Uri.tryParse(value);
    if (url == null ||
        !url.hasAuthority ||
        !['http', 'https'].contains(url.scheme) ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment) {
      setState(() => _error = '请输入完整的 http(s) 服务地址，不含账号、查询参数或片段');
      return;
    }
    if (!await _confirm(
      '信任这个一起看服务？',
      '服务会使用当前 Emby 会话向它配置的服务器核验你的身份和播放权限。请只填写自己部署或信任的服务地址。更换地址会离开当前同步连接。',
    )) {
      return;
    }
    if (!mounted) return;
    await _client!.configure(url);
    // Show the Unicode domain again; the stored value and every request keep
    // the ASCII punycode canonical form.
    if (mounted) {
      _url.text = UrlNormalizer.display(_client!.baseUrl?.toString() ?? '');
      _serviceExpanded = false;
    }
  });
  Future<void> _pick() async {
    if (_library == null || _busy) return;
    final library = _library!;
    final item = await context.push<MediaItem>(
      AppRoutes.searchForWatchTogether(),
    );
    if (!mounted || item == null) return;
    try {
      final WatchMediaSelection? selection;
      if (item.type == 'Series') {
        selection = await Navigator.of(context).push<WatchMediaSelection>(
          MaterialPageRoute(
            builder: (_) =>
                WatchMediaPicker(library: library, initialItem: item),
          ),
        );
      } else if (item.type == 'Movie' || item.type == 'Episode') {
        selection = await resolveWatchMediaSelection(context, library, item);
      } else {
        return;
      }
      if (mounted && selection != null) {
        setState(() {
          _selection = selection;
          _fromProgress = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取片源，请重试');
    }
  }

  Future<void> _create() => _run(() async {
    final selection = _selection;
    if (selection == null) return;
    await _client!.create(
      itemId: selection.item.id,
      mediaSourceId: selection.sourceId,
      positionMs: _fromProgress
          ? selection.item.userData.position.inMilliseconds
          : 0,
    );
  });
  Future<void> _changeMedia() => _run(() async {
    final selection = _selection;
    if (selection == null) return;
    if (!await _confirm('换成这部并开始放映？', '服务会先核实所有成员对该影片和版本的播放权限，通过后一起加载新影片。')) {
      return;
    }
    await _client!.changeItem(
      itemId: selection.item.id,
      mediaSourceId: selection.sourceId,
    );
  });
  Future<void> _enterPlayer() async {
    final room = _client?.room;
    if (_openingPlayer || room == null || !(_client?.connected ?? false)) {
      return;
    }
    _openingPlayer = true;
    _lastLaunchRevision = room.playback.revision;
    try {
      await context.push(
        AppRoutes.playerFor(
          room.media.itemId,
          source: room.media.mediaSourceId,
          room: room.roomId,
        ),
      );
    } finally {
      _openingPlayer = false;
      if (mounted) {
        final current = _client?.room;
        if (current != null) _lastLaunchRevision = current.playback.revision;
        _client?.reportStatus('away');
        setState(() {});
      }
    }
  }

  static const double _contentMaxWidth = 840;

  @override
  Widget build(BuildContext context) {
    final client = _client;
    final room = client?.room;
    final selection = _selection;
    final enabled = !_busy && client != null;
    final error = _error ?? client?.error;

    return AppPage(
      title: '一起看',
      actions: [
        if (client != null && room != null)
          WatchChatButton(client: client, roomId: room.roomId),
      ],
      onBack: () => context.pop(),
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: SizedBox(
              width: double.infinity,
              child: ListView(
                key: const Key('watch-together-page'),
                padding: const EdgeInsets.fromLTRB(
                  AppMetrics.pageHorizontalPadding,
                  AppSpacing.sm,
                  AppMetrics.pageHorizontalPadding,
                  AppSpacing.xxxl,
                ),
                children: [
                  if (_busy || (client == null && error == null))
                    const Padding(
                      padding: EdgeInsets.only(bottom: AppSpacing.lg),
                      child: ClipRRect(
                        borderRadius: BorderRadius.all(
                          Radius.circular(AppRadii.capsule),
                        ),
                        child: LinearProgressIndicator(),
                      ),
                    ),
                  if (error != null) ...[
                    _WatchErrorBanner(
                      message: error,
                      onRetry: _busy ? null : _retryLast,
                      onDismiss: _dismissError,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  _buildServiceCard(client, room, enabled),
                  const SizedBox(height: AppSpacing.xxl),
                  if (room == null)
                    _buildLobbyCards(client, selection, enabled)
                  else ...[
                    _buildRoomCodeCard(room),
                    const SizedBox(height: AppSpacing.lg),
                    _buildRoomMediaCard(client!, room, enabled),
                    const SizedBox(height: AppSpacing.lg),
                    _WatchCard(
                      child: WatchProgressSyncControls(
                        client: client,
                        roomId: room.roomId,
                      ),
                    ),
                    if (room.playback.state == 'waiting') ...[
                      const SizedBox(height: AppSpacing.md),
                      _buildWaitingNotice(room),
                    ],
                    if (room.members.any((member) => member.lagging)) ...[
                      const SizedBox(height: AppSpacing.md),
                      const _WatchNotice(
                        icon: Icons.sync_problem_outlined,
                        title: '有成员暂未跟上，准备好后将自动对齐',
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xxl),
                    _buildMembersCard(client, room, enabled),
                    const SizedBox(height: AppSpacing.lg),
                    _buildChangeMediaCard(client, selection, enabled),
                    const SizedBox(height: AppSpacing.lg),
                    _buildRoomActions(client, enabled),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildServiceCard(
    WatchTogetherClient? client,
    WatchRoom? room,
    bool enabled,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final connected = client?.connected ?? false;
    final reconnecting = client?.reconnecting ?? false;
    final configured = client?.baseUrl != null;
    final expanded = !configured || _serviceExpanded;
    final status = connected
        ? '已连接'
        : reconnecting
        ? '重连中'
        : '未连接';

    return _WatchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WatchCardHeader(
            title: '同步服务',
            icon: Icons.dns_outlined,
            trailing: client == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppTag(
                        label: status,
                        color: connected
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        icon: Icon(
                          connected
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_off_outlined,
                        ),
                      ),
                      if (reconnecting) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '重新连接中，本机播放已暂停',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
          ),
          AnimatedSize(
            duration: AppMotion.base,
            curve: AppMotion.emphasized,
            alignment: Alignment.topCenter,
            child: expanded
                ? _buildServiceForm(client, room, enabled)
                : _buildServiceSummary(client!, room, enabled),
          ),
        ],
      ),
    );
  }

  Widget _buildServiceForm(
    WatchTogetherClient? client,
    WatchRoom? room,
    bool enabled,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: TextField(
            key: const Key('watch-service-url'),
            controller: _url,
            enabled: enabled,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: _watchInputDecoration(
              context: context,
              label: '自建一起看服务地址',
              hint: 'https://watch.example.com',
              prefixIcon: Icons.link_outlined,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppButton(
                label: '保存服务地址',
                variant: AppButtonVariant.outlined,
                leading: const Icon(Icons.save_outlined),
                onPressed: enabled ? _configure : null,
              ),
              if (client?.baseUrl != null && room == null)
                AppButton(
                  label: '恢复房间',
                  variant: AppButtonVariant.plain,
                  onPressed: enabled ? () => _run(client!.restore) : null,
                ),
              if (room != null && !(client?.connected ?? false))
                AppButton(
                  label: '重连',
                  variant: AppButtonVariant.tinted,
                  leading: const Icon(Icons.refresh),
                  onPressed: enabled ? () => _run(client!.restore) : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Text(
            '各自从 Emby 播放视频；同步服务只管理房间和进度。每个人都需要有播放权限的账号。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _buildServiceSummary(
    WatchTogetherClient client,
    WatchRoom? room,
    bool enabled,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.link_outlined,
                size: AppSpacing.lg,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  _url.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              AppButton(
                key: const Key('watch-service-edit'),
                label: '修改地址',
                variant: AppButtonVariant.plain,
                leading: const Icon(Icons.edit_outlined),
                onPressed: enabled
                    ? () => setState(() => _serviceExpanded = true)
                    : null,
              ),
              if (room == null)
                AppButton(
                  label: '恢复房间',
                  variant: AppButtonVariant.plain,
                  onPressed: enabled ? () => _run(client.restore) : null,
                ),
              if (room != null && !client.connected)
                AppButton(
                  label: '重连',
                  variant: AppButtonVariant.tinted,
                  leading: const Icon(Icons.refresh),
                  onPressed: enabled ? () => _run(client.restore) : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLobbyCards(
    WatchTogetherClient? client,
    WatchMediaSelection? selection,
    bool enabled,
  ) {
    final createCard = _WatchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _WatchCardHeader(title: '创建房间', icon: Icons.group_add_outlined),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WatchMediaPickerRow(
                  title: selection?.item.name ?? '选择电影或剧集单集',
                  subtitle: selection?.sourceId == null
                      ? '每位成员使用相同影片版本'
                      : '片源：${selection!.sourceId}',
                  onTap: enabled ? _pick : null,
                ),
                if (selection != null &&
                    selection.item.userData.position > Duration.zero) ...[
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('从我的观看进度开始'),
                    value: _fromProgress,
                    onChanged: enabled
                        ? (value) => setState(() => _fromProgress = value)
                        : null,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  key: const Key('watch-create'),
                  label: '创建房间',
                  expand: true,
                  leading: const Icon(Icons.group_add_outlined),
                  onPressed:
                      enabled && client?.baseUrl != null && selection != null
                      ? _create
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final joinCard = _WatchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _WatchCardHeader(
            title: '加入朋友的房间',
            icon: Icons.meeting_room_outlined,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('watch-room-code'),
                  controller: _code,
                  enabled: enabled,
                  maxLength: 6,
                  textCapitalization: TextCapitalization.characters,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 4),
                  decoration: _watchInputDecoration(
                    context: context,
                    label: '6 位房间码',
                    prefixIcon: Icons.meeting_room_outlined,
                  ),
                  onSubmitted: (_) => enabled && client?.baseUrl != null
                      ? _run(() => client!.join(_code.text.trim()))
                      : null,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  key: const Key('watch-join'),
                  label: '加入房间',
                  expand: true,
                  leading: const Icon(Icons.login_outlined),
                  onPressed: enabled && client?.baseUrl != null
                      ? () => _run(() => client!.join(_code.text.trim()))
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              createCard,
              const SizedBox(height: AppSpacing.lg),
              joinCard,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: createCard),
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: joinCard),
          ],
        );
      },
    );
  }

  Widget _buildRoomCodeCard(WatchRoom room) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return _WatchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WatchCardHeader(
            title: '房间',
            icon: Icons.meeting_room_outlined,
            trailing: AppTag(
              label: '${room.members.length} / ${room.capacity} 人',
              color: scheme.primary,
              icon: const Icon(Icons.groups_outlined),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '房间码',
                        style: text.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: SelectableText(
                          room.code,
                          style: text.displaySmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                IconButton(
                  tooltip: '复制房间码',
                  onPressed: () => _copyRoomCode(room),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.secondaryContainer,
                    foregroundColor: scheme.onSecondaryContainer,
                  ),
                  icon: const Icon(Icons.copy),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomMediaCard(
    WatchTogetherClient client,
    WatchRoom room,
    bool enabled,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return _WatchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _WatchCardHeader(title: '当前影片', icon: Icons.movie_outlined),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  room.media.title,
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '同一片源 · ${room.media.mediaSourceId ?? "默认版本"}',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                AppButton(
                  key: const Key('watch-start'),
                  label: '开始放映',
                  expand: true,
                  leading: const Icon(Icons.play_arrow),
                  onPressed: enabled && client.connected
                      ? () => _run(() async {
                          client.reportStatus('loading');
                          await client.command('play');
                          if (mounted) await _enterPlayer();
                        })
                      : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    AppButton(
                      label: '进入播放',
                      variant: AppButtonVariant.outlined,
                      onPressed: enabled && client.connected
                          ? _enterPlayer
                          : null,
                    ),
                    AppButton(
                      label: '全员暂停',
                      variant: AppButtonVariant.outlined,
                      onPressed: enabled && client.connected
                          ? () => _run(() => client.command('pause'))
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaitingNotice(WatchRoom room) {
    final waitingNames = room.members
        .where(
          (member) => room.playback.waitingMemberIds.contains(member.memberId),
        )
        .map((member) => member.name)
        .join('、');
    return _WatchNotice(
      icon: Icons.hourglass_top,
      title: '正在等待成员加载就绪',
      message: waitingNames.isEmpty ? null : waitingNames,
    );
  }

  Widget _buildMembersCard(
    WatchTogetherClient client,
    WatchRoom room,
    bool enabled,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return _WatchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WatchCardHeader(
            title: '房间成员',
            icon: Icons.groups_outlined,
            trailing: AppTag(
              label: '${room.members.length} 人',
              color: scheme.primary,
            ),
          ),
          for (var index = 0; index < room.members.length; index++) ...[
            if (index > 0) const Divider(height: 1),
            _WatchMemberRow(
              member: room.members[index],
              isSelf: room.members[index].memberId == client.memberId,
              statusLabel: room.members[index].connected
                  ? _status(room.members[index].status)
                  : '重新连接中',
              canKick:
                  client.isOwner &&
                  room.members[index].memberId != client.memberId,
              onKick: enabled
                  ? () => _run(() async {
                      if (await _confirm('移出成员？', '移出后，该成员不能重新加入当前房间。')) {
                        await client.kick(room.members[index].memberId);
                      }
                    })
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChangeMediaCard(
    WatchTogetherClient client,
    WatchMediaSelection? selection,
    bool enabled,
  ) => _WatchCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WatchCardHeader(title: '更换影片', icon: Icons.swap_horiz_outlined),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WatchMediaPickerRow(
                title: selection?.item.name ?? '选择其他电影或单集',
                subtitle: selection == null
                    ? null
                    : selection.sourceId == null
                    ? '每位成员使用相同影片版本'
                    : '片源：${selection.sourceId}',
                onTap: enabled ? _pick : null,
              ),
              if (selection != null) ...[
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: '换成这部并开始放映',
                  variant: AppButtonVariant.tinted,
                  expand: true,
                  onPressed: enabled && client.connected ? _changeMedia : null,
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildRoomActions(WatchTogetherClient client, bool enabled) {
    final scheme = Theme.of(context).colorScheme;
    return _WatchCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            AppButton(
              label: '离开房间',
              variant: AppButtonVariant.outlined,
              leading: const Icon(Icons.logout),
              onPressed: enabled
                  ? () => _run(() async {
                      if (await _confirm('离开房间？', '关闭播放器不会退房；离开后需要房间码重新加入。')) {
                        await client.leave();
                      }
                    })
                  : null,
            ),
            if (client.isOwner)
              TextButton.icon(
                onPressed: enabled
                    ? () => _run(() async {
                        if (await _confirm('解散房间？', '所有成员都会结束同步，当前房间码立即失效。')) {
                          await client.end();
                        }
                      })
                    : null,
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                icon: const Icon(Icons.delete_outline),
                label: const Text('解散房间'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _copyRoomCode(WatchRoom room) async {
    await Clipboard.setData(ClipboardData(text: room.code));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('房间码已复制')));
  }

  static String _status(String status) => switch (status) {
    'loading' => '加载中',
    'ready' => '已就绪',
    'playing' => '播放中',
    'paused' => '已暂停',
    'buffering' => '缓冲中',
    'ended' => '播放结束',
    'error' => '播放异常',
    _ => '未在观看',
  };
}

class _WatchCard extends StatelessWidget {
  const _WatchCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderRadius = BorderRadius.circular(AppRadii.card);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: AppCard(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        child: child,
      ),
    );
  }
}

class _WatchCardHeader extends StatelessWidget {
  const _WatchCardHeader({
    required this.title,
    required this.icon,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: AppSpacing.huge,
                height: AppSpacing.huge,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(AppRadii.small),
                ),
                child: Icon(
                  icon,
                  size: AppSpacing.xl,
                  color: scheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  title,
                  style: text.titleMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (trailing != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.huge + AppSpacing.md,
              ),
              child: trailing!,
            ),
          ],
        ],
      ),
    );
  }
}

class _WatchMediaPickerRow extends StatelessWidget {
  const _WatchMediaPickerRow({
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(AppRadii.small),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Icon(Icons.movie_outlined, color: scheme.primary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        subtitle!,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _WatchMemberRow extends StatelessWidget {
  const _WatchMemberRow({
    required this.member,
    required this.isSelf,
    required this.statusLabel,
    required this.canKick,
    required this.onKick,
  });

  final WatchMember member;
  final bool isSelf;
  final String statusLabel;
  final bool canKick;
  final VoidCallback? onKick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isOwner = member.role == 'owner';
    final details = [
      if (isOwner) '房主',
      statusLabel,
      if (member.lagging) '没跟上',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: AppMetrics.iconButton,
            height: AppMetrics.iconButton,
            decoration: BoxDecoration(
              color: isOwner
                  ? scheme.primaryContainer
                  : scheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isOwner ? Icons.workspace_premium_outlined : Icons.person_outline,
              color: isOwner
                  ? scheme.onPrimaryContainer
                  : scheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${member.name}${isSelf ? "（我）" : ""}',
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  details,
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (canKick) ...[
            const SizedBox(width: AppSpacing.sm),
            AppButton(
              label: '移出',
              variant: AppButtonVariant.plain,
              onPressed: onKick,
            ),
          ],
        ],
      ),
    );
  }
}

class _WatchNotice extends StatelessWidget {
  const _WatchNotice({required this.icon, required this.title, this.message});

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.small),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppSpacing.xl, color: scheme.onSecondaryContainer),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    message!,
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WatchErrorBanner extends StatelessWidget {
  const _WatchErrorBanner({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppRadii.small),
        border: Border.all(color: scheme.error.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline,
            size: AppSpacing.xl,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  key: const Key('watch-error'),
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    TextButton(
                      key: const Key('watch-error-retry'),
                      onPressed: onRetry,
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.onErrorContainer,
                      ),
                      child: const Text('重试'),
                    ),
                    TextButton(
                      key: const Key('watch-error-dismiss'),
                      onPressed: onDismiss,
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.onErrorContainer,
                      ),
                      child: const Text('关闭'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration _watchInputDecoration({
  required BuildContext context,
  required String label,
  String? hint,
  IconData? prefixIcon,
}) {
  final scheme = Theme.of(context).colorScheme;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadii.field),
    borderSide: BorderSide(color: scheme.outlineVariant),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
    filled: true,
    fillColor: scheme.surfaceContainerHighest,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.lg,
    ),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: scheme.primary, width: 1.6),
    ),
  );
}
