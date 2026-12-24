import 'package:cloud_firestore/cloud_firestore.dart';

/// Small, total parsers. Firestore maps are untyped, so every read goes through
/// these helpers instead of `as` casts - a bad document can never crash a screen.
String asStr(dynamic v) => v is String ? v : (v == null ? '' : v.toString());

bool asBool(dynamic v) => v == true;

int asInt(dynamic v) => v is int ? v : (v is num ? v.toInt() : 0);

int asMs(dynamic v) {
  if (v is Timestamp) return v.millisecondsSinceEpoch;
  if (v is DateTime) return v.millisecondsSinceEpoch;
  if (v is num) return v.toInt();
  return 0;
}

Map<String, dynamic> asMap(dynamic v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.map((dynamic k, dynamic val) => MapEntry(k.toString(), val));
  return <String, dynamic>{};
}

List<String> asStrList(dynamic v) =>
    v is List ? v.map((dynamic e) => e.toString()).toList(growable: false) : const <String>[];

Map<String, int> asIntMap(dynamic v) {
  final out = <String, int>{};
  asMap(v).forEach((String k, dynamic val) => out[k] = asMs(val));
  return out;
}

Map<String, String> asStrMap(dynamic v) {
  final out = <String, String>{};
  asMap(v).forEach((String k, dynamic val) => out[k] = asStr(val));
  return out;
}

/* ───────────────────────── privacy ───────────────────────── */

class Privacy {
  const Privacy({
    this.showOnline = true,
    this.showLastSeen = true,
    this.readReceipts = true,
    this.showBio = true,
    this.notifyPreview = true,
  });

  final bool showOnline;
  final bool showLastSeen;
  final bool readReceipts;
  final bool showBio;
  final bool notifyPreview;

  static const Privacy defaults = Privacy();

  factory Privacy.from(dynamic v) {
    final m = asMap(v);
    return Privacy(
      showOnline: m.containsKey('showOnline') ? asBool(m['showOnline']) : true,
      showLastSeen: m.containsKey('showLastSeen') ? asBool(m['showLastSeen']) : true,
      readReceipts: m.containsKey('readReceipts') ? asBool(m['readReceipts']) : true,
      showBio: m.containsKey('showBio') ? asBool(m['showBio']) : true,
      notifyPreview: m.containsKey('notifyPreview') ? asBool(m['notifyPreview']) : true,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'showOnline': showOnline,
        'showLastSeen': showLastSeen,
        'readReceipts': readReceipts,
        'showBio': showBio,
        'notifyPreview': notifyPreview,
      };

  Privacy copyWith({
    bool? showOnline,
    bool? showLastSeen,
    bool? readReceipts,
    bool? showBio,
    bool? notifyPreview,
  }) =>
      Privacy(
        showOnline: showOnline ?? this.showOnline,
        showLastSeen: showLastSeen ?? this.showLastSeen,
        readReceipts: readReceipts ?? this.readReceipts,
        showBio: showBio ?? this.showBio,
        notifyPreview: notifyPreview ?? this.notifyPreview,
      );
}

/* ───────────────────────── profile ───────────────────────── */

class Profile {
  const Profile({
    required this.id,
    required this.username,
    required this.usernameLower,
    required this.displayName,
    required this.bio,
    required this.status,
    required this.statusReason,
    required this.privacy,
    this.online = false,
    this.createdAt = 0,
    this.usernameChangedAt = 0,
    this.onlineAt = 0,
    this.lastSeen = 0,
  });

  final String id;
  final String username;
  final String usernameLower;
  final String displayName;
  final String bio;
  final String status;
  final String statusReason;
  final Privacy privacy;
  final bool online;
  final int createdAt;
  final int usernameChangedAt;
  final int onlineAt;
  final int lastSeen;

  bool get isActive => status == 'active';

  factory Profile.fromMap(String id, Map<String, dynamic> d) => Profile(
        id: id,
        username: asStr(d['username']),
        usernameLower: asStr(d['usernameLower']).isEmpty
            ? asStr(d['username']).toLowerCase()
            : asStr(d['usernameLower']),
        displayName: asStr(d['displayName']).isEmpty ? asStr(d['username']) : asStr(d['displayName']),
        bio: asStr(d['bio']),
        status: asStr(d['status']).isEmpty ? 'active' : asStr(d['status']),
        statusReason: asStr(d['statusReason']),
        privacy: Privacy.from(d['privacy']),
        online: asBool(d['online']),
        createdAt: asMs(d['createdAt']),
        usernameChangedAt: asMs(d['usernameChangedAt']),
        onlineAt: asMs(d['onlineAt']),
        lastSeen: asMs(d['lastSeen']),
      );
}

/* ───────────────────────── conversation ───────────────────────── */

class Conv {
  const Conv({
    required this.id,
    required this.type,
    required this.members,
    this.admins = const <String>[],
    this.name = '',
    this.description = '',
    this.announcement = '',
    this.createdBy = '',
    this.isPublic = false,
    this.onlyAdminsSend = false,
    this.hasLastMessage = false,
    this.lastMessageText = '',
    this.lastMessageSenderId = '',
    this.lastMessageAt = 0,
    this.createdAt = 0,
    this.unread = const <String, int>{},
    this.typing = const <String, int>{},
    this.deliveredAt = const <String, int>{},
    this.readAt = const <String, int>{},
    this.pinnedBy = const <String>[],
    this.mutedBy = const <String>[],
    this.archivedBy = const <String>[],
  });

