import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const blue = Color(0xFF3269F6);
const green = Color(0xFF18A77D);
const amber = Color(0xFFE59524);
const coral = Color(0xFFD95360);
const muted = Color(0xFF8692A8);
const ink = Color(0xFF202D45);
const mono = TextStyle(
  fontFamily: 'JetBrainsMono',
  fontFamilyFallback: [
    'Menlo',
    'Consolas',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
    'PingFang SC',
    'Noto Sans CJK SC',
    'Noto Sans SC',
  ],
  letterSpacing: .2,
);

Color accent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF93B8FF)
    : blue;

Color successColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF34D399)
    : green;

Color dangerColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFF7A85)
    : coral;

final _themeCache = <(TargetPlatform, bool), ThemeData>{};

ThemeData appTheme(bool dark) => _themeCache.putIfAbsent((
  defaultTargetPlatform,
  dark,
), () => _buildAppTheme(dark, defaultTargetPlatform));

ThemeData _buildAppTheme(bool dark, TargetPlatform platform) {
  final (fontFamily, fontFallbacks) = switch (platform) {
    TargetPlatform.windows => (
      'Microsoft YaHei UI',
      const ['Microsoft YaHei', 'Segoe UI', 'Noto Sans CJK SC', 'Noto Sans SC'],
    ),
    TargetPlatform.linux => (
      'Noto Sans',
      const ['Noto Sans CJK SC', 'Noto Sans SC', 'DejaVu Sans'],
    ),
    _ => ('PingFang SC', const ['Microsoft YaHei', 'Noto Sans CJK SC']),
  };
  final scheme = ColorScheme.fromSeed(
    seedColor: blue,
    primary: dark ? const Color(0xFF93B8FF) : blue,
    secondary: dark ? const Color(0xFF93B8FF) : blue,
    brightness: dark ? Brightness.dark : Brightness.light,
    surface: dark ? const Color(0xFF1A2232) : Colors.white,
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(
      color: dark ? const Color(0xFF324058) : const Color(0xFFE2E8F2),
    ),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? const Color(0xFF121825)
        : const Color(0xFFF3F6FB),
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallbacks,
    textTheme: TextTheme(
      bodyMedium: TextStyle(
        fontSize: 13,
        color: dark ? const Color(0xFFE6ECF8) : ink,
      ),
      bodySmall: const TextStyle(fontSize: 11, color: muted),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: dark ? Colors.white : ink,
      ),
    ),
    dividerColor: dark ? const Color(0xFF2B374C) : const Color(0xFFEAEEF6),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1F2A3C) : const Color(0xFFFAFBFE),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(
          color: dark ? const Color(0xFF93B8FF) : blue,
          width: 1.5,
        ),
      ),
      hintStyle: const TextStyle(color: muted, fontSize: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: blue,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        foregroundColor: dark ? Colors.white70 : ink,
        side: BorderSide(
          color: dark ? const Color(0xFF39475F) : const Color(0xFFE0E6F1),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: dark ? const Color(0xFF93B8FF) : blue,
        textStyle: const TextStyle(fontSize: 12),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: muted,
        hoverColor: (dark ? Colors.white : blue).withValues(alpha: .07),
        iconSize: 18,
        minimumSize: const Size(32, 32),
        maximumSize: const Size(36, 36),
        padding: const EdgeInsets.all(6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide(
        color: dark ? const Color(0xFF566682) : const Color(0xFFB8C3D7),
        width: 1.3,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 450),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF283449) : ink,
        borderRadius: BorderRadius.circular(7),
        border: dark
            ? Border.all(color: Colors.white.withValues(alpha: .08))
            : null,
      ),
      textStyle: const TextStyle(color: Colors.white, fontSize: 11),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF263348) : ink,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: dark ? const Color(0xFF2E3C54) : const Color(0xFFE7ECF5),
        ),
      ),
      backgroundColor: scheme.surface,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(fontSize: 12, color: scheme.onSurface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: dark ? const Color(0xFF324058) : const Color(0xFFE3E8F2),
        ),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(4),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => (dark ? const Color(0xFF71819C) : const Color(0xFFA7B3C8))
            .withValues(alpha: states.contains(WidgetState.dragged) ? .9 : .55),
      ),
      trackVisibility: const WidgetStatePropertyAll(false),
      crossAxisMargin: 3,
      mainAxisMargin: 6,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(5)),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: dark ? const Color(0xFF324058) : const Color(0xFFE3E8F2),
            ),
          ),
        ),
      ),
    ),
    splashFactory: NoSplash.splashFactory,
  );
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: isDark
            ? const []
            : [
                BoxShadow(
                  color: const Color(0xFF152238).withValues(alpha: .035),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: color ?? theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: theme.dividerColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class Segment extends StatefulWidget {
  final List<String> labels;
  final int value;
  final ValueChanged<int> onChanged;
  const Segment({
    super.key,
    required this.labels,
    required this.value,
    required this.onChanged,
  });
  @override
  State<Segment> createState() => _SegmentState();
}

class _SegmentState extends State<Segment> {
  final _trackKey = GlobalKey();
  late List<GlobalKey> _itemKeys = _buildKeys(widget.labels.length);
  double? _pillLeft, _pillWidth;
  int _hovered = -1;

  List<GlobalKey> _buildKeys(int count) =>
      List<GlobalKey>.generate(count, (_) => GlobalKey(), growable: false);

  @override
  void initState() {
    super.initState();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(Segment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.labels.length != widget.labels.length) {
      _itemKeys = _buildKeys(widget.labels.length);
      _pillLeft = null;
      _pillWidth = null;
    }
    if (oldWidget.value != widget.value ||
        oldWidget.labels.length != widget.labels.length ||
        !listEquals(oldWidget.labels, widget.labels)) {
      _scheduleMeasure();
    }
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureSelected();
    });
  }

  void _measureSelected() {
    final index = widget.value;
    if (index < 0 || index >= _itemKeys.length) return;
    final trackBox = _trackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox =
        _itemKeys[index].currentContext?.findRenderObject() as RenderBox?;
    if (trackBox == null ||
        itemBox == null ||
        !trackBox.hasSize ||
        !itemBox.hasSize) {
      return;
    }
    final offset = itemBox.localToGlobal(Offset.zero, ancestor: trackBox);
    final left = offset.dx;
    final width = itemBox.size.width;
    if (_pillLeft != left || _pillWidth != width) {
      setState(() {
        _pillLeft = left;
        _pillWidth = width;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final instant = MediaQuery.disableAnimationsOf(context);
    final duration = instant
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final hasMeasured = _pillLeft != null && _pillWidth != null;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: isDark ? .6 : .5),
          width: .8,
        ),
      ),
      child: Stack(
        key: _trackKey,
        children: [
          if (hasMeasured)
            AnimatedPositioned(
              duration: duration,
              curve: Curves.easeOutCubic,
              left: _pillLeft!,
              top: 0,
              bottom: 0,
              width: _pillWidth!,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? .24 : .06,
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(widget.labels.length, (i) {
              final selected = widget.value == i;
              final hovered = _hovered == i && !selected;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: MouseRegion(
                  onEnter: (_) => setState(() => _hovered = i),
                  onExit: (_) {
                    if (_hovered == i) setState(() => _hovered = -1);
                  },
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => widget.onChanged(i),
                    child: AnimatedContainer(
                      key: _itemKeys[i],
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: selected && !hasMeasured
                            ? theme.colorScheme.surface
                            : hovered
                            ? theme.colorScheme.onSurface.withValues(alpha: .04)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: theme.textTheme.bodyMedium?.fontFamily,
                          fontFamilyFallback:
                              theme.textTheme.bodyMedium?.fontFamilyFallback,
                          color: selected
                              ? accent(context)
                              : hovered
                              ? theme.colorScheme.onSurface.withValues(
                                  alpha: .82,
                                )
                              : muted,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                        child: Text(widget.labels[i]),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class Pick<T> extends StatefulWidget {
  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;
  const Pick({
    super.key,
    required this.value,
    required this.options,
    this.onChanged,
  });
  @override
  State<Pick<T>> createState() => _PickState<T>();
}

class _PickState<T> extends State<Pick<T>> {
  final _focus = FocusNode();
  final _menu = MenuController();
  bool _open = false;
  bool _hovered = false;
  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final value = widget.value,
          options = widget.options,
          onChanged = widget.onChanged;
      final theme = Theme.of(context), enabled = onChanged != null;
      final width = bounds.maxWidth.isFinite ? bounds.maxWidth : 220.0;
      final instant = MediaQuery.disableAnimationsOf(context);
      return MenuAnchor(
        controller: _menu,
        childFocusNode: _focus,
        consumeOutsideTap: true,
        onOpen: () {
          if (mounted) setState(() => _open = true);
        },
        onClose: () {
          if (mounted) setState(() => _open = false);
        },
        style: MenuStyle(
          minimumSize: WidgetStatePropertyAll(Size(width, 0)),
          maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 300)),
        ),
        menuChildren: options.entries
            .map(
              (entry) => MenuItemButton(
                key: ValueKey('pick-option-${entry.key}'),
                onPressed: enabled ? () => onChanged(entry.key) : null,
                style: ButtonStyle(
                  minimumSize: WidgetStatePropertyAll(
                    Size((width - 10).clamp(80, 700), 34),
                  ),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 10),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) => entry.key == value
                        ? accent(context).withValues(alpha: .11)
                        : states.contains(WidgetState.hovered) ||
                              states.contains(WidgetState.focused)
                        ? theme.scaffoldBackgroundColor
                        : Colors.transparent,
                  ),
                  foregroundColor: WidgetStatePropertyAll(
                    entry.key == value
                        ? accent(context)
                        : theme.colorScheme.onSurface,
                  ),
                ),
                trailingIcon: entry.key == value
                    ? Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: accent(context),
                      )
                    : const SizedBox(width: 16),
                child: Text(entry.value, style: const TextStyle(fontSize: 12)),
              ),
            )
            .toList(),
        builder: (context, controller, _) => CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): controller.close,
          },
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Tooltip(
              message: options[value] ?? '',
              waitDuration: const Duration(milliseconds: 800),
              child: OutlinedButton(
                focusNode: _focus,
                onPressed: enabled
                    ? () {
                        _focus.requestFocus();
                        if (controller.isOpen) {
                          controller.close();
                        } else {
                          controller.open();
                        }
                      }
                    : null,
                style: ButtonStyle(
                  minimumSize: WidgetStatePropertyAll(Size(width, 36)),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 11),
                  ),
                  backgroundColor: WidgetStatePropertyAll(
                    theme.inputDecorationTheme.fillColor,
                  ),
                  side: WidgetStateProperty.resolveWith(
                    (states) => BorderSide(
                      color: _open || states.contains(WidgetState.focused)
                          ? accent(context)
                          : _hovered && enabled
                          ? accent(context).withValues(alpha: .45)
                          : theme
                                .inputDecorationTheme
                                .enabledBorder!
                                .borderSide
                                .color,
                      width: _open || states.contains(WidgetState.focused)
                          ? 1.5
                          : 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        options[value] ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: enabled ? theme.colorScheme.onSurface : muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    AnimatedRotation(
                      turns: _open ? .5 : 0,
                      duration: instant
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 17,
                        color: _open ? accent(context) : muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class EdgeScroll extends StatefulWidget {
  final Widget Function(BuildContext, ScrollController) builder;
  final ScrollController? controller;
  const EdgeScroll({super.key, required this.builder, this.controller});
  @override
  State<EdgeScroll> createState() => _EdgeScrollState();
}

class _EdgeScrollState extends State<EdgeScroll> {
  late final ScrollController _ownController = ScrollController();
  @override
  void dispose() {
    _ownController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller ?? _ownController;
    return Scrollbar(
      controller: controller,
      interactive: true,
      child: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: widget.builder(context, controller),
      ),
    );
  }
}

class Labeled extends StatelessWidget {
  final String label;
  final Widget child;
  const Labeled(this.label, this.child, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: muted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 7),
        child,
      ],
    ),
  );
}

class StatusDot extends StatefulWidget {
  final bool active;
  final Color? activeColor;
  const StatusDot(this.active, {super.key, this.activeColor});
  @override
  State<StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<StatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ripple = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didUpdateWidget(StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      if (!MediaQuery.disableAnimationsOf(context)) {
        _ripple.forward(from: 0);
      }
    } else if (!widget.active) {
      _ripple.reset();
    }
  }

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.activeColor ?? successColor(context);
    return SizedBox(
      width: 13,
      height: 13,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _ripple,
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(_ripple.value);
              if (_ripple.isDismissed || _ripple.isCompleted) {
                return const SizedBox.shrink();
              }
              return Container(
                width: 7 + 12 * t,
                height: 7 + 12 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: color.withValues(alpha: (1 - t) * .65),
                    width: 1.5,
                  ),
                ),
              );
            },
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: widget.active ? color : const Color(0xFFB6C0D1),
              shape: BoxShape.circle,
              boxShadow: widget.active
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: .22),
                        blurRadius: 4,
                        spreadRadius: 2,
                      ),
                    ]
                  : const [],
            ),
          ),
        ],
      ),
    );
  }
}

