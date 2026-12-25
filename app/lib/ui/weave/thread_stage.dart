// 織線：從側欄選中的會話，到對話，到輸入卡，是同一條細線。
//
// 線只說一件事：你正在跟誰說話、他是不是在工作。工作中是那個 CLI 的顏色，閒著時退成接縫色；你說的每句話是線上的一個點，
// 等你決定的事是琥珀色的點。沒有動畫，不畫質感：有質感的只有布（織帶與「按时间」頁）。
//
// 畫在內容底下：卡片、輸入卡自然蓋住它，不會壓在字上。內容照原本的樣子排，只在 [ThreadMark] 登記位置。
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../logic/yarn.dart' show WeaveDyes;
import '../ui_scale.dart' show UiScale;
import 'thread_marks.dart';

/// 對話內容左邊讓出 [gutter]，線在輸入卡左緣往右 [inset]，正文在線右邊 [reach]。手機的正文不能再窄，線貼著邊走。
enum ThreadRoom {
  desk(22, 6, 16),
  phone(14, 6.5, 13.5);

  const ThreadRoom(this.gutter, this.inset, this.reach);

  final double gutter;
  final double inset;
  final double reach;

  static ThreadRoom of(BuildContext context) => UiScale.mobileOf(context) ? phone : desk;
}

/// 對話的線。[dyes] 是這個會話的染色，[idle] 是閒著時的顏色。
class ThreadStage extends StatefulWidget {
  const ThreadStage({
    super.key,
    required this.dyes,
    required this.idle,
    required this.child,
    this.working = false,
    this.sidebar,
    this.enabled = true,
  });

  final WeaveDyes dyes;
  final Color idle;
  final bool working;

  /// 側欄的記號；側欄收起時線從頂上下來。
  final ThreadRegistry? sidebar;

  /// 看的不是對話（終端、團隊的其他分頁）或關閉织线時不畫；內容照舊排，不重建。
  final bool enabled;
  final Widget child;

  @override
  State<ThreadStage> createState() => _ThreadStageState();
}

class _ThreadStageState extends State<ThreadStage> with SingleTickerProviderStateMixin, ThreadWatch<ThreadStage> {
  final _registry = ThreadRegistry();
  final _paintKey = GlobalKey();

  /// 0 是閒著的顏色，1 是工作中的顏色。
  late final _tint = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: widget.working ? 1 : 0,
  );
  ThreadRoom _room = ThreadRoom.desk;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _room = ThreadRoom.of(context);
  }

  @override
  void didUpdateWidget(ThreadStage old) {
    super.didUpdateWidget(old);
    if (old.working == widget.working) return;
    final to = widget.working ? 1.0 : 0.0;
    widget.enabled && !MediaQuery.disableAnimationsOf(context) ? _tint.animateTo(to) : _tint.value = to;
  }

  @override
  void dispose() {
    _tint.dispose();
    _registry.dispose();
    super.dispose();
  }

  ThreadScene? _scene() {
    final box = _paintKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !widget.enabled) return null;
    return ThreadScene.of(box, _registry, _room == ThreadRoom.phone ? null : widget.sidebar);
  }

  @override
  int? measure() => _scene()?.hashCode;

  @override
  void moved() => _registry.changed();

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
    onNotification: (_) {
      _registry.changed();
      return false;
    },
    child: ThreadScope(
      registry: widget.enabled ? _registry : null,
      dyes: widget.dyes,
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: _paintKey,
                    painter: _StagePainter(this, widget, Listenable.merge([_registry, _tint, widget.sidebar])),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    ),
  );
}

/// 這一刻所有位置（都在這一層的座標裡）。
@immutable
class ThreadScene {
  const ThreadScene._({required this.size, required this.entry, required this.dots, required this.chat, this.dock});

