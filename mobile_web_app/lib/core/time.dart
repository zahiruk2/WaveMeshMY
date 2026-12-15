const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _mytOffset = Duration(hours: 8);

DateTime? tryParseUtc(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  return DateTime.tryParse(iso);
}

DateTime? toMyt(String? iso) {
  final parsed = tryParseUtc(iso);
  if (parsed == null) return null;
  return parsed.toUtc().add(_mytOffset);
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String toMytIso(DateTime utc) {
  final myt = utc.toUtc().add(_mytOffset);
  return '${myt.year}-${_twoDigits(myt.month)}-${_twoDigits(myt.day)}'
      'T${_twoDigits(myt.hour)}:${_twoDigits(myt.minute)}:'
      '${_twoDigits(myt.second)}+08:00';
}

String nowMytIso() => toMytIso(DateTime.now().toUtc());

String formatMyt(String? iso) {
  final myt = toMyt(iso);
  if (myt == null) return iso ?? '—';
  final hour = myt.hour % 12 == 0 ? 12 : myt.hour % 12;
  final period = myt.hour < 12 ? 'AM' : 'PM';
  return '${myt.day} ${_months[myt.month - 1]} ${myt.year}, '
      '$hour:${_twoDigits(myt.minute)} $period MYT';
}

String formatMytShort(String? iso) {
  final myt = toMyt(iso);
  if (myt == null) return iso ?? '—';
  final hour = myt.hour % 12 == 0 ? 12 : myt.hour % 12;
  final period = myt.hour < 12 ? 'am' : 'pm';
  return '${myt.day} ${_months[myt.month - 1]}, '
      '$hour:${_twoDigits(myt.minute)}$period';
}
