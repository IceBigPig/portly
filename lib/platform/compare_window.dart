import 'dart:async';
import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../state/app_model.dart';
import '../state/session.dart';
import '../ui/compare_workspace.dart';
import '../ui/theme.dart';
import 'desktop_window.dart';

/// The RPC acknowledgement only accepts a close request. Registry removal is
/// emitted by the native plugin destructor after its engine has stopped.
Future<void> closeComparisonWindows(
  String hostWindowId, {
  Duration timeout = const Duration(seconds: 5),
  Duration pollInterval = const Duration(milliseconds: 25),
}) async {
  final watch = Stopwatch()..start();
  Duration remaining() {
    final left = timeout - watch.elapsed;
    if (left <= Duration.zero) {
      throw TimeoutException('等待对比窗口关闭超时', timeout);
    }
    return left;
  }

  final windows = (await WindowController.getAll().timeout(remaining()))
      .where((window) => window.windowId != hostWindowId)
      .toList();
  if (windows.isEmpty) return;
  final targets = windows.map((window) => window.windowId).toSet();
  final failures = <String, Object>{};
  await Future.wait([
    for (final window in windows)
      () async {
        try {
          final left = remaining();
          await window
              .invokeMethod('close')
              .timeout(
                left < const Duration(seconds: 1)
                    ? left
                    : const Duration(seconds: 1),
              );
        } catch (issue) {
          failures[window.windowId] = issue;
        }
      }(),
  ]);
  while (true) {
    final registered = (await WindowController.getAll().timeout(remaining()))
        .map((window) => window.windowId)
        .toSet();
    final pending = targets.intersection(registered);
    if (pending.isEmpty) return;
    final failed = pending.where(failures.containsKey).firstOrNull;
    if (failed != null) {
      throw StateError('关闭对比窗口失败：${failures[failed]}');
    }
    final left = remaining();
    await Future<void>.delayed(left < pollInterval ? left : pollInterval);
  }
}

@visibleForTesting
Future<dynamic> handleCompareHostCall(
  AppModel model,
  String method,
  dynamic rawArgs,
) async {
  if (method == 'snapshot') {
    if (rawArgs is! Map) {
      throw const FormatException('无效的窗口快照参数');
    }
    final args = Map<String, dynamic>.from(rawArgs);
    final rawIds = args['ids'];
    final ids = rawIds is List
        ? rawIds.whereType<String>().take(2).toSet()
        : <String>{};
    final rawAfter = args['after'];
    final after = rawAfter is Map
        ? Map<String, dynamic>.from(rawAfter)
        : <String, dynamic>{};
    final views = <Map<String, dynamic>>[];
    for (final s in model.sessions.where((s) => ids.contains(s.id))) {
      final rawSince = after[s.id];
      final since = rawSince is int && rawSince >= 0 ? rawSince : 0;
      final reset =
          since > s.sequence ||
          (s.logs.isNotEmpty && since < s.logs.first.sequence - 1);
      final candidates = s.logs
          .where((e) => e.sequence > (reset ? 0 : since))
          .toList();
      final records = <Map<String, dynamic>>[];
      var byteBudget = 512 * 1024;
      // Initial views start at the latest bounded page. Subsequent polls resume
      // from the last delivered sequence, never opening another transport.
      final page = since == 0 || reset
          ? candidates.skip(
              (candidates.length - 500).clamp(0, candidates.length),
            )
          : candidates.take(1000);
      for (final e in page) {
        if (byteBudget < e.bytes.length && records.isNotEmpty) break;
        byteBudget -= e.bytes.length;
        records.add({
          'id': e.id,
          'sequence': e.sequence,
          'time': e.time.toIso8601String(),
          'direction': e.direction,
          'endpoint': e.endpoint,
          'message': e.message,
          'bytes': e.bytes,
        });
      }
      views.add({
        'id': s.id,
        'config': s.config.toJson(),
        'draft': s.draft.toJson(),
        'connected': s.connected,
        'canSend': s.canSend,
        'state': s.state,
        'sequence': s.sequence,
        'empty': s.logs.isEmpty,
        'running': s.running,
        'task': s.task,
        'rx': s.rx,
        'tx': s.tx,
        'reset': reset,
        'logs': records,
      });
    }
    return {
      'dark': model.dark,
      'manifest': [
        for (final s in model.sessions)
          {'id': s.id, 'config': s.config.toJson(), 'draft': s.draft.toJson()},
      ],
      'views': views,
    };
  }
  if (method == 'action') {
    if (model.closing || model.shutdownComplete) throw StateError('主窗口正在关闭');
    if (rawArgs is! Map) {
      throw const FormatException('无效的窗口操作参数');
    }
    final args = Map<String, dynamic>.from(rawArgs);
    final sessionId = args['id'];
    if (sessionId is! String || sessionId.isEmpty) {
      throw const FormatException('缺少会话标识');
    }
    final s = model.sessions.where((s) => s.id == sessionId).firstOrNull;
    if (s == null) throw StateError('会话已关闭');
    switch (args['action']) {
      case 'connect':
        if (s.parametersLocked) {
          await s.disconnect();
        } else {
          await s.connect();
        }
      case 'stop':
        s.stop();
      case 'send':
        final rawData = args['data'];
        if (rawData is! Map) throw const FormatException('无效的发送草稿数据');
        final draft = Draft.fromJson(Map<String, dynamic>.from(rawData));
        await s.send(draft, remember: true);
      default:
        throw UnsupportedError('未知窗口操作');
    }
    return true;
  }
  throw UnsupportedError(method);
}