  factory ThreadScene.of(RenderBox box, ThreadRegistry stage, ThreadRegistry? sidebar) => ThreadScene._(
    size: box.size,
    entry: _entryOf(box, sidebar?.one(ThreadPart.row)),
    dots: [
      for (final part in const [ThreadPart.knot, ThreadPart.ask])
        for (final m in stage.of(part))
          if (m.within(box) case final r? when r.bottom > 0 && r.top < box.size.height)
            (math.min(r.top + 19, r.center.dy), m.data is Color ? m.data! as Color : null),
    ]..sort((a, b) => a.$1.compareTo(b.$1)),
    chat: stage.one(ThreadPart.chat)?.within(box) ?? Offset.zero & box.size,
    dock: _dockOf(box, stage.one(ThreadPart.dock)),
  );

  /// 輸入卡的左緣與線的盡頭：圓角在這裡往下彎，多畫一點才接得到；上緣接著工作小卡時是平的（記號的 data 為真）。
  static Offset? _dockOf(RenderBox box, RenderThreadMark? mark) {
    final card = mark?.within(box);
    return card == null ? null : Offset(card.left, card.top + (mark!.data == true ? 0 : 3));
  }

  /// 選中的那張卡片：右緣、中間的高度，與看得到多少（捲出側欄時淡掉）。
  static (double, double, double)? _entryOf(RenderBox box, RenderThreadMark? mark) {
    final card = mark?.within(box);
    if (card == null || card.right > 0 || card.right < -32) return null;
    var seen = 1.0;
    if (RenderAbstractViewport.maybeOf(mark) case final RenderBox view when view.hasSize) {
      final range = MatrixUtils.transformRect(view.getTransformTo(box), Offset.zero & view.size);
      seen = (math.min(card.center.dy - range.top, range.bottom - card.center.dy) / 20).clamp(0, 1);
    }
    return seen == 0 ? null : (card.right, card.center.dy, seen);
  }

  final Size size;
  final (double, double, double)? entry;

  /// 線上的點：高度與自己的顏色（null 跟著線）。
  final List<(double, Color?)> dots;

  /// 對話看得到的範圍：線從它的上緣開始，點不會跑到底下的小卡之間。
  final Rect chat;

  /// 線的盡頭：輸入卡的左緣與上緣。
  final Offset? dock;

  @override
  int get hashCode => Object.hash(size, entry, Object.hashAll(dots), chat, dock);

  @override
  bool operator ==(Object other) => other is ThreadScene && other.hashCode == hashCode;
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.state, this.widget, Listenable repaint) : super(repaint: repaint);

  final _ThreadStageState state;
  final ThreadStage widget;

  static const _width = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final scene = state._scene();
    if (scene == null) return;
    state.drawn(scene.hashCode);
    final dock = scene.dock;
    if (dock == null) return;
    final color = Color.lerp(widget.idle, Color(0xFF000000 | widget.dyes.thread.packed), state._tint.value)!;
    final x = dock.dx + state._room.inset, top = math.max(0.0, scene.chat.top);
    final end = dock.dy;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width;

    // 頂端淡出：對話在標題列底下繼續，線也是
    canvas.drawLine(
      Offset(x, top),
      Offset(x, end),
      line..shader = ui.Gradient.linear(Offset(0, top), Offset(0, top + 28), [color.withValues(alpha: 0), color]),
    );
    line.shader = null;

    if (scene.entry case (final from, final y, final seen)) {
      const turn = 10.0;
      final at = y.clamp(top + 12, math.max(top + 12, end - turn - 8)).toDouble();
      if ((at - y).abs() < 1) {
        canvas.drawPath(
          Path()
            ..moveTo(from, y)
            ..lineTo(x - turn, y)
            ..quadraticBezierTo(x, y, x, y + turn),
          line..color = color.withValues(alpha: color.a * seen),
        );
      }
    }

    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(x - 8, top, x + 8, math.min(scene.chat.bottom, dock.dy - 7)));
    for (final (y, own) in scene.dots) {
      canvas.drawCircle(Offset(x, y), own == null ? 3.2 : 4.2, Paint()..color = own ?? color);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.widget.dyes != widget.dyes ||
      old.widget.idle != widget.idle ||
      old.widget.enabled != widget.enabled ||
      old.widget.sidebar != widget.sidebar;
}
