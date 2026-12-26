/// What the 3-dot menu puts on the board: a floating window ([tools]), a live
/// text ([dateAndTime]), a note or a picture.
enum MoreTool {
  calculator('Calculator', 'calculator'),
  timer('Timer', 'timer'),
  stopwatch('Stopwatch', 'stopwatch'),
  picker('Random name', 'picker'),
  dice('Dice', 'dice'),
  time('Time', 'clock'),
  date('Date', 'calendar'),
  day('Day', 'calendar'),
  note('Sticky note', 'note'),
  image('Insert image', 'image');

  const MoreTool(this.label, this.icon);

  final String label;
  final String icon;

  /// The menu's "Tools" list.
  static const tools = [calculator, timer, stopwatch, picker, dice];

  /// The menu's "Date & time" list.
  static const dateAndTime = [time, date, day];
}
