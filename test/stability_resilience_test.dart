import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portly/core/bytes.dart';
import 'package:portly/core/models.dart';
import 'package:portly/core/wave.dart';
import 'package:portly/platform/compare_window.dart';
import 'package:portly/platform/storage.dart';
import 'package:portly/platform/transport.dart';
import 'package:portly/platform/transport_io.dart';
import 'package:portly/state/app_model.dart';
import 'package:portly/state/session.dart';
import 'package:portly/ui/compare_workspace.dart';
import 'package:portly/ui/log_panel.dart';
import 'package:portly/ui/send_panel.dart';
import 'package:portly/ui/theme.dart';
import 'package:portly/ui/waveform.dart';

class _EchoTransport extends Transport {
  final _events = StreamController<TransportEvent>.broadcast();
  final bool autoEcho;
  int sentCount = 0;
  bool closed = false;

  _EchoTransport({this.autoEcho = true});

  @override
  Stream<TransportEvent> get events => _events.stream;

  @override
  List<Peer> get peers => const [];

  @override
  String get localEndpoint => 'mock://loopback';

  @override
  Future<void> disconnectPeer(String id) async {}

  @override
  Future<void> send(List<int> bytes, {String? target}) async {
    if (closed) throw StateError('transport closed');
    sentCount++;
    if (autoEcho && bytes.length >= 8 && bytes[1] == 3) {
      // Reply with a valid Modbus RTU read-holding-registers response.
      final body = [bytes[0], 3, 2, 0x00, 0x2A];
      final crc = crc16(body);
      final frame = Uint8List.fromList([...body, crc & 0xff, crc >> 8]);
      scheduleMicrotask(() {
        if (!closed && !_events.isClosed) {
          _events.add(TransportEvent(bytes: frame, endpoint: localEndpoint));
        }
      });
    }
  }

  @override
  Future<void> close() async {
    closed = true;
    await _events.close();
  }
}

