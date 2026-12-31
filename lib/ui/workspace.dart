import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../state/app_model.dart';
import '../state/session.dart';
import 'theme.dart';
import 'shell.dart';
import 'connection_panel.dart';
import 'send_panel.dart';
import 'log_panel.dart';
import 'compare_workspace.dart';

class Workspace extends StatefulWidget {
  final AppModel model;
  const Workspace({super.key, required this.model});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  double dockHeight = 296;
  bool collapsed = false;
  bool _draggingDock = false;

  double _resolvedDockHeight(double maxHeight) {
    if (collapsed) return 54;
    final upper = math.max(
      140.0,
      maxHeight < 600 ? math.min(242.0, maxHeight * .55) : maxHeight * .6,
    );
    final lower = math.min(190.0, upper);
    return dockHeight.clamp(lower, upper);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.model.page != 0) return const SizedBox.shrink();
    final m = widget.model, s = m.current;
    final instant = MediaQuery.disableAnimationsOf(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 1000 || m.splitMode != 0;
          final left = ConnectionPanel(
            key: ValueKey(s.id),
            model: m,
            session: s,
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!narrow) ...[
                  SizedBox(width: box.maxWidth < 1280 ? 246 : 268, child: left),
                  const SizedBox(width: 16),
                ],
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: 40,
                        child: Row(
                          children: [
                            if (narrow) ...[
                              iconAction(
                                Icons.tune_rounded,
                                '连接配置',
                                () => showModalBottomSheet(
                                  context: context,
                                  isScrollControlled: true,
                                  builder: (_) => SizedBox(
                                    height:
                                        MediaQuery.sizeOf(context).height * .85,
                                    child: left,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: m.sessions.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 6),
                                itemBuilder: (context, i) {
                                  final tab = m.sessions[i];
                                  return _SessionTab(
                                    key: ValueKey('tab-${tab.id}'),
                                    session: tab,
                                    selected: tab.id == s.id,
                                    onSelect: () => m.selectSession(tab.id),
                                    onRename: () async {
                                      final name = await askText(
                                        context,
                                        '重命名会话',
                                        initial: tab.config.name,
                                      );
                                      if (name != null) {
                                        tab.config.name = name;
                                        tab.changed();
                                        m.changed();
                                      }
                                    },
                                    onClose: () =>
                                        closeSession(context, m, tab),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 6),
                            PopupMenuButton<int>(
                              tooltip: '会话布局',
                              icon: const Icon(
                                Icons.space_dashboard_outlined,
                                size: 19,
                                color: muted,
                              ),
                              onSelected: (mode) async {
                                if (mode == 3) {
                                  try {
                                    await m.openCompareWindow?.call();
                                  } catch (e) {
                                    if (context.mounted) {
                                      toast(context, '新建窗口失败：$e');
                                    }
                                  }
                                  return;
                                }
                                m.splitMode = mode;
                                m.changed();
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 0,
                                  child: Text('单会话'),
                                ),
                                const PopupMenuItem(
                                  value: 1,
                                  child: Text('左右分屏'),
                                ),
                                const PopupMenuItem(
                                  value: 2,
                                  child: Text('上下分屏'),
                                ),
                                PopupMenuItem(
                                  value: 3,
                                  enabled: m.openCompareWindow != null,
                                  child: const Text('新建对比窗口'),
                                ),
                              ],
                            ),
                            PopupMenuButton<ConnectionKind>(
                              tooltip: '新建会话',
                              icon: const Icon(
                                Icons.add_rounded,
                                size: 22,
                                color: muted,
                              ),
                              onSelected: (kind) => m.newSession(kind),
                              itemBuilder: (context) => ConnectionKind.values
                                  .map(
                                    (kind) => PopupMenuItem(
                                      value: kind,
                                      child: Text(kind.label),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (m.splitMode != 0)
                        Expanded(child: CompareWorkspace(model: m))
                      else ...[
                        Expanded(
                          child: LogPanel(
                            key: ValueKey('logs-${s.id}'),
                            session: s,
                            model: m,
                          ),
                        ),
                        HoverSplitter(
                          axis: Axis.horizontal,
                          enabled: !collapsed,
                          onDragUpdate: (d) {
                            final maxAllowed = math.max(
                              190.0,
                              box.maxHeight * .7,
                            );
                            setState(() {
                              _draggingDock = true;
                              dockHeight = (dockHeight - d.delta.dy).clamp(
                                190.0,
                                maxAllowed,
                              );
                            });
                          },
                        ),
                        AnimatedContainer(
                          duration: _draggingDock || instant
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          height: _resolvedDockHeight(box.maxHeight),
                          child: SendPanel(
                            key: ValueKey('send-${s.id}'),
                            model: m,
                            session: s,
                            collapsed: collapsed,
                            toggleCollapsed: () => setState(() {
                              _draggingDock = false;
                              collapsed = !collapsed;
                            }),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SessionTab extends StatefulWidget {
  final Session session;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onRename;
  final VoidCallback onClose;
  const _SessionTab({
    super.key,
    required this.session,
    required this.selected,
    required this.onSelect,
    required this.onRename,
    required this.onClose,
  });
  @override
  State<_SessionTab> createState() => _SessionTabState();
}

class _SessionTabState extends State<_SessionTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeAccent = accent(context);
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final tab = widget.session;
        final selected = widget.selected;
        final dotColor = tab.reconnecting ? amber : successColor(context);
        return MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          cursor: SystemMouseCursors.click,
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: widget.onSelect,
            onDoubleTap: widget.onRename,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(
                color: selected
                    ? theme.colorScheme.surface
                    : _hovered
                    ? theme.colorScheme.surface.withValues(alpha: .55)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: selected
                      ? activeAccent.withValues(alpha: isDark ? .35 : .24)
                      : _hovered
                      ? theme.dividerColor
                      : Colors.transparent,
                ),
                boxShadow: selected && !isDark
                    ? [
                        BoxShadow(
                          color: const Color(0xFF152238).withValues(alpha: .04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : const [],
              ),
              child: Row(
                children: [
                  StatusDot(
                    tab.connected || tab.reconnecting,
                    activeColor: dotColor,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    tab.config.name,
                    style: TextStyle(
                      color: selected
                          ? activeAccent
                          : _hovered
                          ? theme.colorScheme.onSurface.withValues(alpha: .85)
                          : muted,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 24,
                    child: iconAction(
                      Icons.close_rounded,
                      '关闭会话',
                      widget.onClose,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
