import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tap_code/logic/session_weave.dart';
import 'package:tap_code/logic/transcript.dart' show TranscriptEvent;
import 'package:tap_code/logic/yarn.dart';
import 'package:tap_code/ui/weave/thread_marks.dart';
import 'package:tap_code/ui/weave/thread_stage.dart';
import 'package:tap_code/ui/weave/yarn_strip.dart';

import 'composer_test.dart' show phone;
import 'conversation_test.dart' show Fixed, commandRound, conversation, view;
import 'login_test.dart' show wrap;

const _brand = 0xD97757, _idle = Color(0xFFD9D6CC), _amber = Color(0xFFB07A1E);

/// 側欄加對話的最小樣子：側欄 12 列，第 3 列選中。
class _Desk extends StatefulWidget {
  const _Desk({required this.registry, this.working = true, this.enabled = true});

  final ThreadRegistry registry;
  final bool working;
  final bool enabled;

  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> {
  final list = ScrollController(), chat = ScrollController();

  @override
  void dispose() {
    list.dispose();
    chat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 13, color: Color(0xFF333333));
    final dyes = WeaveDyes(dark: false, brand: _brand, small: true);
    final woven = weaveRibbon(
      const [Stitch(StitchKind.read, ms: 3000), Stitch(StitchKind.edit, ms: 22000), Stitch(StitchKind.run, ms: 12000)],
      dyes,
      maxWarps: 200,
    );
    Widget said(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Align(
        alignment: Alignment.centerRight,
        child: ThreadMark(
          part: ThreadPart.knot,
          child: SizedBox(height: 38, child: Text(text, style: style)),
        ),
      ),
    );
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 272,
            child: Padding(
              padding: const EdgeInsets.only(top: 60),
              child: ListView(
                controller: list,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (var i = 0; i < 12; i++)
                    SizedBox(
                      height: 80,
                      child: i == 2
                          ? ThreadMark(
                              part: ThreadPart.row,
                              registry: widget.registry,
                              child: Text('row $i', style: style),
                            )
                          : Text('row $i', style: style),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ThreadStage(
              dyes: dyes,
              idle: _idle,
              working: widget.working,
              sidebar: widget.registry,
              enabled: widget.enabled,
              child: Column(
                children: [
                  Expanded(
                    child: ThreadMark(
                      part: ThreadPart.chat,
                      child: ListView(
                        controller: chat,
                        padding: const EdgeInsets.fromLTRB(60 + 22, 26, 60, 20),
                        children: [
                          said('one two three'),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: YarnStrip(cells: woven.cells, signature: woven.signature, thread: 2.4),
                          ),
                          said('four five'),
                          const ThreadMark(
                            part: ThreadPart.ask,
                            data: _amber,
                            child: SizedBox(height: 40, child: Text('allow?', style: style)),
                          ),
                          const SizedBox(height: 900),
                        ],
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(60, 0, 60, 16),
                    child: ThreadMark(
                      part: ThreadPart.dock,
                      child: SizedBox(height: 96, width: double.infinity),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  Widget page(Widget desk, {bool shown = true, bool calm = false}) => Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(devicePixelRatio: 2, size: const Size(1100, 760), disableAnimations: calm),
      child: RepaintBoundary(
        child: Offstage(
          offstage: !shown,
          child: TickerMode(enabled: shown, child: desk),
        ),
      ),
    ),
  );

  void sized(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(2200, 1520);
    addTearDown(tester.view.reset);
  }

  ({int r, int g, int b}) pixel(ByteData data, double x, double y) {
    final at = ((y * 2).round() * 2200 + (x * 2).round()) * 4;
    return (r: data.getUint8(at), g: data.getUint8(at + 1), b: data.getUint8(at + 2));
  }

  // 對話欄左緣 332，線往右 6
  const x = 338.0;
  bool colored(ByteData data, double x, double y) => pixel(data, x, y).r - pixel(data, x, y).b > 50;
  bool drawn(ByteData data, double x, double y) => pixel(data, x, y).b < 235;

  testWidgets('工作中：線從選中的卡片走到對話，往下到輸入卡，中間沒有斷', (tester) async {
    sized(tester);
    final registry = ThreadRegistry();
    addTearDown(registry.dispose);
    await tester.pumpWidget(page(_Desk(registry: registry)));
    await tester.pumpAndSettle();
    final data = await _shot(tester, 'thread-working');
    for (var y = 40.0; y < 640; y += 25) {
      expect(colored(data, x, y), isTrue, reason: '高度 $y 沒有線');
    }
    // 第 3 列的中間：60 + 80 × 2.5
    for (var at = 266.0; at < 326; at += 6) {
      expect(colored(data, at, 260), isTrue, reason: '橫向 $at 沒有線');
    }
    expect(colored(data, x, 700), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('閒著：線退成接縫色；開始工作後變色，走完就停', (tester) async {
    sized(tester);
    final registry = ThreadRegistry();
    addTearDown(registry.dispose);
    await tester.pumpWidget(page(_Desk(registry: registry, working: false)));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    final idle = await _shot(tester, 'thread-idle');
    expect(drawn(idle, x, 300), isTrue);
    expect(colored(idle, x, 300), isFalse);
    await tester.pumpWidget(page(_Desk(registry: registry)));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(colored(await _shot(tester, null), x, 300), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('捲動時點跟著訊息走；選中的卡片捲出側欄後，不從那裡接線', (tester) async {
    sized(tester);
    final registry = ThreadRegistry();
    addTearDown(registry.dispose);
    await tester.pumpWidget(page(_Desk(registry: registry)));
    await tester.pumpAndSettle();
    final state = tester.state<_DeskState>(find.byType(_Desk));
    // 第一句的點：26 + 18 + 19，比線粗
    expect(colored(await _shot(tester, null), x + 2.4, 63), isTrue);
    state.chat.jumpTo(30);
    await tester.pump();
    final moved = await _shot(tester, null);
    expect(colored(moved, x + 2.4, 63), isFalse);
    expect(colored(moved, x + 2.4, 33), isTrue);
    state.list.jumpTo(260);
    await tester.pump();
    final gone = await _shot(tester, null);
    for (var y = 20.0; y < 260; y += 10) {
      expect(colored(gone, 300, y), isFalse);
    }
    expect(colored(gone, x, 300), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('關閉织线時不畫，也不多排任何一格；藏起來的會話一樣', (tester) async {
    sized(tester);
    final registry = ThreadRegistry();
    addTearDown(registry.dispose);
    await tester.pumpWidget(page(_Desk(registry: registry, enabled: false)));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(drawn(await _shot(tester, null), x, 300), isFalse);
    final inside = tester.element(find.text('one two three'));
    expect(ThreadScope.maybeOf(inside), isNull);
    expect(ThreadScope.dyesOf(inside), isNull);
    // 打開之後同一個元件還在，捲動的位置不變
    final state = tester.state<_DeskState>(find.byType(_Desk));
    state.chat.jumpTo(120);
    await tester.pumpWidget(page(_Desk(registry: registry, working: false)));
    await tester.pumpAndSettle();
    expect(tester.state<_DeskState>(find.byType(_Desk)), same(state));
    expect(state.chat.offset, 120);
    expect(ThreadScope.dyesOf(inside), isNotNull);
    await tester.pumpWidget(page(_Desk(registry: registry), shown: false));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('減少動態效果：顏色直接換，不多排任何一格', (tester) async {
    sized(tester);
    final registry = ThreadRegistry();
    addTearDown(registry.dispose);
    await tester.pumpWidget(page(_Desk(registry: registry, working: false), calm: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(_Desk(registry: registry), calm: true));
    await tester.pump();
    expect(colored(await _shot(tester, null), x, 300), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('織帶：第一次要這條帶子的畫面也等得到圖片，不必等下一次', (tester) async {
    final dyes = WeaveDyes(dark: false, brand: _brand, small: true);
    final woven = weaveRibbon([for (var i = 0; i < 3; i++) Stitch(StitchKind.agent, ms: 900 * i)], dyes, maxWarps: 90);
    await tester.runAsync(() async {
      final key = YarnCache.keyOf(woven.signature, 3);
      expect(YarnCache.peek(key), isNull);
      final both = Future.wait([YarnCache.weave(key, woven.cells, 3), YarnCache.weave(key, woven.cells, 3)]);
      final images = await both.timeout(const Duration(seconds: 20));
      expect(images, everyElement(isNotNull));
      for (final image in images) {
        image!.dispose();
      }
    });
  });

  testWidgets('對話：三步以上的一輪織成帶子，一兩步的不織；關閉织线時都沒有', (tester) async {
    await phone(tester);
    final registry = ThreadRegistry(), dyes = WeaveDyes(dark: false, brand: _brand, small: true);
    addTearDown(registry.dispose);
    Future<int> strips(List<TranscriptEvent> events, {bool on = true}) async {
      final chat = ThreadScope(registry: on ? registry : null, dyes: dyes, child: view(Fixed(events)));
      await tester.pumpWidget(wrap(KeyedSubtree(key: UniqueKey(), child: chat), Brightness.light));
      await tester.pumpAndSettle();
      return find.byType(YarnStrip).evaluate().length;
    }

    expect(await strips(commandRound()), 1);
    expect(await strips(commandRound(), on: false), 0);
    expect(await strips(conversation), 0);
    await tester.pumpWidget(const SizedBox());
  });
}

Future<ByteData> _shot(WidgetTester tester, String? name) async {
  final shots = Platform.environment['WEAVE_SHOTS'];
  final boundary = tester.renderObjectList<RenderRepaintBoundary>(find.byType(RepaintBoundary)).first;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    if (shots != null && name != null) {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
    return (await image.toByteData())!;
  }))!;
}
