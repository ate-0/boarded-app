import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../drawing/clock_text.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/items.dart';
import '../drawing/page_content.dart';
import '../drawing/selection.dart';
import '../drawing/zoom_pan.dart';
import '../more/insert_image.dart';
import '../tools/tool.dart';

// What the 3-dot menu puts on the page: each thing goes in the middle of what is
// on screen, on the side (the board, a PDF, a slide) touched last.

/// The side things are put on. Held on to while a picture is being chosen, so
/// it lands where it was asked for.
typedef PageSide = ({
  PageContent content,
  ZoomPan view,
  Selection selection,
  EditRequests edits,

  /// The size of that side on screen.
  Size area,

  /// Its paper is dark: black on it would not be seen.
  bool dark,
});

Offset _middle(PageSide side) =>
    side.view.toPage(side.area.center(Offset.zero));

void _addSelected(PageSide side, ToolController tools, BoardItem item) {
  side.content.add(item);
  tools.choose(Tool.select);
  side.selection.set([item]);
}

/// The time, date or day as text (below the ones already there), selected:
/// ready to move, resize and recolour.
void addClock(
  BuildContext context,
  PageSide side,
  ToolController tools,
  ClockKind kind,
) {
  var style = tools.textStyle.copyWith(size: 72 / side.view.scale);
  if (side.dark && style.color.computeLuminance() < 0.3) {
    style = style.copyWith(color: const Color(0xFFFFFFFF));
  }
  var item = TextItem(
    position: Offset.zero,
    text: clockText(context, kind),
    style: style,
    clock: kind,
  );
  item = item.transformed(delta: _middle(side) - item.bounds.center);
  bool taken(BoardItem i) =>
      i is TextItem && i.clock != null && i.bounds.overlaps(item.bounds);
  while (side.content.items.any(taken)) {
    item = item.transformed(delta: Offset(0, item.bounds.height));
  }
  _addSelected(side, tools, item);
}

/// A sticky note, ready to type in.
void addNote(PageSide side, ToolController tools) {
  final width = 220 / side.view.scale;
  final note = NoteItem(
    rect: Rect.fromCenter(center: _middle(side), width: width, height: width),
    text: '',
    color: tools.noteColor,
  );
  side.content.add(note);
  side.edits.edit(note);
}

/// A picture from the gallery or a file ([pick]), selected, so it can be moved
/// and resized straight away.
Future<void> insertImage(
  BuildContext context,
  PageSide side,
  ToolController tools,
  ImageLibrary images,
  Future<PickedImage?> Function() pick,
) async {
  try {
    final picked = await pick();
    if (picked == null || !context.mounted) return;
    final image = await boardImageFrom(picked);
    final size = await ImageLibrary.sizeOf(image.bytes);
    final id = await images.add(image.bytes, image.type);
    if (!context.mounted || size.isEmpty) return;
    final longest = math.max(size.width, size.height);
    final fit = math.min(side.area.width, side.area.height) * 0.6;
    // Big pictures fit 60% of the screen; small ones show at least 160 px.
    final shown =
        (longest > fit ? fit : math.max(longest, 160.0)) / side.view.scale;
    final k = shown / longest;
    _addSelected(
      side,
      tools,
      ImageItem(
        rect: Rect.fromCenter(
          center: _middle(side),
          width: size.width * k,
          height: size.height * k,
        ),
        imageId: id,
      ),
    );
  } catch (e) {
    debugPrint('Boarded: could not insert the picture ($e).');
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('That picture could not be opened.')),
      );
  }
}
