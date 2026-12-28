import 'package:fast_clean_generator/src/helpers/terminal_style.dart';
import 'package:test/test.dart';

void main() {
  group('TerminalStyle', () {
    test('wraps messages with expected ANSI codes and reset sequence', () {
      expect(
        TerminalStyle.success('ok'),
        equals('${TerminalStyle.green}ok${TerminalStyle.reset}'),
      );
      expect(
        TerminalStyle.error('fail'),
        equals('${TerminalStyle.red}fail${TerminalStyle.reset}'),
      );
      expect(
        TerminalStyle.info('note'),
        equals('${TerminalStyle.cyan}note${TerminalStyle.reset}'),
      );
      expect(
        TerminalStyle.warning('warn'),
        equals('${TerminalStyle.yellow}warn${TerminalStyle.reset}'),
      );
      expect(
        TerminalStyle.bold('title'),
        equals('${TerminalStyle.boldColor}title${TerminalStyle.reset}'),
      );
    });
  });
}
