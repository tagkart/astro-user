/// Minutes wallet text. Always shown, also when empty: 0 -> "0 min".
///  0 -> "0 min", 45 -> "45 sec", 300 -> "5 min", 330 -> "5 min 30 sec"
String minutesText(int seconds) {
  if (seconds <= 0) return '0 min';
  if (seconds < 60) return '$seconds sec';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return s == 0 ? '$m min' : '$m min $s sec';
}
