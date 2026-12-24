import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/profile_service.dart';
import '../services/safety_service.dart';
import '../widgets/ui.dart';

/// Profile card with block / unblock and report - the mobile counterpart of the
/// web client's UserCard sheet.
Future<void> showUserCardSheet(
  BuildContext context,
  String uid, {
  required String me,
  String? conversationId,
}) =>
    showGbzSheet<void>(
      context,
      title: 'Profile',
      builder: (BuildContext _) => _UserCardBody(uid: uid, me: me, conversationId: conversationId),
    );

class _UserCardBody extends StatefulWidget {
  const _UserCardBody({required this.uid, required this.me, this.conversationId});

  final String uid;
  final String me;
  final String? conversationId;

  @override
  State<_UserCardBody> createState() => _UserCardBodyState();
}

class _UserCardBodyState extends State<_UserCardBody> {
  final TextEditingController _reason = TextEditingController();
  bool? _blocked;
  bool _reporting = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _checkBlocked();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _checkBlocked() async {
    final blocked = await SafetyService.isBlocked(widget.me, widget.uid);
    if (mounted) setState(() => _blocked = blocked);
  }

  Future<void> _toggleBlock() async {
    setState(() => _busy = true);
    try {
      if (_blocked == true) {
        await SafetyService.unblock(widget.me, widget.uid);
        if (mounted) {
          setState(() => _blocked = false);
          showToast('Unblocked');
        }
      } else {
        await SafetyService.block(widget.me, widget.uid);
        if (mounted) {
          setState(() => _blocked = true);
          showToast('Blocked - they can no longer message you');
        }
      }
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendReport() async {
    final reason = _reason.text.trim();
    if (reason.length < 3) return;
    setState(() => _busy = true);
    try {
      await SafetyService.report(
        me: widget.me,
        target: widget.uid,
        reason: reason,
        conversationId: widget.conversationId,
      );
      if (!mounted) return;
      showToast('Report sent to the administrators');
      Navigator.of(context).pop();
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ProfileService.watch(widget.uid),
      builder: (BuildContext context, AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snap) {
        final data = snap.data?.data();
        if (data == null) {
          return const Padding(padding: EdgeInsets.all(24), child: Loader());
        }
        final p = Profile.fromMap(widget.uid, data);
        final seen = lastSeenText(p);
        final isMe = widget.uid == widget.me;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Column(
                children: <Widget>[
                  Avatar(name: p.displayName, seed: p.id, size: 84, online: isOnline(p)),
                  const SizedBox(height: 10),
                  Text(
                    p.displayName.isEmpty ? '@${p.username}' : p.displayName,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  Text('@${p.username}', style: TextStyle(fontSize: 13, color: cs.primary)),
                  if (seen.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(seen, style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6))),
                    ),
                  if (p.bio.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(p.bio, textAlign: TextAlign.center),
                    ),
                  if (p.createdAt > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Joined ${dateLong(p.createdAt)}',
                        style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .55)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (!isMe && !_reporting)
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _toggleBlock,
                      icon: Icon(_blocked == true ? Icons.lock_open : Icons.block, size: 18),
                      label: Text(_blocked == true ? 'Unblock' : 'Block'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _reporting = true),
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: const Text('Report'),
                    ),
                  ),
                ],
              ),
            if (_reporting)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  GbzField(
                    controller: _reason,
                    label: 'What happened?',
                    hint: 'Spam, harassment, impersonation…',
                    maxLength: 500,
                    maxLines: 3,
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(() => _reporting = false),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BusyButton(
                          label: 'Send report',
                          busy: _busy,
                          onPressed: _reason.text.trim().length < 3 ? null : _sendReport,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Reports go to the app administrators. The person is not told who reported them.',
                    style: TextStyle(fontSize: 11, color: cs.onSurface.withValues(alpha: .55)),
                  ),
                ],
              ),
            if (isMe)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'This is your own profile.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6)),
                ),
              ),
          ],
        );
      },
    );
  }
}
