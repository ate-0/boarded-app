/// What the 3-dot menu shows of a tool. There is one list for each kind of thing
/// a tool does, so that none can be used as another (docs/HOW-IT-WORKS.md).
abstract interface class MenuTool implements Enum {
  String get label;

  /// Its picture in assets/icons.
  String get icon;
}

/// The menu's "Tools" list: each opens a floating window.
enum WindowTool implements MenuTool {
  calculator('Calculator', 'calculator'),
  timer('Timer', 'timer'),
  stopwatch('Stopwatch', 'stopwatch'),
  picker('Random name', 'picker'),
  dice('Dice', 'dice');

  const WindowTool(this.label, this.icon);

  @override
  final String label;
  @override
  final String icon;
}

/// What is put on the page: a live text ([dateAndTime]), a note or a picture.
enum PageTool implements MenuTool {
  time('Time', 'clock'),
  date('Date', 'calendar'),
  day('Day', 'calendar'),
  note('Sticky note', 'note'),
  image('Insert image', 'image');

  const PageTool(this.label, this.icon);

  @override
  final String label;
  @override
  final String icon;

  /// The menu's "Date & time" list.
  static const dateAndTime = [time, date, day];
}
