import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gbz_chat/core/format.dart';
import 'package:gbz_chat/models/models.dart';

void main() {
  group('directId', () {
    test('is independent of argument order', () {
      expect(directId('bbb', 'aaa'), 'aaa_bbb');
      expect(directId('aaa', 'bbb'), 'aaa_bbb');
    });
  });

  group('initialsOf', () {
    test('uses at most two words', () {
      expect(initialsOf('Ghassan Bin Zia'), 'GB');
      expect(initialsOf('ghassan'), 'G');
      expect(initialsOf('   '), '?');
      expect(initialsOf(null), '?');
    });
  });

  group('usernameError', () {
    test('rejects invalid names', () {
      expect(usernameError('ab'), 'At least 3 characters');
      expect(usernameError('1abc'), 'Must start with a letter');
      expect(usernameError('ab-c'), 'Letters, numbers and underscores only');
      expect(usernameError('a' * 31), 'At most 30 characters');
    });

    test('accepts valid names', () {
      expect(usernameError('ghassan_zia'), isNull);
      expect(usernameError('ABC123'), isNull);
    });
  });

  group('formatDuration', () {
    test('picks the largest two units', () {
      expect(formatDuration(30 * 60000), '30m');
      expect(formatDuration(90 * 60000), '1h 30m');
      expect(formatDuration(26 * 3600000), '1d 2h');
    });
  });

  group('remainingCooldown', () {
    test('is zero after 30 days and positive before', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      expect(remainingCooldown(now - 31 * 86400000), 0);
      expect(remainingCooldown(now), greaterThan(0));
    });
  });

  group('Conv parsing', () {
    test('reads group fields and defaults', () {
      final conv = Conv.fromMap('g1', <String, dynamic>{
        'type': 'group',
        'name': 'Weekend',
        'members': <String>['a', 'b', 'c'],
        'admins': <String>['a'],
        'permissions': <String, dynamic>{'onlyAdminsSend': true},
        'unread': <String, dynamic>{'b': 3},
        'lastMessage': <String, dynamic>{'text': 'hi', 'senderId': 'a'},
        'lastMessageAt': Timestamp.fromMillisecondsSinceEpoch(500),
      });
      expect(conv.isGroup, isTrue);
      expect(conv.onlyAdminsSend, isTrue);
      expect(conv.hasLastMessage, isTrue);
      expect(conv.unreadFor('b'), 3);
      expect(conv.unreadFor('c'), 0);
      expect(conv.isAdmin('a'), isTrue);
      expect(conv.isAdmin('b'), isFalse);
      expect(conv.lastMessageAt, 500);
      expect(conv.members.length, 3);
    });

    test('survives an empty document', () {
      final conv = Conv.fromMap('d1', <String, dynamic>{});
      expect(conv.type, 'direct');
      expect(conv.hasLastMessage, isFalse);
      expect(conv.unreadFor('x'), 0);
      expect(conv.otherId('x'), 'x');
    });
  });

  group('Msg parsing', () {
    test('reads reply, reactions and edit flag', () {
      final msg = Msg.fromMap('m1', <String, dynamic>{
        'senderId': 'a',
        'text': 'hello',
        'createdAt': Timestamp.fromMillisecondsSinceEpoch(1000),
        'replyTo': <String, dynamic>{'id': 'm0', 'text': 'yo', 'senderId': 'b'},
        'reactions': <String, dynamic>{'b': '👍'},
        'editedAt': Timestamp.fromMillisecondsSinceEpoch(1500),
      });
      expect(msg.hasReply, isTrue);
      expect(msg.replyText, 'yo');
      expect(msg.edited, isTrue);
      expect(msg.createdAt, 1000);
      expect(msg.reactions['b'], '👍');
      expect(msg.pending, isFalse);
    });

    test('withLocalTime replaces an unknown server timestamp', () {
      final msg = Msg.fromMap('m2', <String, dynamic>{'text': 'pending'}, pending: true);
      expect(msg.createdAt, 0);
      expect(msg.withLocalTime(42).createdAt, 42);
      expect(msg.withLocalTime(42).pending, isTrue);
    });
  });

  group('Privacy', () {
    test('defaults to everything on', () {
      final p = Privacy.from(null);
      expect(p.showOnline, isTrue);
      expect(p.showLastSeen, isTrue);
      expect(p.readReceipts, isTrue);
      expect(p.showBio, isTrue);
      expect(p.notifyPreview, isTrue);
    });

    test('round-trips through a map', () {
      final p = Privacy.defaults.copyWith(readReceipts: false);
      final again = Privacy.from(p.toMap());
      expect(again.readReceipts, isFalse);
      expect(again.showOnline, isTrue);
    });
  });

  group('AppConfig', () {
    test('merges partial feature flags', () {
      final cfg = AppConfig.fromMap(<String, dynamic>{
        'appName': 'X',
        'features': <String, dynamic>{'groups': false},
      });
      expect(cfg.appName, 'X');
      expect(cfg.groups, isFalse);
      expect(cfg.statuses, isTrue);
      expect(cfg.registrations, isTrue);
      expect(cfg.pushRelay, isFalse);
    });

    test('falls back to defaults for a missing document', () {
      expect(AppConfig.fromMap(null).appName, 'GBZ Chat');
    });
  });

  group('shorten', () {
    test('never exceeds the limit', () {
      expect(shorten('abcdef', 3), 'abc');
      expect(shorten('ab', 3), 'ab');
    });
  });
}