@visibleForTesting
String applyCompareSnapshot(
  AppModel model,
  Map<String, int> after,
  dynamic raw, {
  String lastFingerprint = '',
}) {
  if (raw is! Map) {
    throw const FormatException('窗口快照格式无效');
  }
  final data = Map<String, dynamic>.from(raw);
  final rawViews = data['views'];
  final rawManifest = data['manifest'];
  if (rawViews is! List || rawManifest is! List) {
    throw const FormatException('窗口快照缺少必需字段');
  }
  final views = <Map<String, dynamic>>[
    for (final v in rawViews)
      if (v is Map) Map<String, dynamic>.from(v),
  ];
  final manifest = <Map<String, dynamic>>[
    for (final v in rawManifest)
      if (v is Map && v['id'] is String) Map<String, dynamic>.from(v),
  ];
  final fingerprint = jsonEncode({
    'dark': data['dark'],
    'manifest': manifest,
    'views': [
      for (final view in views) {...view}..remove('logs'),
    ],
  });
  if (lastFingerprint == fingerprint &&
      views.every((v) {
        final logs = v['logs'];
        return logs is! List || logs.isEmpty;
      })) {
    return fingerprint;
  }

  final ids = manifest.map((v) => v['id'] as String).toSet();
  for (final s in model.sessions.where((s) => !ids.contains(s.id)).toList()) {
    model.sessions.remove(s);
    s.dispose();
    after.remove(s.id);
  }
  for (final value in manifest) {
    final id = value['id'] as String;
    final rawConfig = value['config'];
    if (rawConfig is! Map) continue;
    final existing = model.sessions.where((s) => s.id == id).firstOrNull;
    try {
      if (existing == null) {
        final normalized = Map<String, dynamic>.of(value);
        if (normalized['draft'] is! Map) {
          normalized['draft'] = Draft().toJson();
        }
        model.sessions.add(
          Session.fromJson(normalized)
            ..mirroredConnected = false
            ..mirroredCanSend = false,
        );
      } else {
        existing.config = ConnectionConfig.fromJson(
          Map<String, dynamic>.from(rawConfig),
        );
      }
    } catch (_) {
      // Skip malformed manifest entry instead of crashing the compare window.
    }
  }
  for (final view in views) {
    final viewId = view['id'];
    if (viewId is! String) continue;
    final s = model.sessions.where((item) => item.id == viewId).firstOrNull;
    if (s == null) continue;
    s.mirroredConnected = view['connected'] == true;
    s.mirroredCanSend = view['canSend'] == true;
    s.state = view['state']?.toString() ?? s.state;
    s.running = view['running'] == true;
    s.task = view['task']?.toString() ?? '';
    s.rx = (view['rx'] as num?)?.toInt() ?? s.rx;
    s.tx = (view['tx'] as num?)?.toInt() ?? s.tx;
    if (view['reset'] == true || view['empty'] == true) {
      s.logs.clear();
      s.rawBytes = 0;
    }
    final rawLogs = view['logs'];
    if (rawLogs is List) {
      for (final rawEntry in rawLogs) {
        if (rawEntry is! Map) continue;
        final e = Map<String, dynamic>.from(rawEntry);
        final rawBytes = e['bytes'];
        final bytes = rawBytes is List
            ? rawBytes.whereType<num>().map((n) => n.toInt() & 0xff).toList()
            : const <int>[];
        final direction = e['direction']?.toString() ?? 'SYS';
        final timeRaw = e['time']?.toString() ?? '';
        final parsedTime = DateTime.tryParse(timeRaw) ?? DateTime.now();
        final seq = (e['sequence'] as num?)?.toInt() ?? (s.sequence + 1);
        final entry = LogEntry(
          direction,
          bytes,
          id: e['id'] is String && (e['id'] as String).isNotEmpty
              ? e['id'] as String
              : null,
          time: parsedTime,
          endpoint: e['endpoint']?.toString() ?? '',
          message: e['message']?.toString() ?? '',
        )..sequence = seq;
        s.logs.add(entry);
        s.rawBytes += entry.bytes.length;
        s.sequence = seq;
        after[s.id] = seq;
      }
    }
    while (s.logs.length > 4000 || s.rawBytes > 4 * 1024 * 1024) {
      s.rawBytes -= s.logs.removeFirst().bytes.length;
      s.dropped++;
    }
    s.changed();
  }
  if (data['dark'] is bool) {
    model.dark = data['dark'] as bool;
  }
  model.ready = true;
  model.storageError = '';
  if (model.sessions.isNotEmpty) {
    if (!ids.contains(model.currentId)) {
      model.currentId = model.sessions.first.id;
    }
    if (!ids.contains(model.secondarySessionId)) {
      model.secondarySessionId = model.sessions.last.id;
    }
  }
  model.refresh();
  return fingerprint;
}

