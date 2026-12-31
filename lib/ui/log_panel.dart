import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/bytes.dart';
import '../core/models.dart';
import '../state/app_model.dart';
import '../state/session.dart';
import '../platform/storage.dart';
import 'theme.dart';
import 'packet_viewer.dart';
import 'log_archive.dart';

class LogPanel extends StatefulWidget {
  final Session session;
  final AppModel model;
  final bool compact;
  const LogPanel({
    super.key,
    required this.session,
    required this.model,
    this.compact = false,
  });
  @override
  State<LogPanel> createState() => _LogPanelState();
}

class _LogPanelState extends State<LogPanel> {
  final scroll = ScrollController();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  String search = '';
  String directionFilter = '';
  int format = 0;
  bool showSearch = false, following = true, paused = false;
  int frozenCount = 0;
  List<LogEntry>? frozen;
  String _lastFocusedLogId = '';
  int _lastAutoScrollSequence = -1;
  Object? _cacheKey;
  List<LogEntry> _cachedAll = const [];
  List<LogEntry> _cachedEntries = const [];

  Session get s => widget.session;

  @override
  void dispose() {
    frozen = null;
    _cachedAll = const [];
    _cachedEntries = const [];
    scroll.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<LogEntry> _resolveEntries() {
    final sourceLen = paused ? (frozen?.length ?? 0) : s.logs.length;
    final firstId = paused
        ? (frozen != null && frozen!.isNotEmpty ? frozen!.first.id : '')
        : (s.logs.isNotEmpty ? s.logs.first.id : '');
    final key = (
      s.id,
      paused ? frozenCount : s.sequence,
      sourceLen,
      firstId,
      paused,
      search,
      directionFilter,
      format,
      s.draft.encoding,
    );
    if (_cacheKey == key) return _cachedEntries;
    _cacheKey = key;
    final all = paused ? (frozen ?? const <LogEntry>[]) : s.logs.toList();
    _cachedAll = all;
    if (search.isEmpty && directionFilter.isEmpty) {
      _cachedEntries = all;
      return all;
    }
    final needle = search.toLowerCase();
    _cachedEntries = all.where((e) {
      if (directionFilter.isNotEmpty && e.direction != directionFilter) {
        return false;
      }
      if (needle.isEmpty) return true;
      if (e.message.toLowerCase().contains(needle) ||
          e.endpoint.toLowerCase().contains(needle)) {
        return true;
      }
      if (e.bytes.isEmpty) return false;
      final data = switch (format) {
        3 => binaryBytes(e.bytes),
        2 => '${hex(e.bytes)} ${byteCharacters(e.bytes)}',
        0 => hex(e.bytes),
        _ => decodeText(e.bytes, s.draft.encoding, preview: true),
      };
      return data.toLowerCase().contains(needle);
    }).toList();
    return _cachedEntries;
  }

  void _toggleSearch() {
    setState(() {
      showSearch = !showSearch;
      if (showSearch) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocus.requestFocus();
        });
      }
    });
  }

  void _clearFilters({bool hide = false}) {
    _searchController.clear();
    setState(() {
      search = '';
      directionFilter = '';
      if (hide) showSearch = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = _resolveEntries();
    final totalCount = _cachedAll.length;
    final hasFilter = search.isNotEmpty || directionFilter.isNotEmpty;
    final instant = MediaQuery.disableAnimationsOf(context);
    final activeAccent = accent(context);

    if (s.focusLogId.isNotEmpty && s.focusLogId != _lastFocusedLogId) {
      _lastFocusedLogId = s.focusLogId;
      final index = entries.indexWhere((e) => e.id == s.focusLogId);
      following = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients && index >= 0) {
          final target = (index * 33.0).clamp(
            0.0,
            scroll.position.maxScrollExtent,
          );
          if (instant) {
            scroll.jumpTo(target);
          } else {
            scroll.animateTo(
              target,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
            );
          }
        }
      });
    } else if (s.focusLogId.isEmpty && _lastFocusedLogId.isNotEmpty) {
      _lastFocusedLogId = '';
    }

    if (s.focusLogId.isEmpty &&
        following &&
        s.autoScroll &&
        !paused &&
        _lastAutoScrollSequence != s.sequence) {
      _lastAutoScrollSequence = s.sequence;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            scroll.hasClients &&
            scroll.position.maxScrollExtent > 0) {
          scroll.jumpTo(scroll.position.maxScrollExtent);
        }
      });
    }

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            height: widget.compact ? 40 : 56,
            padding: EdgeInsets.fromLTRB(widget.compact ? 8 : 18, 4, 8, 4),
            child: Row(
              children: [
                if (!widget.compact) ...[
                  Icon(Icons.subject_rounded, size: 18, color: activeAccent),
                  const SizedBox(width: 9),
                  const Text(
                    '收发日志',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ],
                const Spacer(),
                SizedBox(
                  width: widget.compact ? 94 : 112,
                  child: Pick<int>(
                    value: format,
                    options: const {0: 'HEX', 1: '文本', 2: 'HEX + 字符', 3: '二进制'},
                    onChanged: (v) => setState(() {
                      format = v;
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: hasFilter && !showSearch ? '搜索日志（筛选生效中）' : '搜索日志',
                  onPressed: _toggleSearch,
                  style: showSearch || hasFilter
                      ? IconButton.styleFrom(
                          foregroundColor: activeAccent,
                          backgroundColor: activeAccent.withValues(alpha: .10),
                        )
                      : null,
                  icon: const Icon(Icons.search_rounded),
                ),
                IconButton(
                  tooltip: paused ? '恢复显示' : '暂停显示（仍接收）',
                  onPressed: () => setState(() {
                    if (!paused) {
                      frozen = s.logs.toList();
                      frozenCount = s.sequence;
                    } else {
                      frozen = null;
                    }
                    paused = !paused;
                  }),
                  style: paused
                      ? IconButton.styleFrom(
                          foregroundColor: amber,
                          backgroundColor: amber.withValues(alpha: .12),
                        )
                      : null,
                  icon: AnimatedSwitcher(
                    duration: instant
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: Icon(
                      paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      key: ValueKey(paused),
                    ),
                  ),
                ),
                iconAction(
                  Icons.file_download_outlined,
                  '导出日志 JSONL',
                  () async {
                    try {
                      await exportFile(
                        'portly-log.jsonl',
                        s.logs.map((e) => jsonEncode(e.toJson())).join('\n'),
                      );
                    } catch (e) {
                      if (context.mounted) toast(context, '$e');
                    }
                  },
                ),
                iconAction(
                  Icons.delete_outline_rounded,
                  '清空视图（保留计数）',
                  () => setState(() {
                    s.clearLogs();
                    frozen = [];
                    frozenCount = s.sequence;
                  }),
                ),
                PopupMenuButton<String>(
                  tooltip: '更多操作',
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: muted,
                  ),
                  onSelected: (v) async {
                    if (v == 'archive') {
                      await showLogArchive(context, widget.model, session: s);
                      return;
                    }
                    if (v == 'recording') {
                      await configureLogRecording(context, widget.model);
                      return;
                    }
                    if (v == 'stats') {
                      s.rx = 0;
                      s.tx = 0;
                      s.changed();
                    }
                  },
                  itemBuilder: (_) => [
                    if (!widget.model.externalView) ...[
                      const PopupMenuItem(
                        value: 'archive',
                        child: Text('日志文件 / 索引搜索'),
                      ),
                      const PopupMenuItem(
                        value: 'recording',
                        child: Text('日志记录设置'),
                      ),
                    ],
                    const PopupMenuItem(
                      value: 'stats',
                      child: Text('重置 RX / TX 统计'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: instant
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: showSearch
                  ? Padding(
                      padding: EdgeInsets.fromLTRB(
                        widget.compact ? 8 : 18,
                        0,
                        widget.compact ? 8 : 18,
                        10,
                      ),
                      child: CallbackShortcuts(
                        bindings: {
                          const SingleActivator(
                            LogicalKeyboardKey.escape,
                          ): () =>
                              _clearFilters(hide: true),
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    focusNode: _searchFocus,
                                    style: const TextStyle(fontSize: 12),
                                    decoration: InputDecoration(
                                      prefixIcon: const Icon(
                                        Icons.search,
                                        size: 17,
                                      ),
                                      hintText: '搜索当前显示文本或 HEX 字节序列',
                                      suffixIcon: hasFilter
                                          ? IconButton(
                                              tooltip: '清除筛选',
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                              ),
                                              onPressed: () => _clearFilters(),
                                            )
                                          : null,
                                    ),
                                    onChanged: (v) =>
                                        setState(() => search = v),
                                  ),
                                ),
                                if (!widget.compact) ...[
                                  const SizedBox(width: 8),
                                  _filterChip('全部', ''),
                                  const SizedBox(width: 4),
                                  _filterChip('RX', 'RX'),
                                  const SizedBox(width: 4),
                                  _filterChip('TX', 'TX'),
                                  const SizedBox(width: 4),
                                  _filterChip('SYS', 'SYS'),
                                ],
                              ],
                            ),
                            if (hasFilter)
                              Padding(
                                padding: const EdgeInsets.only(top: 5, left: 2),
                                child: Text(
                                  '匹配 ${entries.length} / $totalCount 条',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: activeAccent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ),
          Container(
            height: widget.compact ? 22 : 31,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            color: Theme.of(context).scaffoldBackgroundColor
                .withValues(alpha: .6),
            child: Row(
              children: [
                if (s.timestamps)
                  SizedBox(
                    width: widget.compact ? 94 : 112,
                    child: const Text(
                      '时间',
                      style: TextStyle(color: muted, fontSize: 10),
                    ),
                  ),
                SizedBox(
                  width: widget.compact ? 44 : 60,
                  child: const Text(
                    '方向',
                    style: TextStyle(color: muted, fontSize: 10),
                  ),
                ),
                const Expanded(
                  child: Text(
                    '数据',
                    style: TextStyle(color: muted, fontSize: 10),
                  ),
                ),
                const Text('字节', style: TextStyle(color: muted, fontSize: 10)),
              ],
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? LayoutBuilder(
                    builder: (context, bounds) => Center(
                      child: !widget.compact && bounds.maxHeight >= 72
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  hasFilter
                                      ? Icons.filter_list_off_rounded
                                      : Icons.inbox_outlined,
                                  size: 26,
                                  color: muted.withValues(alpha: .45),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  hasFilter ? '无匹配日志' : '暂无数据',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: muted,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              hasFilter ? '无匹配日志' : '暂无数据',
                              style: const TextStyle(
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                    ),
                  )
                : RepaintBoundary(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n is UserScrollNotification) {
                          final nextFollowing = n.metrics.extentAfter < 32;
                          if (following != nextFollowing) {
                            setState(() => following = nextFollowing);
                          }
                        }
                        return false;
                      },
                      child: EdgeScroll(
                        controller: scroll,
                        builder: (context, controller) => ListView.builder(
                          controller: controller,
                          itemCount: entries.length,
                          itemExtent: 33,
                          itemBuilder: (context, index) {
                            final e = entries[index];
                            return _LogRow(
                              key: ValueKey(e.id),
                              entry: e,
                              index: index,
                              compact: widget.compact,
                              timestamps: s.timestamps,
                              format: format,
                              encoding: s.draft.encoding,
                              focused: s.focusLogId == e.id,
                              onInspect: () => _details(e),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
          ),
          Container(
            height: widget.compact ? 20 : 29,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  paused ? Icons.pause_circle_outline_rounded : Icons.circle,
                  color: paused ? amber : successColor(context),
                  size: paused ? 12 : 5,
                ),
                const SizedBox(width: 7),
                Text(
                  paused
                      ? '显示已暂停 · 新增 ${(s.sequence - frozenCount).clamp(0, 999999)} 条'
                      : s.dropped > 0
                      ? '已淘汰 ${s.dropped} 条历史记录'
                      : '${s.logs.length} 条记录',
                  style: const TextStyle(color: muted, fontSize: 9),
                ),
                const Spacer(),
                AnimatedSwitcher(
                  duration: instant
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: !following
                      ? InkWell(
                          key: const ValueKey('jump-latest'),
                          borderRadius: BorderRadius.circular(6),
                          onTap: () {
                            setState(() {
                              following = true;
                              s.focusLogId = '';
                              _lastFocusedLogId = '';
                            });
                            if (scroll.hasClients) {
                              if (instant) {
                                scroll.jumpTo(scroll.position.maxScrollExtent);
                              } else {
                                scroll.animateTo(
                                  scroll.position.maxScrollExtent,
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                );
                              }
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Text(
                              '回到最新 ↓',
                              style: TextStyle(
                                fontSize: 10,
                                color: activeAccent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(key: ValueKey('following')),
                ),
                const SizedBox(width: 12),
                const Text('本地时间', style: TextStyle(color: muted, fontSize: 9)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final selected = directionFilter == value;
    final activeColor = value == 'RX'
        ? successColor(context)
        : value == 'TX'
        ? accent(context)
        : value == 'SYS'
        ? muted
        : accent(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => directionFilter = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? activeColor.withValues(alpha: .14)
                : Theme.of(context).scaffoldBackgroundColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? activeColor.withValues(alpha: .4)
                  : Theme.of(context).dividerColor,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? activeColor : muted,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _details(LogEntry e) =>
      showPacketDetails(context, e, session: s, model: widget.model);
}

class _LogRow extends StatefulWidget {
  final LogEntry entry;
  final int index;
  final bool compact;
  final bool timestamps;
  final int format;
  final String encoding;
  final bool focused;
  final VoidCallback onInspect;

  const _LogRow({
    super.key,
    required this.entry,
    required this.index,
    required this.compact,
    required this.timestamps,
    required this.format,
    required this.encoding,
    required this.focused,
    required this.onInspect,
  });

  @override
  State<_LogRow> createState() => _LogRowState();
}

class _LogRowState extends State<_LogRow> {
  bool _hovered = false;

  String _copyPayload() {
    final e = widget.entry;
    if (e.direction == 'SYS') return e.message;
    return switch (widget.format) {
      3 => binaryBytes(e.bytes),
      1 => decodeText(e.bytes, widget.encoding, preview: true),
      _ => hex(e.bytes),
    };
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final preview = e.bytes.length > 256 ? e.bytes.sublist(0, 256) : e.bytes;
    final activeAccent = accent(context);
    final dirColor = e.direction == 'RX'
        ? successColor(context)
        : e.direction == 'TX'
        ? activeAccent
        : muted;

    String? singleText;
    String? hexPart;
    String? charPart;
    if (e.direction == 'SYS') {
      singleText = e.message;
    } else if (widget.format == 2) {
      hexPart = hex(preview);
      charPart = byteCharacters(preview);
    } else {
      singleText = switch (widget.format) {
        3 => binaryBytes(preview),
        0 => hex(preview),
        _ => decodeText(
          preview,
          widget.encoding,
          preview: true,
        ).replaceAll('\r', '␍').replaceAll('\n', '␊'),
      };
    }

    final bgColor = widget.focused
        ? activeAccent.withValues(alpha: .14)
        : _hovered
        ? activeAccent.withValues(alpha: .06)
        : widget.index.isOdd
        ? activeAccent.withValues(alpha: .022)
        : null;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onDoubleTap: widget.onInspect,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          color: bgColor,
          child: Row(
            children: [
              if (widget.timestamps)
                SizedBox(
                  width: widget.compact ? 94 : 112,
                  child: Text(
                    e.timestamp,
                    style: mono.copyWith(color: muted, fontSize: 10),
                  ),
                ),
              SizedBox(
                width: widget.compact ? 44 : 60,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: dirColor.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      e.direction,
                      style: mono.copyWith(
                        color: dirColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Tooltip(
                  message: e.endpoint,
                  child: hexPart != null
                      ? Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                hexPart,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono.copyWith(fontSize: 11),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 9),
                              child: Text('│', style: TextStyle(color: muted)),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                charPart!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono.copyWith(
                                  fontSize: 11,
                                  color: muted,
                                ),
                              ),
                            ),
                          ],
                        )
                      : Text(
                          singleText!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono.copyWith(
                            fontSize: 12,
                            color: e.direction == 'SYS' ? muted : null,
                          ),
                        ),
                ),
              ),
              if (_hovered && !widget.compact) ...[
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _copyPayload()));
                    toast(context, '已复制报文');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      Icons.copy_rounded,
                      size: 13,
                      color: activeAccent,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Text(
                e.bytes.isEmpty ? '' : '${e.bytes.length}',
                style: mono.copyWith(fontSize: 10, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
