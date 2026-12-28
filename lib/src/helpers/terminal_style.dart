/// ANSI escape-code helpers for styling CLI output.
class TerminalStyle {
  TerminalStyle._();

  /// Escape code that resets all terminal styles.
  static const String reset = '\x1B[0m';

  /// Escape code for bold text.
  static const String boldColor = '\x1B[1m';

  /// Escape code for red foreground text.
  static const String red = '\x1B[31m';

  /// Escape code for green foreground text.
  static const String green = '\x1B[32m';

  /// Escape code for yellow foreground text.
  static const String yellow = '\x1B[33m';

  /// Escape code for cyan foreground text.
  static const String cyan = '\x1B[36m';

  /// Wraps [msg] in green ANSI styling for success output.
  static String success(String msg) => '$green$msg$reset';

  /// Wraps [msg] in red ANSI styling for error output.
  static String error(String msg) => '$red$msg$reset';

  /// Wraps [msg] in cyan ANSI styling for informational output.
  static String info(String msg) => '$cyan$msg$reset';

  /// Wraps [msg] in yellow ANSI styling for warning output.
  static String warning(String msg) => '$yellow$msg$reset';

  /// Wraps [msg] in bold ANSI styling.
  static String bold(String msg) => '$boldColor$msg$reset';
}
