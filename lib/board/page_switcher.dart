import 'package:material_ui/material_ui.dart';

import '../widgets/controls.dart';
import 'board_document.dart';

/// Bottom right: previous / next page.
/// Before page 1 there is nothing (the button is dimmed); after the last page, next makes a new one.
class PageSwitcher extends StatelessWidget {
  const PageSwitcher({super.key, required this.document});

  final BoardDocument document;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: document,
    builder: (context, _) {
      final page = document.pageIndex + 1, count = document.pageCount;
      return PagePill(
        keys: const ('page-previous', 'page-number', 'page-next'),
        page: page,
        count: count,
        label: 'Page $page of $count',
        onPrevious: page > 1 ? document.previousPage : null,
        onNext: document.nextPage,
        nextTooltip: page == count ? 'New page' : 'Next page',
      );
    },
  );
}