Future<void> installCompareHost(
  AppModel model,
  WindowController controller,
) async {
  final opening = <Future<void>>{};
  var closeEpoch = 0;
  await controller.setWindowMethodHandler(
    (call) => handleCompareHostCall(model, call.method, call.arguments),
  );
  model.openCompareWindow = () {
    Future<void> create() async {
      if (model.closing || model.shutdownComplete) throw StateError('主窗口正在关闭');
      final admittedEpoch = closeEpoch;
      final second =
          model.sessions
              .where((s) => s.id == model.secondarySessionId)
              .firstOrNull ??
          model.sessions.where((s) => s.id != model.currentId).firstOrNull ??
          model.current;
      final window = await WindowController.create(
        WindowConfiguration(
          arguments: jsonEncode({
            'type': 'compare',
            'host': controller.windowId,
            'first': model.currentId,
            'second': second.id,
          }),
        ),
      );
      if (model.closing ||
          model.shutdownComplete ||
          admittedEpoch != closeEpoch) {
        return;
      }
      await window.show();
    }

    final work = create();
    opening.add(work);
    // Keep the original Future observable by the caller. A failed creation is
    // removed only after settling, so a later close can retry existing engines.
    unawaited(
      work.then<void>(
        (_) {
          opening.remove(work);
        },
        onError: (Object issue, StackTrace stack) {
          opening.remove(work);
        },
      ),
    );
    return work;
  };
  model.closeCompareWindows = () async {
    closeEpoch++;
    const timeout = Duration(seconds: 5);
    final watch = Stopwatch()..start();
    // timeout() does not remove unfinished work from [opening]. Even if close
    // fails, a late-created engine remains owned and will be closed on retry.
    await Future.wait(List<Future<void>>.of(opening)).timeout(timeout);
    final left = timeout - watch.elapsed;
    if (left <= Duration.zero) {
      throw TimeoutException('等待对比窗口创建完成超时', timeout);
    }
    await closeComparisonWindows(controller.windowId, timeout: left);
  };
}

