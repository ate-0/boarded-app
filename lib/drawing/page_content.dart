import 'package:flutter/foundation.dart';

import 'items.dart';

typedef PageMoment = ({
  int steps,
  List<BoardItem> items,
  List<List<BoardItem>> undo,
  List<List<BoardItem>> redo,
});

/// What is drawn on one page, with its undo and redo history.
///
/// History stores whole item lists. Items are immutable and shared between
/// lists, so each step costs one list of references, not a copy of the drawing.
class PageContent extends ChangeNotifier {
  PageContent([List<BoardItem> items = const []])
    : _items = List.unmodifiable(items);

  static const int historyLimit = 100;

  List<BoardItem> _items;
  final List<List<BoardItem>> _undo = [];
  final List<List<BoardItem>> _redo = [];
  int _revision = 0;
  int _steps = 0;

  List<BoardItem> get items => _items;

  /// Changes whenever [items] changes; lets painters cache their work.
  int get revision => _revision;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void add(BoardItem item) {
    final before = _items;
    _set([..._items, item]);
    _record(before);
  }

  /// Removes everything on the page, as one undo step.
  void clear() {
    if (_items.isEmpty) return;
    final before = _items;
    _set(const []);
    _record(before);
  }

  /// Shows [items] while a gesture (an eraser drag) is still going: no history yet.
  void preview(List<BoardItem> items) {
    if (identical(items, _items)) return;
    _set(items);
  }

  /// Ends a gesture that started from [before]: one undo step, if anything changed.
  void commit(List<BoardItem> before) {
    if (identical(before, _items)) return;
    _record(before);
    notifyListeners();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_items);
    _set(_undo.removeLast());
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_items);
    _set(_redo.removeLast());
  }

  /// The page and its history as they are now, for [takeBack].
  PageMoment get moment =>
      (steps: _steps, items: _items, undo: [..._undo], redo: [..._redo]);

  /// Back to [moment], as if what was recorded since never happened (undo and
  /// redo know nothing of it). Nothing when no step was recorded since.
  void takeBack(PageMoment moment) {
    if (moment.steps == _steps) return;
    _undo
      ..clear()
      ..addAll(moment.undo);
    _redo
      ..clear()
      ..addAll(moment.redo);
    _set(moment.items);
  }

  void _set(List<BoardItem> items) {
    _items = List.unmodifiable(items);
    _revision++;
    notifyListeners();
  }

  void _record(List<BoardItem> before) {
    _steps++;
    _undo.add(before);
    if (_undo.length > historyLimit) _undo.removeAt(0);
    _redo.clear();
  }
}
