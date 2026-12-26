import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart' show Pdfrx, PdfrxEntryFunctions;

/// Puts pictures on the pages of a PDF, or of a new one, and saves it as
/// another file. All of PDFium's work happens on pdfrx's own thread, between
/// the pages it draws: PDFium does one thing at a time.
class PdfWriter {
  PdfWriter._(this._doc, this._scratch);

  /// Opens the PDF at [from] (null: a new one, without pages). [scratch] is an
  /// empty folder for what does not fit in memory.
  static Future<PdfWriter> open(String? from, {required Directory scratch}) =>
      _on(_open, (from: from)).then((doc) => PdfWriter._(doc, scratch));

  /// The document's address in PDFium.
  int _doc;
  final Directory _scratch;
  String? _part;
  int _pages = 0, _parts = 0;

  /// Bytes of pictures PDFium holds, not packed yet.
  int _held = 0;
  static const int _most = 128 << 20;

  /// Adds an empty page of [size] points at the end.
  Future<void> addPage(ui.Size size) =>
      _on(_addPage, (doc: _doc, at: _pages++, w: size.width, h: size.height));

  /// Draws [picture] over [part] (in fractions, as the page is seen) of page
  /// [page].
  Future<void> draw(
    int page,
    ui.Rect part,
    ui.Image picture, {
    bool seeThrough = true,
  }) async {
    final pixels = await picture.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    await _on(_draw, (
      doc: _doc,
      page: page,
      part: part,
      rgba: pixels!.buffer.asUint8List(),
      w: picture.width,
      h: picture.height,
      seeThrough: seeThrough,
    ));
    _held += pixels.lengthInBytes;
    if (_held < _most) return;
    // Packed on disk, and opened again from there.
    final old = _part, next = '${_scratch.path}/part${_parts++}.pdf';
    await save(next);
    await close();
    _doc = await _on(_open, (from: next as String?));
    _part = next;
    _held = 0;
    if (old != null) await File(old).delete();
  }

  Future<void> save(String to) => _on(_save, (doc: _doc, to: to));

  Future<void> close() async {
    final doc = _doc;
    _doc = 0;
    if (doc != 0) await _on(_close, (doc: doc));
  }
}

/// Runs [work] on the thread PDFium lives on.
Future<R> _on<M, R>(R Function(PDFium, M) work, M message) {
  final module = Pdfrx.pdfiumModulePath;
  return PdfrxEntryFunctions.instance.compute(_run<M, R>, (
    work: work,
    message: message,
    module: module,
  ));
}

PDFium? _engine;

R _run<M, R>(({R Function(PDFium, M) work, M message, String? module}) m) =>
    m.work(_engine ??= getPdfium(modulePath: m.module), m.message);

int _open(PDFium pdf, ({String? from}) m) {
  final doc = switch (m.from) {
    null => pdf.FPDF_CreateNewDocument(),
    final from => using(
      (arena) => pdf.FPDF_LoadDocument(
        from.toNativeUtf8(allocator: arena).cast(),
        nullptr,
      ),
    ),
  };
  if (doc == nullptr) {
    throw StateError('PDFium could not open it (${pdf.FPDF_GetLastError()})');
  }
  return doc.address;
}

void _addPage(PDFium pdf, ({int doc, int at, double w, double h}) m) {
  final page = pdf.FPDFPage_New(
    FPDF_DOCUMENT.fromAddress(m.doc),
    m.at,
    m.w,
    m.h,
  );
  if (page == nullptr) throw StateError('no new page');
  pdf.FPDF_ClosePage(page);
}

void _draw(
  PDFium pdf,
  ({
    int doc,
    int page,
    ui.Rect part,
    Uint8List rgba,
    int w,
    int h,
    bool seeThrough,
  })
  m,
) {
  final doc = FPDF_DOCUMENT.fromAddress(m.doc);
  final page = pdf.FPDF_LoadPage(doc, m.page);
  if (page == nullptr) throw StateError('no page ${m.page + 1}');
  try {
    using((arena) {
      // PDFium wants blue first.
      final pixels = arena<Uint32>(m.w * m.h);
      final to = pixels.asTypedList(m.w * m.h);
      final from = Uint32List.sublistView(m.rgba);
      for (var i = 0; i < to.length; i++) {
        final p = from[i];
        to[i] = p & 0xFF00FF00 | p >> 16 & 0xFF | (p & 0xFF) << 16;
      }
      final bitmap = pdf.FPDFBitmap_CreateEx(
        m.w,
        m.h,
        m.seeThrough ? 4 : 3, // BGRA, BGRx
        pixels.cast(),
        m.w * 4,
      );
      final picture = pdf.FPDFPageObj_NewImageObj(doc);
      final set = pdf.FPDFImageObj_SetBitmap(nullptr, 0, picture, bitmap);
      pdf.FPDFBitmap_Destroy(bitmap);
      if (set == 0) throw StateError('no picture');

      // Where the corners are in the file: pages can be turned or cropped.
      const fine = 1 << 20;
      final x = arena<Double>(), y = arena<Double>();
      ui.Offset corner(ui.Offset p) {
        pdf.FPDF_DeviceToPage(
          page,
          0,
          0,
          fine,
          fine,
          0,
          (p.dx * fine).round(),
          (p.dy * fine).round(),
          x,
          y,
        );
        return ui.Offset(x.value, y.value);
      }

      final foot = corner(m.part.bottomLeft);
      final along = corner(m.part.bottomRight) - foot;
      final up = corner(m.part.topLeft) - foot;
      final matrix = arena<FS_MATRIX>();
      matrix.ref
        ..a = along.dx
        ..b = along.dy
        ..c = up.dx
        ..d = up.dy
        ..e = foot.dx
        ..f = foot.dy;
      pdf
        ..FPDFPageObj_SetMatrix(picture, matrix)
        ..FPDFPage_InsertObject(page, picture);
    });
    if (pdf.FPDFPage_GenerateContent(page) == 0) {
      throw StateError('page ${m.page + 1} could not be written');
    }
  } finally {
    pdf.FPDF_ClosePage(page);
  }
}

void _save(PDFium pdf, ({int doc, String to}) m) {
  final file = File(m.to).openSync(mode: FileMode.write);
  int block(Pointer<FPDF_FILEWRITE> _, Pointer<Void> data, int size) {
    file.writeFromSync(data.cast<Uint8>().asTypedList(size));
    return 1;
  }

  // A full disk throws in there: 0 tells PDFium to stop.
  final write =
      NativeCallable<
        Int Function(Pointer<FPDF_FILEWRITE>, Pointer<Void>, UnsignedLong)
      >.isolateLocal(block, exceptionalReturn: 0);
  try {
    final saved = using((arena) {
      final to = arena<FPDF_FILEWRITE>();
      to.ref
        ..version = 1
        ..WriteBlock = write.nativeFunction;
      const whole = 2; // FPDF_NO_INCREMENTAL
      return pdf.FPDF_SaveAsCopy(FPDF_DOCUMENT.fromAddress(m.doc), to, whole);
    });
    if (saved == 0) throw const FileSystemException('The PDF was not saved');
  } finally {
    write.close();
    file.closeSync();
  }
}

void _close(PDFium pdf, ({int doc}) m) =>
    pdf.FPDF_CloseDocument(FPDF_DOCUMENT.fromAddress(m.doc));
