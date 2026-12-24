import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/models.dart';

const List<String> kStatusColors = <String>[
  '#7c5cff',
  '#0ea5e9',
  '#10b981',
  '#f43f5e',
  '#d97706',
  '#334155',
];

const List<String> _weekdays = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> _months = <String>[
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
const List<String> _monthsLong = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const List<String> _weekdaysLong = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String two(int n) => n.toString().padLeft(2, '0');

String directId(String a, String b) {
  final l = <String>[a, b]..sort();
  return '${l[0]}_${l[1]}';
}

String initialsOf(String? name) {
  final parts = (name ?? '?').trim().split(RegExp(r'\s+'));
  final buf = StringBuffer();
  for (final p in parts.take(2)) {
    if (p.isNotEmpty) buf.write(p[0].toUpperCase());
  }
  final s = buf.toString();
  return s.isEmpty ? '?' : s;
}

int hueOf(String seed) {
  var h = 0;
  for (var i = 0; i < seed.length; i++) {
    h = (h * 31 + seed.codeUnitAt(i)) % 360;
  }
  return h;
}

DateTime _at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String clockOf(int ms) {
  if (ms <= 0) return '';
  final d = _at(ms);
  return '${two(d.hour)}:${two(d.minute)}';
}

String timeShort(int ms) {
  if (ms <= 0) return '';
  final d = _at(ms);
  final now = DateTime.now();
  if (_sameDay(d, now)) return clockOf(ms);
  final diff = now.difference(d).inMilliseconds / 86400000.0;
  if (diff < 7) return _weekdays[d.weekday - 1];
  return '${two(d.day)} ${_months[d.month - 1]}';
}

String dayLabelOf(int ms) {
  if (ms <= 0) return '';
  final d = _at(ms);
  final now = DateTime.now();
  if (_sameDay(d, now)) return 'Today';
  if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  return '${_weekdaysLong[d.weekday - 1]}, ${d.day} ${_monthsLong[d.month - 1]}';
}

String dateShort(int ms) {
  if (ms <= 0) return '';
  final d = _at(ms);
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String dateLong(int ms) {
  if (ms <= 0) return '';
  final d = _at(ms);
  return '${_monthsLong[d.month - 1]} ${d.year}';
}

String dateTimeOf(int ms) {
  if (ms <= 0) return '';
  return '${dateShort(ms)} ${clockOf(ms)}';
}

bool sameDayOf(int a, int b) {
  if (a <= 0 || b <= 0) return a <= 0 && b <= 0;
  return _sameDay(_at(a), _at(b));
}

bool isOnline(Profile? u) {
  if (u == null || !u.online) return false;
  return DateTime.now().millisecondsSinceEpoch - u.onlineAt < 5 * 60 * 1000;
}

String lastSeenText(Profile? u) {
  if (u == null) return '';
  if (isOnline(u)) return 'online';
  if (!u.privacy.showLastSeen || u.lastSeen <= 0) return '';
  return 'last seen ${timeShort(u.lastSeen).toLowerCase()}';
}

String convTitle(Conv c, String me, Profile? other) {
  if (c.isGroup) return c.name.isEmpty ? 'Group' : c.name;
  if (other != null) {
    return other.displayName.isEmpty ? '@${other.username}' : other.displayName;
  }
  return c.members.any((String m) => m != me) ? '…' : 'Chat';
}

int remainingCooldown(int usernameChangedAt) {
  final end = usernameChangedAt + 30 * 86400000;
  final left = end - DateTime.now().millisecondsSinceEpoch;
  return left > 0 ? left : 0;
}

String formatDuration(int msLeft) {
  final d = msLeft ~/ 86400000;
  final h = (msLeft % 86400000) ~/ 3600000;
  final m = (msLeft % 3600000) ~/ 60000;
  if (d > 0) return '${d}d ${h}h';
  if (h > 0) return '${h}h ${m}m';
  return '${m}m';
}

String? usernameError(String u) {
  if (u.length < 3) return 'At least 3 characters';
  if (u.length > 30) return 'At most 30 characters';
  if (!RegExp(r'^[A-Za-z]').hasMatch(u)) return 'Must start with a letter';
  if (!RegExp(r'^[A-Za-z0-9_]+$').hasMatch(u)) return 'Letters, numbers and underscores only';
  return null;
}

String shorten(String s, int max) => s.length <= max ? s : s.substring(0, max);

/// Turns any thrown object into a sentence a human can act on.
String friendlyError(Object e) {
  final code = e is FirebaseException ? e.code : '';
  const map = <String, String>{
    'auth/invalid-credential': 'Wrong e-mail or password.',
    'auth/wrong-password': 'Wrong password.',
    'auth/user-not-found': 'No account with that e-mail.',
    'auth/email-already-in-use': 'That e-mail is already registered.',
    'auth/weak-password': 'Password must be at least 6 characters.',
    'auth/invalid-email': 'That e-mail address looks invalid.',
    'auth/too-many-requests': 'Too many attempts. Please wait a moment and retry.',
    'auth/network-request-failed': 'Network error. Check your connection.',
    'auth/requires-recent-login': 'Please re-enter your password to continue.',
    'auth/operation-not-allowed': 'E-mail/password sign-in is not enabled in the Firebase console.',
    'permission-denied':
        'Not allowed by security rules. (Are firestore.rules published? Is your e-mail verified?)',
    'unavailable': 'You appear to be offline. Changes will sync when you reconnect.',
    'failed-precondition': 'This query needs a Firestore index or a different setup.',
    'resource-exhausted': 'Firebase free-plan quota reached for today. Try again later.',
    'not-found': 'That item no longer exists.',
    'deadline-exceeded': 'The request timed out. Check your connection.',
  };
  if (map.containsKey(code)) return map[code]!;
  if (e is FirebaseAuthException) {
    final m = e.message;
    return m == null || m.isEmpty ? e.code : m;
  }
  if (e is FirebaseException) {
    final m = e.message;
    if (m != null && m.isNotEmpty) return m;
  }
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring(11) : s;
}
