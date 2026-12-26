import 'package:material_ui/material_ui.dart';

import '../platform.dart';
import '../look/look.dart';
import '../widgets/controls.dart';
import '../widgets/pages_popup.dart';

/// [text] as a page number from 1 to [count], or null. Western digits and both
/// kinds of Arabic-Indic digits (٣ and ۳) are read.
int? parsePageNumber(String text, int count) {
  final digits = text.trim();
  if (digits.isEmpty) return null;
  var n = 0;
  for (final c in digits.runes) {
    final int d;
    if (c >= 0x30 && c <= 0x39) {
      d = c - 0x30;
    } else if (c >= 0x660 && c <= 0x669) {
      d = c - 0x660;
    } else if (c >= 0x6F0 && c <= 0x6F9) {
      d = c - 0x6F0;
    } else {
      return null;
    }
    n = n * 10 + d;
    if (n > count) return null;
  }
  return n >= 1 ? n : null;
}

/// `‹  3 / 12  ›` for a PDF, where the board has its next / new page
/// button: ‹ and › go to the page before and after; tapping the number opens
/// all the pages, with "Go to page".
class PdfPageButton extends StatelessWidget {
  const PdfPageButton({
    super.key,
    required this.page,
    required this.count,
    required this.shape,
    required this.picture,
    required this.onGoTo,
  });

  /// The page shown, from 1.
  final int page;
  final int count;

  /// Of the small pictures: see [PagesPopup].
  final double shape;
  final Widget Function(int index) picture;

  /// Called with the page to show, from 1.
  final ValueChanged<int> onGoTo;

  @override
  Widget build(BuildContext context) => PagePill(
    keys: const ('pdf-page-prev', 'pdf-page', 'pdf-page-next'),
    page: page,
    count: count,
    label: 'Page $page of $count. Show all pages',
    onPrevious: page > 1 ? () => onGoTo(page - 1) : null,
    onNext: page < count ? () => onGoTo(page + 1) : null,
    onNumber: () => _showPages(context),
  );

  Future<void> _showPages(BuildContext context) async {
    final chosen = await showDialog<int>(
      context: context,
      builder: (context) => PagesPopup(
        count: count,
        current: page - 1,
        shape: shape,
        picture: picture,
        onTap: (i) => Navigator.pop(context, i + 1),
        header: _GoToPage(count: count),
      ),
    );
    if (chosen != null) onGoTo(chosen);
  }
}

/// "Go to page [ ] of 12  Go": closes the popup with the page typed.
class _GoToPage extends StatefulWidget {
  const _GoToPage({required this.count});

  final int count;

  @override
  State<_GoToPage> createState() => _GoToPageState();
}

class _GoToPageState extends State<_GoToPage> {
  final TextEditingController _text = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go() {
    final page = parsePageNumber(_text.text, widget.count);
    if (page == null) {
      setState(() => _problem = 'Type a page from 1 to ${widget.count}');
    } else {
      Navigator.of(context).pop(page);
    }
  }

  @override
  Widget build(BuildContext context) {
    const words = TextStyle(fontSize: 15);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Go to page', style: words),
            SizedBox(
              width: 80,
              child: TextField(
                key: const ValueKey('pdf-goto-field'),
                controller: _text,
                // On a tablet the keyboard would cover the pictures.
                autofocus: isDesktop,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _go(),
                style: words.copyWith(fontSize: 18),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: context.colors.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(context.look.choice),
                  ),
                ),
              ),
            ),
            Text('of ${widget.count}', style: words),
            FilledButton(
              key: const ValueKey('pdf-goto-go'),
              onPressed: _go,
              child: const Text('Go'),
            ),
          ],
        ),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _problem!,
              style: TextStyle(color: context.colors.error, fontSize: 13),
            ),
          ),
      ],
    );
  }
}