  final String id;
  final String type; // direct | group
  final List<String> members;
  final List<String> admins;
  final String name;
  final String description;
  final String announcement;
  final String createdBy;
  final bool isPublic;
  final bool onlyAdminsSend;
  final bool hasLastMessage;
  final String lastMessageText;
  final String lastMessageSenderId;
  final int lastMessageAt;
  final int createdAt;
  final Map<String, int> unread;
  final Map<String, int> typing;
  final Map<String, int> deliveredAt;
  final Map<String, int> readAt;
  final List<String> pinnedBy;
  final List<String> mutedBy;
  final List<String> archivedBy;

  bool get isGroup => type == 'group';

  factory Conv.fromMap(String id, Map<String, dynamic> d) {
    final last = d['lastMessage'];
    final lastMap = last == null ? <String, dynamic>{} : asMap(last);
    final perms = asMap(d['permissions']);
    return Conv(
      id: id,
      type: asStr(d['type']).isEmpty ? 'direct' : asStr(d['type']),
      members: asStrList(d['members']),
      admins: asStrList(d['admins']),
      name: asStr(d['name']),
      description: asStr(d['description']),
      announcement: asStr(d['announcement']),
      createdBy: asStr(d['createdBy']),
      isPublic: asBool(d['isPublic']),
      onlyAdminsSend: asBool(perms['onlyAdminsSend']),
      hasLastMessage: last != null,
      lastMessageText: asStr(lastMap['text']),
      lastMessageSenderId: asStr(lastMap['senderId']),
      lastMessageAt: asMs(d['lastMessageAt']),
      createdAt: asMs(d['createdAt']),
      unread: asIntMap(d['unread']),
      typing: asIntMap(d['typing']),
      deliveredAt: asIntMap(d['deliveredAt']),
      readAt: asIntMap(d['readAt']),
      pinnedBy: asStrList(d['pinnedBy']),
      mutedBy: asStrList(d['mutedBy']),
      archivedBy: asStrList(d['archivedBy']),
    );
  }

  String otherId(String me) {
    for (final m in members) {
      if (m != me) return m;
    }
    return me;
  }

  bool isMember(String uid) => members.contains(uid);
  bool isAdmin(String uid) => admins.contains(uid);
  int unreadFor(String uid) => unread[uid] ?? 0;
  bool pinnedFor(String uid) => pinnedBy.contains(uid);
  bool mutedFor(String uid) => mutedBy.contains(uid);
  bool archivedFor(String uid) => archivedBy.contains(uid);
}

/* ───────────────────────── message ───────────────────────── */

class Msg {
  const Msg({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.reactions = const <String, String>{},
    this.deletedFor = const <String>[],
    this.deletedForAll = false,
    this.edited = false,
    this.pending = false,
    this.replyId = '',
    this.replyText = '',
    this.replySenderId = '',
  });

  final String id;
  final String senderId;
  final String text;
  final int createdAt;
  final Map<String, String> reactions;
  final List<String> deletedFor;
  final bool deletedForAll;
  final bool edited;
  final bool pending;
  final String replyId;
  final String replyText;
  final String replySenderId;

  bool get hasReply => replyId.isNotEmpty;

  /// Used for messages that are still pending: the server timestamp is unknown,
  /// so the local send time keeps ordering and the clock label sensible.
  Msg withLocalTime(int ms, {bool? pending}) => Msg(
        id: id,
        senderId: senderId,
        text: text,
        createdAt: ms,
        reactions: reactions,
        deletedFor: deletedFor,
        deletedForAll: deletedForAll,
        edited: edited,
        pending: pending ?? this.pending,
        replyId: replyId,
        replyText: replyText,
        replySenderId: replySenderId,
      );

