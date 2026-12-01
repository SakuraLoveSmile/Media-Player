import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/library/library_service.dart';
import '../../data/models/media_item.dart';
import '../../ui/app_page.dart';

class WatchMediaSelection {
  const WatchMediaSelection(this.item, this.sourceId);
  final MediaItem item;
  final String? sourceId;
}

/// Reloads the playable detail and lets every member use the same source.
Future<WatchMediaSelection?> resolveWatchMediaSelection(
  BuildContext context,
  LibraryService library,
  MediaItem item,
) async {
  final detail = await library.item(item.id);
  if (!context.mounted) return null;
  final sources = detail.mediaSources;
  String? source = sources.firstOrNull?.id;
  if (sources.length > 1) {
    source = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('所有成员使用同一版本'),
        children: [
          for (final entry in sources)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, entry.id),
              child: Text(
                entry.name?.isNotEmpty == true ? entry.name! : entry.container,
              ),
            ),
        ],
      ),
    );
    if (source == null) return null;
  }
  return WatchMediaSelection(detail, source);
}

/// Reuses the signed-in library: the room never invents or shares stream URLs.
class WatchMediaPicker extends StatefulWidget {
  const WatchMediaPicker({
    super.key,
    required this.library,
    required this.initialItem,
  });

  final LibraryService library;
  final MediaItem initialItem;

  @override
  State<WatchMediaPicker> createState() => _WatchMediaPickerState();
}

class _WatchMediaPickerState extends State<WatchMediaPicker> {
  List<MediaItem> _items = [];
  String? _error;
  bool _busy = false;
  int _generation = 0;
  String _heading = '选择影片';
  String? _selectedSeriesId;

  @override
  void initState() {
    super.initState();
    unawaited(_select(widget.initialItem));
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _fetch(
    Future<List<MediaItem>> Function() read,
    String heading,
  ) async {
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      _heading = heading;
    });
    try {
      final items = await read();
      if (mounted && generation == _generation) setState(() => _items = items);
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _error = '无法读取媒体，请检查连接后重试');
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _select(MediaItem item) async {
    if (item.type == 'Series') {
      _selectedSeriesId = item.id;
      await _fetch(() => widget.library.seasons(item.id), item.name);
      return;
    }
    if (item.type == 'Season') {
      final series = item.seriesId ?? _selectedSeriesId;
      if (series == null) {
        setState(() => _error = '此季缺少剧集信息，请从剧集详情重新选择');
        return;
      }
      await _fetch(
        () => widget.library.episodes(seriesId: series, seasonId: item.id),
        item.name,
      );
      return;
    }
    if (item.type != 'Movie' && item.type != 'Episode') return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final selection = await resolveWatchMediaSelection(
        context,
        widget.library,
        item,
      );
      if (mounted && selection != null) Navigator.pop(context, selection);
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取片源，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: '选择一起看的影片',
    onBack: () => Navigator.pop(context),
    child: Column(
      children: [
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [Expanded(child: Text(_heading))]),
        ),
        Expanded(
          child: ListView(
            children: [
              if (!_busy && _items.isEmpty) const ListTile(title: Text('暂无结果')),
              for (final item in _items)
                ListTile(
                  key: ValueKey('watch-pick-${item.id}'),
                  leading: Icon(
                    item.type == 'Series' || item.type == 'Season'
                        ? Icons.video_library_outlined
                        : Icons.movie_outlined,
                  ),
                  title: Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    item.type == 'Series'
                        ? '选择剧集的具体季与单集'
                        : item.type == 'Season'
                        ? '选择单集'
                        : item.type == 'Episode'
                        ? '单集'
                        : '电影',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : () => _select(item),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
