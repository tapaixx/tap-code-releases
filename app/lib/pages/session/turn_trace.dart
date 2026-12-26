// 一輪工作在對話裡的樣子：平常是一行小字（读 2　搜 1　改 1　运行 1　14m 0s），點了展開成一塊淡底的逐條記錄。這裡只管
// 排版：左邊是動詞與對象，結果靠右，用時自己一欄，上下幾列才比得出哪一步最久。內容由對話頁（conversation.dart）放進來。
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../../logic/transcript.dart' show duration;
import '../../theme/theme.dart';
import '../../ui/code_tones.dart';
import '../../ui/form.dart' show cssPx;
import '../../ui/hover_reveal.dart';
import '../../ui/icon.dart';
import '../../ui/key_focus.dart';
import '../../ui/no_select_tap.dart';
import '../../ui/outset.dart';
import '../../ui/title_tip.dart';
import '../../ui/turning_arc.dart';
import '../../ui/ui_scale.dart';
import 'turn_outcome.dart' show CodaLink;

/// 步驟、輪末與「下一个待处理」共用的小字：12.5、行高 20、說明灰，數字等寬（用時一秒一跳時後面的字不動）。
TextStyle traceText(BuildContext context, {Color? color, FontWeight weight = FontWeight.w400}) {
  final k = cssPx(context);
  return TapText.sans(
    12.5 * k,
    height: 20 * k,
    weight: weight,
    color: color ?? TapTheme.colorsOf(context).mutedFg,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

/// 記錄裡的對象（命令、路徑）：等寬字，比說明深。
TextStyle traceCode(BuildContext context, {Color? color}) {
  final k = cssPx(context);
  return TapText.mono(13 * k, height: 20 * k, color: color ?? TapTheme.colorsOf(context).fg2);
}

/// 一輪（或其中一段）步驟的那一行：滑過是淡灰底，點了展開、收起。往左右各多出 8，淡灰底才不會貼著字。手機一行 42 高
/// 都點得到，清單的間距扣掉多出來的那一截（conversation.dart 的 [_topMargin]），看起來仍是一行小字。
class TraceHead extends StatefulWidget {
  const TraceHead({
    super.key,
    required this.open,
    required this.onToggle,
    required this.label,
    required this.children,
    this.live = false,
    this.tip = '',
  });

  final bool open;
  final VoidCallback onToggle;

  /// 讀屏讀的整句（畫面上只有縮寫的類別與數字）。
  final String label;

  /// 還在進行：前面是轉動的圓弧，箭頭移到後面。
  final bool live;

  /// 滑鼠停住時浮出的說明（模型、步驟數、增減行數）。
  final String tip;

  /// 這一行的幾段。還在進行時第一段是目前的動作，放不下時省略它；做完的放不下時折行，類別全部看得到。
  final List<Widget> children;

  @override
  State<TraceHead> createState() => _TraceHeadState();
}

class _TraceHeadState extends State<TraceHead> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = TapTheme.colorsOf(context);
    final k = cssPx(context);
    final touch = UiScale.touchOf(context);
    final chevron = AnimatedRotation(
      turns: widget.open ? 0.25 : 0,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : TapMotion.fast,
      curve: tapEase,
      child: TapIconView(TapIcon.chevronRight, size: 12 * k, stroke: 2, color: _hover ? c.fg : c.mutedFg),
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.live) TurningArc(size: 13 * k) else chevron,
        SizedBox(width: (widget.live ? 9 : 6) * k),
        if (widget.live) ...[
          for (final (index, child) in widget.children.indexed)
            if (index == 0) Flexible(child: child) else ...[SizedBox(width: 11 * k), child],
          SizedBox(width: 6 * k),
          chevron,
        ] else
          Flexible(
            child: Wrap(spacing: 11 * k, children: widget.children),
          ),
      ],
    );
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: Outset(
        left: 8 * k,
        child: TitleTip(
          // 展開後同樣的內容就在下面，不再浮出來蓋住第一列。
          message: widget.open ? '' : widget.tip,
          child: FocusTap(
            onTap: widget.onToggle,
            radius: TapSizes.radiusXs * 6 / 5,
            child: Semantics(
              container: true,
              button: true,
              expanded: widget.open,
              label: widget.label,
              // 底下的語意都收掉了，點擊要自己給：讀屏與網頁版的語意層送的是這個動作。
              onTap: widget.onToggle,
              excludeSemantics: true,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hover = true),
                onExit: (_) => setState(() => _hover = false),
                child: NoSelectTap(
                  onTap: widget.onToggle,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : TapMotion.fast,
                    constraints: BoxConstraints(minHeight: touch ? 42 : 28 * k),
                    padding: EdgeInsets.symmetric(horizontal: 8 * k),
                    decoration: BoxDecoration(
                      color: _hover && !touch ? c.muted : c.muted.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(TapSizes.radiusXs * 6 / 5),
                    ),
                    child: row,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 正在進行、還沒有步驟可以展開時的那一行（剛送出、正在寫回覆、等子代理）：樣子同 [TraceHead]，不能點。
class DoingLine extends StatelessWidget {
  const DoingLine({super.key, required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final k = cssPx(context);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: UiScale.touchOf(context) ? 36 : 28 * k),
        child: Row(
          children: [
            TurningArc(size: 13 * k),
            SizedBox(width: 9 * k),
            for (final (index, child) in children.indexed)
              if (index == 0) Flexible(child: child) else ...[SizedBox(width: 11 * k), child],
          ],
        ),
      ),
    );
  }
}

/// 「下一个待处理：<会话标题>」：剛處理完一個，接著去下一個，不必回到會話欄找。前面的琥珀圓點跟會話欄裡等你處理的同色。
class NextWaitingLine extends StatelessWidget {
  const NextWaitingLine({super.key, required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TapTheme.colorsOf(context);
    final k = cssPx(context);
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: Padding(
        padding: EdgeInsets.only(top: UiScale.touchOf(context) ? 1 : 6 * k),
        child: Outset(
          left: 6 * k,
          child: CodaLink(
            label: '下一个待处理：$title',
            onTap: onTap,
            builder: (context, color) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7 * k,
                  height: 7 * k,
                  decoration: BoxDecoration(color: c.warning, shape: BoxShape.circle),
                ),
                SizedBox(width: 7 * k),
                Flexible(
                  child: Text(
                    '下一个待处理：$title',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: traceText(context, color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 逐條記錄的那一塊：淡底、細邊，往外多出 16（手機 12），讓裡面的字跟正文在同一條左緣上。
class TracePanel extends StatelessWidget {
  const TracePanel({super.key, this.top = 4, required this.children});

  final List<Widget> children;

  /// 上面留多少（CSS 像素）：接在 [TraceHead] 下面時手機少留一些，那一行自己已經比字高。
  final double top;

  @override
  Widget build(BuildContext context) {
    final c = TapTheme.colorsOf(context);
    final k = cssPx(context);
    final out = chatOutset(context);
    // 自己的內距扣掉每一列的 8（滑過的淡灰底）與 1px 的邊。
    return Outset.sides(
      out,
      child: Container(
        margin: EdgeInsets.fromLTRB(0, top * k, 0, 8 * k),
        padding: EdgeInsets.symmetric(horizontal: out - 9 * k, vertical: 7 * k),
        decoration: BoxDecoration(
          color: sunkOf(c),
          border: Border.all(color: c.border, width: k),
          borderRadius: BorderRadius.circular(TapSizes.radiusMd),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }
}

/// 記錄裡的一列：動詞、對象、結果、用時。[tools] 是「预览」「标注」：電腦上滑過那一列才出現，放在用時那一欄的左邊，出現
/// 時結果不會移動；手機一直看得到。
class TraceRow extends StatefulWidget {
  const TraceRow({
    super.key,
    required this.verb,
    required this.content,
    this.verbColor,
    this.strong = false,
    this.result,
    this.time,
    this.tools = const [],
    this.onTap,
    this.expanded,
  });

  /// 記錄裡明細往右讓出多少：對齊對象那一欄（動詞的寬加間隔）。
  static double detailIndent(BuildContext context) => (UiScale.mobileOf(context) ? 8 : 8 + 28 + 10) * cssPx(context);

  final String verb;
  final Color? verbColor;
  final bool strong;
  final Widget content;
  final Widget? result;
  final Widget? time;
  final List<Widget> tools;

  /// 不能展開時是 null。
  final VoidCallback? onTap;
  final bool? expanded;

  @override
  State<TraceRow> createState() => _TraceRowState();
}

class _TraceRowState extends State<TraceRow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = TapTheme.colorsOf(context);
    final k = cssPx(context);
    final touch = UiScale.touchOf(context);
    final radius = TapSizes.radiusXs * 6 / 5;
    final onTap = widget.onTap;
    final row = Row(
      children: [
        // 一列是一顆按鈕，自己一個節點、名稱是這一列的字；右邊的「预览」是另外的按鈕，不包在裡面。
        Expanded(
          child: FocusTap(
            onTap: onTap,
            radius: radius,
            child: Semantics(
              container: true,
              button: true,
              enabled: onTap != null,
              expanded: onTap == null ? null : widget.expanded,
              child: NoSelectTap(
                onTap: onTap,
                child: Container(
                  constraints: BoxConstraints(minHeight: touch ? 36 : 27 * k),
                  padding: EdgeInsets.only(left: 8 * k),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(minWidth: 28 * k),
                        child: Text(
                          widget.verb,
                          maxLines: 1,
                          softWrap: false,
                          style: traceText(
                            context,
                            color: widget.verbColor ?? c.fg2,
                            weight: widget.strong ? FontWeight.w500 : FontWeight.w400,
                          ),
                        ),
                      ),
                      SizedBox(width: 10 * k),
                      Expanded(child: widget.content),
                      if (widget.result case final result?) ...[SizedBox(width: 10 * k), result],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: (UiScale.mobileOf(context) ? 56 : 76) * k),
          child: Padding(
            padding: EdgeInsets.only(right: 8 * k),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (widget.tools.isNotEmpty)
                  HoverReveal(
                    shown: _hover || touch,
                    child: Row(mainAxisSize: MainAxisSize.min, children: widget.tools),
                  ),
                if (widget.time case final time?) ...[SizedBox(width: 6 * k), time],
              ],
            ),
          ),
        ),
      ],
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _hover && !touch && (onTap != null || widget.tools.isNotEmpty) ? c.muted : null,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: row,
      ),
    );
  }
}

/// 從 [since] 起過了多久，每秒更新一次。不到一秒、或時間對不上（超過一天）時不寫。
class TraceElapsed extends StatefulWidget {
  const TraceElapsed({super.key, required this.since, required this.builder});

  final int since;
  final Widget Function(BuildContext context, String text) builder;

  @override
  State<TraceElapsed> createState() => _TraceElapsedState();
}

class _TraceElapsedState extends State<TraceElapsed> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spent = clock.now().millisecondsSinceEpoch - widget.since;
    if (spent < 1000 || spent >= 86400000) return const SizedBox.shrink();
    return widget.builder(context, duration(spent));
  }
}
