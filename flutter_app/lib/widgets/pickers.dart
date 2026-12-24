import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/profile_service.dart';
import 'ui.dart';

/// Pick people from your existing direct chats, or find anyone by @username.
/// Mirrors the web client's ContactPicker, including the "find and add" flow.
class MemberPicker extends StatefulWidget {
  const MemberPicker({
    super.key,
    required this.me,
    required this.selected,
    required this.onChanged,
    this.exclude = const <String>{},
    this.max = 100,
  });

  final String me;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final Set<String> exclude;
  final int max;

  @override
  State<MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends State<MemberPicker> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  List<Profile> _results = const <Profile>[];
  final Set<String> _extra = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    final q = v.replaceFirst('@', '').trim();
    if (q.length < 2) {
      setState(() {
        _results = const <Profile>[];
        _busy = false;
      });
      return;
    }
    setState(() => _busy = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final found = await ProfileService.search(v);
        if (!mounted) return;
        setState(() {
          _results = found
              .where((Profile p) => p.id != widget.me && !widget.exclude.contains(p.id))
              .toList(growable: false);
          _busy = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _results = const <Profile>[];
          _busy = false;
        });
      }
    });
  }

  void _toggle(String uid) {
    final next = Set<String>.from(widget.selected);
    if (next.contains(uid)) {
      next.remove(uid);
    } else {
      if (next.length >= widget.max) {
        showToast('You can pick up to ${widget.max} people', error: true);
        return;
      }
      next.add(uid);
    }
    _extra.add(uid);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _query,
          onChanged: _onQuery,
          decoration: InputDecoration(
            hintText: 'Find by @username',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _busy
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 8),
        if (_results.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4, left: 4),
            child: Text(
              'SEARCH RESULTS',
              style: TextStyle(fontSize: 11, letterSpacing: .6, fontWeight: FontWeight.w700, color: cs.onSurface.withValues(alpha: .5)),
            ),
          ),
          for (final p in _results)
            ProfileRow(
              profile: p,
              subtitle: '@${p.username} · tap to add',
              dense: true,
              onTap: () {
                _extra.add(p.id);
                _toggle(p.id);
                _query.clear();
                setState(() => _results = const <Profile>[]);
              },
              trailing: Icon(
                widget.selected.contains(p.id) ? Icons.check_circle : Icons.add_circle_outline,
                color: cs.primary,
                size: 22,
              ),
            ),
          const Divider(height: 18),
        ],
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: ChatService.conversations(widget.me),
          builder: (BuildContext context, AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snap) {
            final ids = <String>{..._extra, ...widget.selected};
            for (final doc in snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
              final conv = Conv.fromMap(doc.id, doc.data());
              if (conv.type == 'direct' && conv.members.length == 2) {
                ids.add(conv.members[0] == widget.me ? conv.members[1] : conv.members[0]);
              }
            }
            ids.remove(widget.me);
            ids.removeAll(widget.exclude);
            final list = ids.toList();
            if (snap.connectionState == ConnectionState.waiting && list.isEmpty) {
              return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator(minHeight: 2));
            }
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                child: Text(
                  'No contacts yet - search a username above.',
                  style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .6)),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4, left: 4),
                  child: Text(
                    'CONTACTS (${list.length})',
                    style: TextStyle(fontSize: 11, letterSpacing: .6, fontWeight: FontWeight.w700, color: cs.onSurface.withValues(alpha: .5)),
                  ),
                ),
                for (final id in list)
                  UserTile(
                    uid: id,
                    dense: true,
                    onTap: () => _toggle(id),
                    trailing: Icon(
                      widget.selected.contains(id) ? Icons.check_box : Icons.check_box_outline_blank,
                      color: widget.selected.contains(id) ? cs.primary : cs.onSurface.withValues(alpha: .4),
                      size: 22,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