  factory Msg.fromMap(String id, Map<String, dynamic> d, {bool pending = false}) {
    final reply = asMap(d['replyTo']);
    return Msg(
      id: id,
      senderId: asStr(d['senderId']),
      text: asStr(d['text']),
      createdAt: asMs(d['createdAt']),
      reactions: asStrMap(d['reactions']),
      deletedFor: asStrList(d['deletedFor']),
      deletedForAll: asBool(d['deletedForAll']),
      edited: d['editedAt'] != null,
      pending: pending,
      replyId: asStr(reply['id']),
      replyText: asStr(reply['text']),
      replySenderId: asStr(reply['senderId']),
    );
  }
}

/* ───────────────────────── status ───────────────────────── */

class StatusPost {
  const StatusPost({
    required this.id,
    required this.authorId,
    required this.text,
    required this.color,
    required this.createdAt,
    required this.expiresAt,
    this.visibleTo = const <String>[],
    this.viewedBy = const <String>[],
  });

  final String id;
  final String authorId;
  final String text;
  final String color;
  final int createdAt;
  final int expiresAt;
  final List<String> visibleTo;
  final List<String> viewedBy;

  bool get expired => expiresAt > 0 && expiresAt < DateTime.now().millisecondsSinceEpoch;
  bool seenBy(String uid) => viewedBy.contains(uid);

  factory StatusPost.fromMap(String id, Map<String, dynamic> d) => StatusPost(
        id: id,
        authorId: asStr(d['authorId']),
        text: asStr(d['text']),
        color: asStr(d['color']).isEmpty ? '#7c5cff' : asStr(d['color']),
        createdAt: asMs(d['createdAt']),
        expiresAt: asMs(d['expiresAt']),
        visibleTo: asStrList(d['visibleTo']),
        viewedBy: asStrList(d['viewedBy']),
      );
}

/* ───────────────────────── app config ───────────────────────── */

class AppConfig {
  const AppConfig({
    this.appName = 'GBZ Chat',
    this.announcement = '',
    this.groups = true,
    this.statuses = true,
    this.registrations = true,
    this.pushRelay = false,
  });

  final String appName;
  final String announcement;
  final bool groups;
  final bool statuses;
  final bool registrations;
  final bool pushRelay;

  static const AppConfig defaults = AppConfig();

  factory AppConfig.fromMap(Map<String, dynamic>? d) {
    if (d == null) return defaults;
    final f = asMap(d['features']);
    return AppConfig(
      appName: asStr(d['appName']).isEmpty ? 'GBZ Chat' : asStr(d['appName']),
      announcement: asStr(d['announcement']),
      groups: f.containsKey('groups') ? asBool(f['groups']) : true,
      statuses: f.containsKey('statuses') ? asBool(f['statuses']) : true,
      registrations: f.containsKey('registrations') ? asBool(f['registrations']) : true,
      pushRelay: asBool(f['pushRelay']),
    );
  }

  AppConfig copyWith({
    String? appName,
    String? announcement,
    bool? groups,
    bool? statuses,
    bool? registrations,
    bool? pushRelay,
  }) =>
      AppConfig(
        appName: appName ?? this.appName,
        announcement: announcement ?? this.announcement,
        groups: groups ?? this.groups,
        statuses: statuses ?? this.statuses,
        registrations: registrations ?? this.registrations,
        pushRelay: pushRelay ?? this.pushRelay,
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'appName': appName,
        'announcement': announcement,
        'features': <String, dynamic>{
          'groups': groups,
          'statuses': statuses,
          'registrations': registrations,
          'pushRelay': pushRelay,
        },
      };

  /// Compact, human-readable summary used as the audit-log detail.
  String featuresLine() =>
      'groups=$groups, statuses=$statuses, registrations=$registrations, pushRelay=$pushRelay';
}

/* ───────────────────────── admin models ───────────────────────── */

class ReportDoc {
  const ReportDoc({
    required this.id,
    required this.reporterId,
    required this.targetId,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.resolution = '',
    this.reviewedBy = '',
  });

  final String id;
  final String reporterId;
  final String targetId;
  final String reason;
  final String status;
  final int createdAt;
  final String resolution;
  final String reviewedBy;

  factory ReportDoc.fromMap(String id, Map<String, dynamic> d) => ReportDoc(
        id: id,
        reporterId: asStr(d['reporterId']),
        targetId: asStr(d['targetId']),
        reason: asStr(d['reason']),
        status: asStr(d['status']).isEmpty ? 'open' : asStr(d['status']),
        createdAt: asMs(d['createdAt']),
        resolution: asStr(d['resolution']),
        reviewedBy: asStr(d['reviewedBy']),
      );
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.adminId,
    required this.action,
    required this.target,
    required this.detail,
    required this.createdAt,
  });

  final String id;
  final String adminId;
  final String action;
  final String target;
  final String detail;
  final int createdAt;

  factory AuditEntry.fromMap(String id, Map<String, dynamic> d) => AuditEntry(
        id: id,
        adminId: asStr(d['adminId']),
        action: asStr(d['action']),
        target: asStr(d['target']),
        detail: asStr(d['detail']),
        createdAt: asMs(d['createdAt']),
      );
}