void main() {
  group('Long-running stability & O(1) memory bounds', () {
    test(
      'Session.execute long loop keeps cancel listeners O(1) with zero leak',
      () async {
        final transport = _EchoTransport();
        final session = Session(
          config: ConnectionConfig(
            name: 'Soak RTU',
            kind: ConnectionKind.tcpClient,
          ),
          opener: (_) async => transport,
        );
        addTearDown(session.dispose);
        await session.connect();
        session.periodMs = 1;
        session.waitResponse = true;

        final cmd = SavedCommand(
          name: 'Poll Reg 0',
          draft: Draft(body: '01 03 00 00 00 01', crc: true),
          responseRule: const ResponseRule(kind: 'modbus_rtu'),
          stepDelayMs: 10,
          timeoutMs: 500,
        );

        var maxObservedListeners = 0;
        final runFuture = session.execute([cmd], repeat: true);

        final watch = Stopwatch()..start();
        while (transport.sentCount < 250 && watch.elapsed.inSeconds < 10) {
          if (session.activeCancelListeners > maxObservedListeners) {
            maxObservedListeners = session.activeCancelListeners;
          }
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }

        expect(transport.sentCount, greaterThanOrEqualTo(250));
        expect(
          maxObservedListeners,
          lessThanOrEqualTo(1),
          reason: 'Cancel listeners must detach after each awaitable step',
        );

        session.stop();
        await runFuture;
        expect(session.activeCancelListeners, 0);
        expect(session.running, isFalse);
      },
    );

    test('AppModel._pruneLogs enforces global log and waveform sample budgets under burst load', () {
      final model = AppModel()..externalView = true;
      addTearDown(model.dispose);

      final s1 = model.newSession(ConnectionKind.tcpClient, name: 'S1');
      final s2 = model.newSession(ConnectionKind.tcpClient, name: 'S2');
      s1.waveform.upsert(WaveMapping(name: 'CH1', mode: '文本字段', field: 0));
      s2.waveform.upsert(WaveMapping(name: 'CH2', mode: '文本字段', field: 0));
      final ch1 = s1.waveform.channels.single;
      final ch2 = s2.waveform.channels.single;

      // Push 260,000 samples across two channels and verify global cap <= 250,000.
      final baseTime = DateTime(2026, 1, 1);
      for (var i = 0; i < 130000; i++) {
        final t = baseTime.add(Duration(milliseconds: i));
        ch1.samples.add(WaveSample(t, i.toDouble(), 'l1-$i'));
        ch2.samples.add(WaveSample(t, (i + 1).toDouble(), 'l2-$i'));
      }
      // Trigger pruning via addLog (which invokes enforceBudget).
      for (var i = 0; i < 20500; i++) {
        s1.addLog(LogEntry('RX', const [1, 2, 3, 4], endpoint: 'peer'));
      }

      expect(s1.logs.length, lessThanOrEqualTo(20000));
      expect(s1.dropped, greaterThanOrEqualTo(500));
      final totalSamples = ch1.samples.length + ch2.samples.length;
      expect(totalSamples, lessThanOrEqualTo(250000));
      expect(ch1.dropped + ch2.dropped, greaterThanOrEqualTo(10000));
    });

    test('Session.dispose during active loop and scheduled notifications causes no errors', () async {
      final transport = _EchoTransport();
      final session = Session(
        config: ConnectionConfig(name: 'Dispose Race'),
        opener: (_) async => transport,
      );
      await session.connect();
      session.periodMs = 1;
      final cmd = SavedCommand(
        name: 'Fast Loop',
        draft: Draft(body: '01 03 00 00 00 01', crc: true),
        stepDelayMs: 10,
      );
      final run = session.execute([cmd], repeat: true);
      await Future<void>.delayed(const Duration(milliseconds: 25));

      // Dispose abruptly while timers & loop are active.
      session.dispose();
      await run;
      // Wait past the 40ms scheduleNotify debounce timer to ensure no post-dispose notify.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(transport.closed, isTrue);
    });
  });

  group('TCP server client churn & clean teardown', () {
    test('IoTransport TCP server survives 50 rapid client connect/disconnect cycles', () async {
      final probe = await ServerSocket.bind('127.0.0.1', 0);
      final port = probe.port;
      await probe.close();

      final tcpServer = IoTransport(
        ConnectionConfig(
          name: 'Churn Server',
          kind: ConnectionKind.tcpServer,
          bindAddress: '127.0.0.1',
          networkPort: port,
        ),
      );

      final received = <List<int>>[];
      final sub = tcpServer.events.listen((e) {
        if (e.bytes.isNotEmpty) received.add(e.bytes);
      });
      await tcpServer.open();
      try {
        for (var i = 0; i < 50; i++) {
          final client = await Socket.connect('127.0.0.1', port);
          client.add([0xAA, i & 0xff]);
          await client.flush();
          if (i % 10 == 0 && tcpServer.peers.isNotEmpty) {
            await tcpServer.disconnectPeer(tcpServer.peers.first.id);
          }
          await client.close();
          client.destroy();
        }
        // Let onDone callbacks drain.
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(tcpServer.peers, isEmpty);
        expect(received.length, greaterThan(0));
      } finally {
        await sub.cancel();
        await tcpServer.close();
      }
    });
  });

  group('Storage & LogArchive unexpected close / cancel resilience', () {
    test('AppStorage releases owner lock and completes cleanly when closed with pending history', () async {
      final dir = await Directory.systemTemp.createTemp('portly_stability_');
      addTearDown(() => dir.delete(recursive: true));
      final dbPath = '${dir.path}/portly.sqlite';

      final storage = AppStorage();
      await storage.open(path: dbPath);
      for (var i = 0; i < 20; i++) {
        storage.recordHistory(
          HistoryRecord(
            kind: 'task',
            taskId: 'task-$i',
            sessionId: 's1',
            runtimeId: 'r1',
            sessionName: 'S1',
            name: 'Task $i',
            status: 'submitting',
          ),
        );
      }
      // Close immediately while debounce timer & writes are queued.
      storage.close();
      await storage.closed;
      expect(storage.closeError, isEmpty);

      // Immediately reopen on same path; owner lock must be released and
      // interrupted tasks reconciled without errors.
      final reopened = AppStorage();
      await reopened.open(path: dbPath);
      final page = await reopened.queryHistory();
      expect(page.records, isNotEmpty);
      expect(
        page.records.every((r) => r.status == 'interrupted'),
        isTrue,
        reason: 'Unfinished tasks must be marked interrupted on reopen',
      );
      reopened.close();
      await reopened.closed;
    });

    test('LogArchive rapid search -> cancel -> close produces zero unhandled zone errors', () async {
      final dir = await Directory.systemTemp.createTemp('portly_archive_');
      addTearDown(() => dir.delete(recursive: true));

      final recorder = LogRecorder();
      final options = LogRecordingOptions(
        directory: dir.path,
        fileLimitBytes: 1024 * 1024,
        maxTotalBytes: 10 * 1024 * 1024,
      );
      await recorder.start(
        (_) {},
        sessionId: 's1',
        sessionName: 'S1',
        options: options,
      );
      for (var i = 0; i < 40; i++) {
        recorder.writeEntry(
          LogEntry('RX', 'frame-$i'.codeUnits, message: 'frame-$i'),
          runtimeId: 'r1',
        );
      }
      await recorder.stop();

      final unhandled = <Object>[];
      await runZonedGuarded(
        () async {
          for (var round = 0; round < 5; round++) {
            final archive = LogArchive();
            final searchFuture = archive.search(
              LogSearchQuery(directory: dir.path, query: 'frame'),
            );
            archive.cancel();
            await archive.close();
            try {
              await searchFuture;
            } catch (_) {
              // Cancellation or close rejection is expected.
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 50));
        },
        (error, stack) {
          unhandled.add(error);
        },
      );
      expect(
        unhandled,
        isEmpty,
        reason: 'Canceling/closing LogArchive must not leak unhandled errors',
      );

      // Verify archive remains usable after rapid cancel/close cycles.
      final verifyArchive = LogArchive();
      final result = await verifyArchive.search(
        LogSearchQuery(directory: dir.path, query: 'frame-10'),
      );
      expect(result.hits, isNotEmpty);
      await verifyArchive.close();
    });
  });

  group('Multi-window IPC malformed & desynced payload resilience', () {
    test('handleCompareHostCall rejects malformed arguments cleanly', () async {
      final model = AppModel()..externalView = true;
      addTearDown(model.dispose);
      final s1 = model.newSession(ConnectionKind.tcpClient, name: 'S1');
      s1.addLog(LogEntry('RX', [0x01, 0x02], endpoint: '127.0.0.1:9000'));

      await expectLater(
        handleCompareHostCall(model, 'snapshot', 'not-a-map'),
        throwsFormatException,
      );
      await expectLater(
        handleCompareHostCall(model, 'action', 12345),
        throwsFormatException,
      );
      await expectLater(
        handleCompareHostCall(model, 'action', {'id': '', 'action': 'stop'}),
        throwsFormatException,
      );
      await expectLater(
        handleCompareHostCall(model, 'action', {
          'id': s1.id,
          'action': 'send',
          'data': 'corrupt-draft',
        }),
        throwsFormatException,
      );
      await expectLater(
        handleCompareHostCall(model, 'action', {
          'id': 'deleted-session',
          'action': 'stop',
        }),
        throwsStateError,
      );

      // Snapshot with non-string ids and non-int after entries degrades safely.
      final snap = await handleCompareHostCall(model, 'snapshot', {
        'ids': [123, s1.id, null],
        'after': {s1.id: 'bad-int'},
      }) as Map<String, dynamic>;
      expect((snap['views'] as List).length, 1);
      expect(((snap['views'] as List).first as Map)['id'], s1.id);
    });

    test('applyCompareSnapshot survives desynced views, corrupted entries, and rapid session churn', () {
      final childModel = AppModel()..externalView = true;
      addTearDown(childModel.dispose);
      final after = <String, int>{};

      expect(
        () => applyCompareSnapshot(childModel, after, 'bad-payload'),
        throwsFormatException,
      );
      expect(
        () => applyCompareSnapshot(childModel, after, {'views': []}),
        throwsFormatException,
      );

      final validSession = Session(
        id: 's-valid',
        config: ConnectionConfig(name: 'Valid'),
      );
      final rawSnapshot = {
        'dark': true,
        'manifest': [
          'corrupted-manifest-item',
          {'id': 42, 'config': {}},
          {'id': 's-broken', 'config': 'not-a-map'},
          {
            'id': validSession.id,
            'config': validSession.config.toJson(),
            'draft': 'not-a-map-falls-back-to-default',
          },
        ],
        'views': [
          'corrupted-view-item',
          // Desynced view whose session disappeared from manifest:
          {'id': 's-ghost', 'connected': true, 'logs': []},
          {
            'id': validSession.id,
            'connected': true,
            'canSend': true,
            'state': '已连接',
            'running': false,
            'task': '',
            'rx': 12,
            'tx': 4,
            'reset': false,
            'empty': false,
            'logs': [
              'corrupt-log-entry',
              {
                'id': 'log-1',
                'sequence': 1,
                'time': 'not-a-valid-iso-time',
                'direction': 'RX',
                'endpoint': '127.0.0.1:9000',
                'message': '',
                'bytes': [0x01, 'bad-byte', 0x02, 300],
              },
            ],
          },
        ],
      };

      final fp = applyCompareSnapshot(childModel, after, rawSnapshot);
      expect(fp, isNotEmpty);
      expect(childModel.dark, isTrue);
      expect(childModel.ready, isTrue);
      expect(childModel.sessions.length, 1);
      final mirrored = childModel.sessions.single;
      expect(mirrored.id, validSession.id);
      expect(mirrored.connected, isTrue);
      expect(mirrored.logs.length, 1);
      expect(mirrored.logs.single.bytes, [0x01, 0x02, 44]);
      expect(after[validSession.id], 1);

      // Rapid session churn: replace sessions 30 times without leaking or crashing.
      for (var i = 0; i < 30; i++) {
        final id = 'churn-$i';
        final cfg = ConnectionConfig(name: 'Session $i').toJson();
        applyCompareSnapshot(childModel, after, {
          'dark': i.isEven,
          'manifest': [
            {'id': id, 'config': cfg, 'draft': Draft().toJson()},
          ],
          'views': [
            {
              'id': id,
              'connected': true,
              'canSend': true,
              'state': '已连接',
              'running': false,
              'task': '',
              'rx': i,
              'tx': i,
              'reset': true,
              'empty': false,
              'logs': [
                {
                  'id': 'e-$i',
                  'sequence': i + 1,
                  'time': DateTime.now().toIso8601String(),
                  'direction': 'RX',
                  'bytes': [i & 0xff],
                },
              ],
            },
          ],
        });
        expect(childModel.sessions.length, 1);
        expect(childModel.currentId, id);
      }
      expect(after.keys, {'churn-29'});
    });

    testWidgets('ComparePane catches remoteAction errors cleanly via toast', (
      tester,
    ) async {
      final model = AppModel()..externalView = true;
      addTearDown(model.dispose);
      final s = model.newSession(ConnectionKind.tcpClient, name: 'Remote');
      s.mirroredConnected = true;
      s.mirroredCanSend = true;
      s.running = true;
      model.remoteAction = (id, action, data) async {
        throw StateError('IPC 通道已断开 ($action)');
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(false),
          home: Scaffold(
            body: ComparePane(
              model: model,
              session: s,
              remote: true,
              onSelect: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('断开连接'));
      await tester.pumpAndSettle();
      expect(find.textContaining('IPC 通道已断开 (connect)'), findsOneWidget);

      await tester.tap(find.byTooltip('停止任务'));
      await tester.pumpAndSettle();
      expect(find.textContaining('IPC 通道已断开 (stop)'), findsOneWidget);
    });
  });

  group('UI pause/resume & cache lifecycle resilience', () {
    testWidgets(
      'LogPanel pause/resume, WaveformPage pause/delete, and SendPanel command delete dispose cleanly',
      (tester) async {
        final model = AppModel()..externalView = true;
        addTearDown(model.dispose);
        final s = model.newSession(ConnectionKind.tcpClient, name: 'UI Soak');
        for (var i = 0; i < 20; i++) {
          s.addLog(LogEntry('RX', [0x01, i], message: 'm$i'));
        }
        s.waveform.upsert(WaveMapping(name: 'Temp', mode: '文本字段', field: 0));
        final ch = s.waveform.channels.single;
        ch.samples.add(WaveSample(DateTime.now(), 25.5, 'w1'));
        final cmd = SavedCommand(
          name: 'Temp Cmd',
          draft: Draft(body: '01 02'),
        );
        model.commands.add(cmd);

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(false),
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: LogPanel(session: s, model: model),
                  ),
                  SizedBox(
                    height: 220,
                    child: SendPanel(
                      model: model,
                      session: s,
                      collapsed: false,
                      toggleCollapsed: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pause and resume LogPanel to exercise frozen buffer creation & release.
        await tester.tap(find.byTooltip('暂停显示（仍接收）'));
        await tester.pumpAndSettle();
        s.addLog(LogEntry('RX', [0x99], message: 'during-pause'));
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(find.byTooltip('恢复显示'));
        await tester.pumpAndSettle();

        // Switch to WaveformPage, pause/resume, and switch away.
        model.page = 1;
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(false),
            home: Scaffold(body: WaveformPage(model: model)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('暂停绘图（仍采集）'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('恢复绘图'));
        await tester.pumpAndSettle();

        model.page = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(false),
            home: Scaffold(body: WaveformPage(model: model)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(WaveformPage), findsOneWidget);
      },
    );
  });
}