class CompareWindow extends StatefulWidget {
  final WindowController controller;
  final Map<String, dynamic> arguments;
  const CompareWindow({
    super.key,
    required this.controller,
    required this.arguments,
  });
  @override
  State<CompareWindow> createState() => _CompareWindowState();
}

class _CompareWindowState extends State<CompareWindow> {
  final model = AppModel()..externalView = true;
  late final String _hostId = widget.arguments['host']?.toString() ?? '';
  late final WindowController? host = _hostId.isEmpty
      ? null
      : WindowController.fromWindowId(_hostId);
  final after = <String, int>{};
  Timer? timer;
  bool polling = false;
  bool _closingWindow = false;
  String _lastFingerprint = '';
  @override
  void initState() {
    super.initState();
    model.currentId = widget.arguments['first']?.toString() ?? '';
    model.secondarySessionId = widget.arguments['second']?.toString() ?? '';
    model.splitMode = 1;
    model.remoteAction = (id, action, data) async {
      final target = host;
      if (target == null) throw StateError('主窗口不可用');
      await target
          .invokeMethod('action', {'id': id, 'action': action, 'data': data})
          .timeout(const Duration(seconds: 5));
      await poll();
    };
    widget.controller.setWindowMethodHandler((call) async {
      if (call.method == 'close') {
        if (!_closingWindow) {
          _closingWindow = true;
          timer?.cancel();
          unawaited(Future<void>.delayed(Duration.zero, closeDesktopWindow));
        }
        return true;
      }
      return null;
    });
    if (host == null) {
      model.storageError = '无效的主窗口参数';
    } else {
      unawaited(poll());
      timer = Timer.periodic(
        const Duration(milliseconds: 150),
        (_) => unawaited(poll()),
      );
    }
  }

  Future<void> poll() async {
    final target = host;
    if (target == null || polling || _closingWindow || !mounted) return;
    polling = true;
    try {
      final raw = await target
          .invokeMethod('snapshot', {
            'ids': [model.currentId, model.secondarySessionId],
            'after': after,
          })
          .timeout(const Duration(seconds: 3));
      if (!mounted || _closingWindow || raw == null) return;
      _lastFingerprint = applyCompareSnapshot(
        model,
        after,
        raw,
        lastFingerprint: _lastFingerprint,
      );
    } catch (e) {
      if (mounted && !_closingWindow) {
        for (final s in model.sessions) {
          s.mirroredConnected = s.mirroredCanSend = false;
        }
        model.storageError = '主窗口连接中断';
        model.refresh();
      }
    } finally {
      polling = false;
    }
  }

  @override
  void dispose() {
    _closingWindow = true;
    timer?.cancel();
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme(false),
      darkTheme: appTheme(true),
      themeMode: model.dark ? ThemeMode.dark : ThemeMode.light,
      scrollBehavior: const AppScrollBehavior(),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    const Text(
                      '会话对比',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Segment(
                      labels: const ['左右分屏', '上下分屏'],
                      value: (model.splitMode - 1).clamp(0, 1),
                      onChanged: (v) {
                        model.splitMode = v + 1;
                        model.refresh();
                      },
                    ),
                  ],
                ),
                if (model.storageError.isNotEmpty)
                  Text(
                    model.storageError,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                const SizedBox(height: 12),
                Expanded(
                  child: !model.ready || model.sessions.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : CompareWorkspace(model: model, remote: true),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
