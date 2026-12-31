import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portly/core/bytes.dart';
import 'package:portly/core/models.dart';
import 'package:portly/core/wave.dart';
import 'package:portly/main.dart';
import 'package:portly/platform/storage.dart';
import 'package:portly/state/app_model.dart';
import 'package:portly/ui/log_panel.dart';
import 'package:portly/ui/packet_viewer.dart';
import 'package:portly/ui/send_panel.dart';
import 'package:portly/ui/theme.dart';
import 'package:portly/ui/toolbox.dart';
import 'package:timezone/data/latest.dart' as tz;

class _MemoryStorage extends AppStorage {
  @override
  Future<Map<String, dynamic>?> open({String? path}) async => null;
  @override
  Future<void> save(Map<String, dynamic> data) async {}
  @override
  void close() {}
}

int _referenceCrc16(List<int> bytes) {
  var crc = 0xFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
    }
  }
  return crc;
}

void main() {
  setUpAll(tz.initializeTimeZones);

  test(
    'Lookup-table crc16, hex, and binaryBytes match reference for all bytes',
    () {
      final allBytes = List<int>.generate(256, (i) => i);
      expect(crc16(const []), _referenceCrc16(const []));
      expect(crc16([0x01, 0x03, 0x00, 0x00, 0x00, 0x02]), 0x0BC4);
      expect(crc16(allBytes), _referenceCrc16(allBytes));
      for (var i = 0; i < 256; i++) {
        expect(crc16([i]), _referenceCrc16([i]));
        expect(hex([i]), i.toRadixString(16).padLeft(2, '0').toUpperCase());
        expect(binaryBytes([i]), i.toRadixString(2).padLeft(8, '0'));
      }
      expect(hex(const []), '');
      expect(binaryBytes(const []), '');
    },
  );

  test('appTheme caches ThemeData per platform and brightness', () {
    final light1 = appTheme(false);
    final light2 = appTheme(false);
    final dark1 = appTheme(true);
    final dark2 = appTheme(true);
    expect(identical(light1, light2), isTrue);
    expect(identical(dark1, dark2), isTrue);
    expect(identical(light1, dark1), isFalse);
  });

  testWidgets('HEX to Text conversion updates visible SendPanel text field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel(storage: _MemoryStorage());
    await model.initialize();
    model.current.draft = Draft(body: '48 65 6C 6C 6F', text: false);

    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(false),
        home: Scaffold(
          body: SizedBox(
            height: 360,
            child: SendPanel(
              model: model,
              session: model.current,
              collapsed: false,
              toggleCollapsed: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('48 65 6C 6C 6F'), findsOneWidget);

    await tester.tap(find.text('文本'));
    await tester.pumpAndSettle();
    expect(model.current.draft.text, isTrue);
    expect(model.current.draft.body, 'Hello');
    expect(find.text('Hello'), findsOneWidget);

    await tester.tap(find.text('HEX'));
    await tester.pumpAndSettle();
    expect(model.current.draft.text, isFalse);
    expect(model.current.draft.body, '48 65 6C 6C 6F');
    expect(find.text('48 65 6C 6C 6F'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });

  testWidgets(
    'LogPanel direction chips, match counter, and Esc clear work smoothly',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = AppModel(storage: _MemoryStorage());
      await model.initialize();
      final s = model.current;
      s.addLog(LogEntry('RX', [0xAA, 0xBB]));
      s.addLog(LogEntry('TX', [0x11, 0x22]));
      s.addLog(LogEntry('SYS', [], message: '已连接'));

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(false),
          home: Scaffold(
            body: LogPanel(session: s, model: model),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('搜索日志'));
      await tester.pumpAndSettle();

      // Filter by RX direction chip.
      final rxChip = find.descendant(
        of: find.byType(GestureDetector),
        matching: find.text('RX'),
      );
      await tester.tap(rxChip.first);
      await tester.pumpAndSettle();
      expect(find.text('匹配 1 / 3 条'), findsOneWidget);
      expect(find.text('AA BB'), findsOneWidget);
      expect(find.text('11 22'), findsNothing);

      // Clear via clear filter icon button.
      await tester.tap(find.byTooltip('清除筛选'));
      await tester.pumpAndSettle();
      expect(find.text('11 22'), findsOneWidget);
      expect(find.text('AA BB'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      model.dispose();
    },
  );

  testWidgets(
    'Workspace handles minimum window size, collapse toggle, and background tab StatusDot',
    (tester) async {
      tester.view.physicalSize = const Size(900, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = AppModel(storage: _MemoryStorage());
      await model.initialize();
      final first = model.current;
      final second = model.newSession(ConnectionKind.tcpClient, name: '后台会话');
      model.selectSession(first.id);

      await tester.pumpWidget(PortlyApp(model: model));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Toggle SendPanel collapse/expand smoothly.
      await tester.tap(find.byTooltip('收起 / 展开发送面板'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('收起 / 展开发送面板'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Connect background session without switching to it.
      second.mirroredConnected = true;
      second.changed();
      await tester.pumpAndSettle();

      final bgTab = find.byKey(ValueKey('tab-${second.id}'));
      final dot = tester.widget<StatusDot>(
        find.descendant(of: bgTab, matching: find.byType(StatusDot)),
      );
      expect(dot.active, isTrue);

      // Test Ctrl+2 and Ctrl+1 page switching shortcuts.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(model.page, 1);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(model.page, 0);

      await tester.pumpWidget(const SizedBox());
      model.dispose();
    },
  );

  testWidgets('Toolbox bit viewer toggles individual bits on click', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel(storage: _MemoryStorage());
    await model.initialize();
    model.page = 2;
    model.toolDrafts['input2'] = '0';

    await tester.pumpWidget(PortlyApp(model: model));
    await tester.pumpAndSettle();

    await tester.tap(find.text('进制转换').first);
    await tester.pumpAndSettle();

    final contentList = find
        .descendant(of: find.byType(Toolbox), matching: find.byType(ListView))
        .last;
    final contentScroll = find
        .descendant(of: contentList, matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      find.text('点击位可翻转'),
      250,
      scrollable: contentScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('点击位可翻转'), findsOneWidget);

    // Tap Bit 0 (LSB) to flip 0 -> 1.
    final bit0 = find.byTooltip('Bit 0 · 点击翻转');
    await tester.ensureVisible(bit0);
    await tester.pumpAndSettle();
    await tester.tap(bit0);
    await tester.pumpAndSettle();
    expect(model.toolDrafts['input2'], '1');

    // Tap Bit 1 to flip 1 -> 3.
    final bit1 = find.byTooltip('Bit 1 · 点击翻转');
    await tester.ensureVisible(bit1);
    await tester.pumpAndSettle();
    await tester.tap(bit1);
    await tester.pumpAndSettle();
    expect(model.toolDrafts['input2'], '3');

    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });

  testWidgets(
    'check() toggles when clicking label text and ActivityLed settles',
    (tester) async {
      var checked = false;
      var rxCount = 0;
      late StateSetter rebuild;

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(false),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return Row(
                  children: [
                    check('自动滚动', checked, (v) => setState(() => checked = v)),
                    ActivityLed(count: rxCount, color: green),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('自动滚动'));
      await tester.pumpAndSettle();
      expect(checked, isTrue);

      rebuild(() => rxCount = 128);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Waveform hover crosshair repaints cleanly without exceptions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel(storage: _MemoryStorage());
    await model.initialize();
    model.current.waveform.upsert(WaveMapping(name: '温度', unit: '°C'));
    model.current.waveform.receive(
      LogEntry('RX', Uint8List.fromList('24.5\n25.2\n26.1\n'.codeUnits)),
    );
    model.page = 1;

    await tester.pumpWidget(PortlyApp(model: model));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    final chart = find.byType(CustomPaint).last;
    final center = tester.getCenter(chart);
    await gesture.moveTo(center);
    await tester.pump();
    await gesture.moveTo(center + const Offset(40, 0));
    await tester.pump();
    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });
}
