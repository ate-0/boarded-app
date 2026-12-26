import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart';

import 'geometry.dart';
import 'items.dart';
import 'page_content.dart';

typedef SelectionFrame = ({Rect box, double angle});

/// The items chosen with the select tool (by identity: items are immutable, so a
/// moved item is a new object and the selection follows it).
///
/// After the lasso cut lines or shapes, the cut stays a preview: the first change
/// to the selection (move, resize, duplicate, delete) records it together with
/// that change as one undo step, and letting go of the selection unchanged puts
/// the cut items back as they were.
class Selection extends ChangeNotifier {
  Set<BoardItem> _items = {};
  ({PageContent page, List<BoardItem> before, List<BoardItem> after})? _cut;

  Set<BoardItem> get items => Set.unmodifiable(_items);
  bool get isEmpty => _items.isEmpty;

  void set(Iterable<BoardItem> items) {
    _items = items.toSet();
    notifyListeners();
  }

  void clear() {
    if (_items.isNotEmpty) {
      _items = {};
      notifyListeners();
    }
    settleCut();
  }

  /// Chooses [chosen] after the lasso cut items on [page]; [before] is the page
  /// as it was before the cut.
  void setAfterCut(
    Iterable<BoardItem> chosen, {
    required PageContent page,
    required List<BoardItem> before,
  }) {
    settleCut();
    _cut = (page: page, before: before, after: page.items);
    set(chosen);
  }

  /// The page before a pending lasso cut, if [page] still shows that cut.
  List<BoardItem>? cutBefore(PageContent page) {
    final cut = _cut;
    return cut != null &&
            identical(cut.page, page) &&
            identical(cut.after, page.items)
        ? cut.before
        : null;
  }

  /// The pending cut has become part of a recorded change.
  void keepCut() => _cut = null;

  /// Puts back what a pending lasso cut split, if nothing changed since.
  void settleCut() {
    final cut = _cut;
    _cut = null;
    if (cut != null && identical(cut.page.items, cut.after)) {
      cut.page.preview(cut.before);
    }
  }

  /// Drops items that are no longer on the page (after undo, erasing...).
  void keepOnly(List<BoardItem> pageItems) {
    final present = Set<BoardItem>.identity()..addAll(pageItems);
    if (_items.every(present.contains)) return;
    _items = _items.where(present.contains).toSet();
    notifyListeners();
  }

  /// The frame around the selection, on the page: [box] turned by [angle]
  /// around its middle. One thing's frame is turned as it is; several things
  /// have an upright one around them all.
  SelectionFrame? get frame {
    if (_items.isEmpty) return null;
    if (_items.length == 1) {
      final item = _items.single, upright = item.frame;
      return (
        box: Rect.fromCenter(
          center: turnAround(upright.center, item.pivot, item.angle),
          width: upright.width,
          height: upright.height,
        ),
        angle: item.angle,
      );
    }
    final box = _items
        .map((i) => i.bounds)
        .reduce((a, b) => a.expandToInclude(b));
    return (box: box, angle: 0);
  }

  /// Removes the selection from [page] in one undo step.
  void deleteFrom(PageContent page) {
    if (_items.isEmpty) return;
    final current = page.items;
    final before = cutBefore(page) ?? current;
    keepCut();
    page
      ..preview([
        for (final i in current)
          if (!_items.contains(i)) i,
      ])
      ..commit(before);
    clear();
  }

  /// Copies the selection, [offset] away, and selects the copies (one undo step).
  void duplicateIn(PageContent page, Offset offset) {
    if (_items.isEmpty) return;
    final current = page.items;
    final before = cutBefore(page) ?? current;
    keepCut();
    final copies = [
      for (final i in current)
        if (_items.contains(i)) i.transformed(delta: offset),
    ];
    page
      ..preview([...current, ...copies])
      ..commit(before);
    set(copies);
  }
}