/// Finite one-shot activity LED that flashes briefly when [count] increases.
class ActivityLed extends StatefulWidget {
  final int count;
  final Color color;
  const ActivityLed({super.key, required this.count, required this.color});
  @override
  State<ActivityLed> createState() => _ActivityLedState();
}

class _ActivityLedState extends State<ActivityLed>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void didUpdateWidget(ActivityLed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count > oldWidget.count &&
        !MediaQuery.disableAnimationsOf(context)) {
      _flash.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _flash,
    builder: (context, _) {
      final glow = _flash.isAnimating
          ? 1.0 - Curves.easeOutCubic.transform(_flash.value)
          : 0.0;
      return Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.lerp(muted.withValues(alpha: .35), widget.color, glow),
          boxShadow: glow > .05
              ? [
                  BoxShadow(
                    color: widget.color.withValues(alpha: glow * .55),
                    blurRadius: 6 * glow,
                    spreadRadius: 1.5 * glow,
                  ),
                ]
              : const [],
        ),
      );
    },
  );
}

class HoverSplitter extends StatefulWidget {
  final Axis axis;
  final GestureDragUpdateCallback onDragUpdate;
  final bool enabled;
  const HoverSplitter({
    super.key,
    required this.axis,
    required this.onDragUpdate,
    this.enabled = true,
  });
  @override
  State<HoverSplitter> createState() => _HoverSplitterState();
}

