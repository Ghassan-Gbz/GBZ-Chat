import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/group_service.dart';
import '../state/app_scope.dart';
import '../widgets/pickers.dart';
import '../widgets/ui.dart';

/// Group management: admins edit details and the announcement, approve join
/// requests, add or remove members and promote admins. Members can leave.
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.cid});

  final String cid;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _announcement = TextEditingController();
  bool _initialised = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _announcement.dispose();
    super.dispose();
  }

  void _syncFields(Conv conv) {
    if (_initialised) return;
    _initialised = true;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) return;
      setState(() {
        _name.text = conv.name;
        _description.text = conv.description;
        _announcement.text = conv.announcement;
      });
    });
  }

  Future<void> _save(Conv conv, Map<String, dynamic> data, String message) async {
    setState(() => _saving = true);
    try {
      await GroupService.update(conv.id, data);
      if (mounted) showToast(message);
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _leave(Conv conv, String me) async {
    final isAdmin = conv.isAdmin(me);
    if (isAdmin && conv.admins.length == 1 && conv.members.length > 1) {
      showToast('Promote another admin before leaving.', error: true);
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Leave group',
      message: 'You will stop receiving messages from ${conv.name.isEmpty ? 'this group' : conv.name}.',
      confirmLabel: 'Leave',
      danger: true,
    );
    if (!ok) return;
    try {
      if (isAdmin) {
        await GroupService.update(conv.id, <String, dynamic>{
          'members': conv.members.where((String m) => m != me).toList(),
          'admins': conv.admins.where((String a) => a != me).toList(),
        });
      } else {
        await GroupService.leave(conv.id, me);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      failToast(e);
    }
  }

  Future<void> _addMembers(Conv conv, String me) async {
    Set<String> picked = <String>{};
    await showGbzSheet<void>(
      context,
      title: 'Add members',
      builder: (BuildContext _) => StatefulBuilder(
        builder: (BuildContext ctx, void Function(VoidCallback) setSheetState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MemberPicker(
              me: me,
              selected: picked,
              exclude: conv.members.toSet(),
              max: 100 - conv.members.length,
              onChanged: (Set<String> s) => setSheetState(() => picked = s),
            ),
            const SizedBox(height: 16),
            BusyButton(
              label: 'Add ${picked.length} member${picked.length == 1 ? '' : 's'}',
              onPressed: picked.isEmpty
                  ? null
                  : () async {
                      try {
                        await GroupService.addMembers(conv.id, picked.toList());
                        if (ctx.mounted) Navigator.pop(ctx);
                        showToast('Members added');
                      } catch (e) {
                        failToast(e);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.app;
    final me = scope.uid;
    final cs = Theme.of(context).colorScheme;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ChatService.conversation(widget.cid),
      builder: (BuildContext context, AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snap) {
        if (!snap.hasData) return const Scaffold(body: Loader());
        final data = snap.data?.data();
        if (data == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Group info')),
            body: const EmptyState(icon: Icons.lock_outline, title: 'Group unavailable'),
          );
        }
        final conv = Conv.fromMap(widget.cid, data);
        _syncFields(conv);
        final isAdmin = conv.isAdmin(me);

        return Scaffold(
          appBar: AppBar(title: const Text('Group info')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: <Widget>[
              Center(
                child: Column(
                  children: <Widget>[
                    Avatar(name: conv.name, seed: conv.id, size: 84),
                    const SizedBox(height: 10),
                    Text(
                      conv.name.isEmpty ? 'Group' : conv.name,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${conv.members.length} members · ${conv.isPublic ? 'discoverable' : 'private'}',
                      style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .6)),
                    ),
                    if (conv.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(conv.description, textAlign: TextAlign.center),
                      ),
                    if (conv.createdAt > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Created ${dateShort(conv.createdAt)}',
                          style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .55)),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (conv.announcement.isNotEmpty && !isAdmin)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.primary.withValues(alpha: .25)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(Icons.campaign_outlined, size: 18, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(child: Text(conv.announcement, style: const TextStyle(fontSize: 13))),
                    ],
                  ),
                ),
              if (isAdmin) ...<Widget>[
                Section(
                  title: 'Admin settings',
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          GbzField(
                            controller: _name,
                            label: 'Group name',
                            maxLength: 60,
                            onChanged: (String _) => setState(() {}),
                          ),
                          GbzField(controller: _description, label: 'Description', maxLength: 300, maxLines: 2),
                          BusyButton(
                            label: 'Save details',
                            soft: true,
                            busy: _saving,
                            onPressed: _name.text.trim().isEmpty
                                ? null
                                : () => _save(
                                      conv,
                                      <String, dynamic>{
                                        'name': shorten(_name.text.trim(), 60),
                                        'description': shorten(_description.text.trim(), 300),
                                      },
                                      'Saved',
                                    ),
                          ),
                          const SizedBox(height: 18),
                          GbzField(
                            controller: _announcement,
                            label: 'Announcement (pinned in chat)',
                            maxLength: 400,
                            maxLines: 2,
                          ),
                          BusyButton(
                            label: 'Post announcement',
                            soft: true,
                            onPressed: () => _save(
                              conv,
                              <String, dynamic>{'announcement': _announcement.text.trim()},
                              'Announcement updated',
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      value: conv.onlyAdminsSend,
                      onChanged: (bool v) => _save(
                        conv,
                        <String, dynamic>{
                          'permissions': <String, dynamic>{'onlyAdminsSend': v},
                        },
                        v ? 'Only admins can send now' : 'Everyone can send now',
                      ),
                      title: const Text('Only admins can send'),
                      subtitle: const Text('Turns the group into an announcement channel.'),
                    ),
                    SwitchListTile(
                      value: conv.isPublic,
                      onChanged: (bool v) => _save(
                        conv,
                        <String, dynamic>{'isPublic': v},
                        v ? 'Group is discoverable' : 'Group is private',
                      ),
                      title: const Text('Discoverable'),
                      subtitle: const Text('Shows in Discover; people request to join.'),
                    ),
                  ],
                ),
                _JoinRequests(cid: conv.id, me: me),
              ],
              Section(
                title: 'Members (${conv.members.length}/100)',
                trailing: isAdmin && conv.members.length < 100
                    ? TextButton.icon(
                        onPressed: () => _addMembers(conv, me),
                        icon: const Icon(Icons.person_add_alt_1, size: 16),
                        label: const Text('Add'),
                      )
                    : null,
                children: <Widget>[
                  for (final uid in conv.members)
                    UserTile(
                      uid: uid,
                      subtitle: uid == conv.createdBy
                          ? 'Creator'
                          : conv.admins.contains(uid)
                              ? 'Admin'
                              : null,
                      trailing: isAdmin && uid != me && uid != conv.createdBy
                          ? PopupMenuButton<String>(
                              icon: const Icon(Icons.more_horiz, size: 18),
                              onSelected: (String v) async {
                                try {
                                  if (v == 'admin') {
                                    await GroupService.setAdmin(conv.id, uid, !conv.admins.contains(uid));
                                  } else if (v == 'remove') {
                                    final ok = await confirmDialog(
                                      context,
                                      title: 'Remove member',
                                      message: 'Remove this person from the group?',
                                      confirmLabel: 'Remove',
                                      danger: true,
                                    );
                                    if (!ok) return;
                                    await GroupService.removeMember(conv.id, uid);
                                  }
                                } catch (e) {
                                  failToast(e);
                                }
                              },
                              itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
                                PopupMenuItem<String>(
                                  value: 'admin',
                                  child: Text(conv.admins.contains(uid) ? 'Remove admin' : 'Make admin'),
                                ),
                                const PopupMenuItem<String>(value: 'remove', child: Text('Remove from group')),
                              ],
                            )
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              BusyButton(
                label: 'Leave group',
                icon: Icons.logout,
                danger: true,
                onPressed: () => _leave(conv, me),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _JoinRequests extends StatelessWidget {
  const _JoinRequests({required this.cid, required this.me});

  final String cid;
  final String me;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: GroupService.joinRequests(cid),
      builder: (BuildContext context, AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snap) {
        final ids = snap.data?.docs.map((QueryDocumentSnapshot<Map<String, dynamic>> d) => d.id).toList() ??
            const <String>[];
        if (ids.isEmpty) return const SizedBox.shrink();
        return Section(
          title: 'Join requests (${ids.length})',
          children: <Widget>[
            for (final uid in ids)
              UserTile(
                uid: uid,
                dense: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Approve',
                      icon: const Icon(Icons.check_circle_outline),
                      color: Theme.of(context).colorScheme.primary,
                      onPressed: () async {
                        try {
                          await GroupService.approveJoin(cid, uid);
                          showToast('Member added');
                        } catch (e) {
                          failToast(e);
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'Reject',
                      icon: const Icon(Icons.cancel_outlined),
                      color: Theme.of(context).colorScheme.error,
                      onPressed: () async {
                        try {
                          await GroupService.rejectJoin(cid, uid);
                        } catch (e) {
                          failToast(e);
                        }
                      },
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
