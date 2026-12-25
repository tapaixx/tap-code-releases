// 線要經過的位置：頁面把元件包在 [ThreadMark] 裡，畫線的人就知道它現在在哪裡。
//
// 頁面的捲動、收合、拖動都不必另外通知位置：畫的時候才問每個記號「你在哪」，永遠跟畫面同一格。記號只登記自己，不改變排版，
// 也不影響點按與讀屏。沒有 [ThreadScope] 時（關閉織線）記號什麼都不做。
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../logic/yarn.dart' show WeaveDyes;

/// 記號的種類。
enum ThreadPart {
  /// 側欄選中的那張卡片。
  row,

  /// 對話的範圍、你說的一句話、等你決定的事。
  chat,
  knot,
  ask,

  /// 輸入卡；會話結束時是接續的那張卡片。
  dock,
}

/// 一處的所有記號。
class ThreadRegistry extends ChangeNotifier {
  final Set<RenderThreadMark> _marks = {};
  bool _disposed = false;

  Iterable<RenderThreadMark> of(ThreadPart part) => _marks.where((m) => m.part == part && m.attached && m.hasSize);

  RenderThreadMark? one(ThreadPart part) => of(part).firstOrNull;

  void _add(RenderThreadMark mark) {
    if (_marks.add(mark)) changed();
  }

  void _remove(RenderThreadMark mark) {
    if (_marks.remove(mark)) changed();
  }

  /// 位置或內容可能變了：重畫。
  void changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 側欄與對話共用的那一處：外殼包住兩邊，側欄登記會話列，對話從選中的那一列把線接過來。
class ThreadHome extends StatefulWidget {
  const ThreadHome({super.key, required this.child});

  final Widget child;

  static ThreadRegistry? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ThreadHomeScope>()?.registry;

  @override
  State<ThreadHome> createState() => _ThreadHomeState();
}

class _ThreadHomeState extends State<ThreadHome> {
  final _registry = ThreadRegistry();

  @override
  void dispose() {
    _registry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ThreadHomeScope(registry: _registry, child: widget.child);
}

class _ThreadHomeScope extends InheritedWidget {
  const _ThreadHomeScope({required this.registry, required super.child});

  final ThreadRegistry registry;

  @override
  bool updateShouldNotify(_ThreadHomeScope old) => old.registry != registry;
}

class ThreadScope extends InheritedWidget {
  const ThreadScope({super.key, required this.registry, this.dyes, required super.child});

  /// null 是這裡不畫線（關閉织线、看的不是對話）。
  final ThreadRegistry? registry;

  /// 這個會話的染色：線與織帶用同一份。
  final WeaveDyes? dyes;

  static ThreadRegistry? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThreadScope>()?.registry;

  /// 這裡畫線時的染色；關閉织线時是 null，頁面照原本的樣子畫。
  static WeaveDyes? dyesOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ThreadScope>();
    return scope?.registry == null ? null : scope!.dyes;
  }

  @override
  bool updateShouldNotify(ThreadScope old) => old.registry != registry || old.dyes != dyes;
}

/// 把 [child] 的位置登記給畫線的人。[data] 是畫這一處需要的東西（顏色、狀態），內容相同時不重畫。
class ThreadMark extends SingleChildRenderObjectWidget {
  const ThreadMark({super.key, required this.part, this.data, this.registry, super.child});

  final ThreadPart part;
  final Object? data;

  /// 登記到哪裡；沒給時是所在的 [ThreadScope]。
  final ThreadRegistry? registry;

  @override
  RenderThreadMark createRenderObject(BuildContext context) =>
      RenderThreadMark(part: part, data: data, registry: registry ?? ThreadScope.maybeOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderThreadMark renderObject) {
    renderObject
      ..part = part
      ..data = data
      ..registry = registry ?? ThreadScope.maybeOf(context);
  }
}

class RenderThreadMark extends RenderProxyBox {
  RenderThreadMark({required this._part, this._data, this._registry});

  ThreadPart _part;
  ThreadPart get part => _part;
  set part(ThreadPart value) {
    if (value == _part) return;
    _part = value;
    _registry?.changed();
  }

  Object? _data;
  Object? get data => _data;
  set data(Object? value) {
    if (value == _data) return;
    _data = value;
    _registry?.changed();
  }

  ThreadRegistry? _registry;
  set registry(ThreadRegistry? value) {
    if (value == _registry) return;
    if (attached) _registry?._remove(this);
    _registry = value;
    if (attached) value?._add(this);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _registry?._add(this);
  }

  @override
  void detach() {
    _registry?._remove(this);
    super.detach();
  }

  /// 在 [target] 座標裡的範圍；沒有排進畫面（清單保留著但沒顯示、所在的頁面被蓋住）時是 null。
  Rect? within(RenderBox target) {
    if (!attached || !hasSize || !target.attached) return null;
    for (RenderObject? at = parent; at != null; at = at.parent) {
      if (at is RenderOffstage && at.offstage) return null;
    }
    final transform = getTransformTo(target);
    if (transform.determinant() == 0) return null;
    final rect = MatrixUtils.transformRect(transform, Offset.zero & size);
    return rect.isFinite ? rect : null;
  }
}

/// 每一格畫完之後核對一次位置：捲動有通知，內容增減、鍵盤升起、拖寬側欄沒有。不同才重畫，平常不多排任何一格。
mixin ThreadWatch<T extends StatefulWidget> on State<T> {
  int? _seen;

  /// 目前所有位置的摘要；null 是現在不必畫（關閉织线、還沒排版）。
  int? measure();

  /// 位置變了。
  void moved();

  /// 畫完時記下畫的是哪一份位置。
  void drawn(int signature) => _seen = signature;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  void _watch() => SchedulerBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    // 先記下再通知：同一份位置只通知一次，藏著沒有畫到的時候才不會一格接一格地排下去
    if (TickerMode.valuesOf(context).enabled) {
      if (measure() case final now? when now != _seen) {
        _seen = now;
        moved();
      }
    }
    _watch();
  }, debugLabel: 'ThreadWatch');
}