class _HoverSplitterState extends State<HoverSplitter> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final horizontal = widget.axis == Axis.horizontal;
    final active = widget.enabled && (_hovered || _dragging);
    return MouseRegion(
      cursor: !widget.enabled
          ? SystemMouseCursors.basic
          : horizontal
          ? SystemMouseCursors.resizeUpDown
          : SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: widget.enabled
            ? (_) => setState(() => _dragging = true)
            : null,
        onPanEnd: widget.enabled
            ? (_) => setState(() => _dragging = false)
            : null,
        onPanCancel: widget.enabled
            ? () => setState(() => _dragging = false)
            : null,
        onPanUpdate: widget.enabled ? widget.onDragUpdate : null,
        child: SizedBox(
          width: horizontal ? double.infinity : 12,
          height: horizontal ? 13 : double.infinity,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              width: horizontal ? (active ? 54 : 32) : (active ? 4 : 3),
              height: horizontal ? (active ? 4 : 3) : (active ? 54 : 32),
              decoration: BoxDecoration(
                color: active
                    ? accent(context).withValues(alpha: _dragging ? .85 : .55)
                    : muted.withValues(alpha: .24),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text),
      width: 480,
      duration: const Duration(seconds: 3),
    ),
  );
}

Widget iconAction(IconData icon, String tooltip, VoidCallback? onPressed) =>
    IconButton(tooltip: tooltip, onPressed: onPressed, icon: Icon(icon));

Widget check(String label, bool value, ValueChanged<bool> onChanged) =>
    MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
