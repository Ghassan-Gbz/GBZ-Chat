import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/admin_service.dart';
import '../services/profile_service.dart';
import '../state/app_scope.dart';
import '../widgets/ui.dart';

/// Owner console. Reached by tapping the version line seven times in Settings,
/// but the gate that matters is /admins/{uid}: without that document every read
/// and write below is refused by the security rules.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool? _allowed;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    AdminService.isAdmin(_uid).then((bool ok) {
      if (mounted) setState(() => _allowed = ok);
    });
  }

  /// Re-runs the /admins/{uid} check, so the owner can grant themselves access
  /// in the console and come back without restarting the app.
  void _recheck() {
    setState(() => _allowed = null);
    AdminService.isAdmin(_uid).then((bool ok) {
      if (mounted) setState(() => _allowed = ok);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_allowed == null) return const Scaffold(body: Loader());
    if (_allowed == false) return _AccessDenied(uid: _uid, onRetry: _recheck);

    final appName = context.app.config.appName;
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '$appName · Owner console',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              Text(
                'Admins cannot read private messages.',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: cs.onSurface.withValues(alpha: .6)),
              ),
            ],
          ),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: <Widget>[
              Tab(text: 'Overview'),
              Tab(text: 'Users'),
              Tab(text: 'Reports'),
              Tab(text: 'App settings'),
              Tab(text: 'Audit log'),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            const _OverviewTab(),
            _UsersTab(adminId: _uid),
            _ReportsTab(adminId: _uid),
            _ConfigTab(adminId: _uid),
            _AuditTab(adminId: _uid),
          ],
        ),
      ),
    );
  }
}

/* ───────────────────────── overview ───────────────────────── */

class _OverviewTab extends StatefulWidget {
  const _OverviewTab();

  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
  late Future<Map<String, int>> _future = AdminService.stats();

  String _value(int v) => v < 0 ? '—' : '$v';

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, int>>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<Map<String, int>> snap) {
        if (!snap.hasData) {
          return snap.hasError
              ? ErrorCard(message: friendlyError(snap.error!), onRetry: () => setState(() => _future = AdminService.stats()))
              : const Loader();
        }
        final s = snap.data!;
        final cards = <List<String>>[
          <String>[_value(s['users'] ?? -1), 'Registered users'],
          <String>[_value(s['suspended'] ?? -1), 'Suspended'],
          <String>[_value(s['banned'] ?? -1), 'Banned'],
          <String>[_value(s['openReports'] ?? -1), 'Open reports'],
          <String>[_value(s['statuses'] ?? -1), 'Status posts (stored)'],
        ];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final c in cards)
                  SizedBox(width: 150, child: StatCard(value: c[0], label: c[1])),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Counts use Firestore aggregate queries (1 read per 1,000 documents). '
              'Message counts are intentionally not available to administrators.',
              style: TextStyle(fontSize: 11.5, height: 1.45, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .6)),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => _future = AdminService.stats()),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        );
      },
    );
  }
}

/* ───────────────────────── users ───────────────────────── */

class _UsersTab extends StatefulWidget {
  const _UsersTab({required this.adminId});

  final String adminId;

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  List<Profile>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _load() async {
    try {
      final q = _query.text.trim();
      final list = q.length >= 2
          ? await ProfileService.search(q, max: 25)
          : await AdminService.latestUsers();
      if (!mounted) return;
      setState(() => _list = list);
    } catch (e) {
      failToast(e);
      if (mounted) setState(() => _list = <Profile>[]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = _list;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        TextField(
          controller: _query,
          onChanged: _onQuery,
          decoration: const InputDecoration(
            hintText: 'Search by username prefix - empty shows newest 50',
            prefixIcon: Icon(Icons.search, size: 20),
          ),
        ),
        const SizedBox(height: 12),
        if (list == null)
          const Loader()
        else if (list.isEmpty)
          const EmptyState(icon: Icons.person_off_outlined, title: 'No users found')
        else
          for (final p in list)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: .35)),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: ProfileRow(
                      profile: p,
                      subtitle: '@${p.username} · joined ${p.createdAt > 0 ? dateShort(p.createdAt) : '—'}',
                      dense: true,
                    ),
                  ),
                  Pill(
                    text: p.status,
                    color: p.status == 'active'
                        ? const Color(0xFF34D399)
                        : p.status == 'banned'
                            ? cs.error
                            : const Color(0xFFD97706),
                  ),
                  IconButton(
                    tooltip: 'Manage',
                    icon: const Icon(Icons.gavel_outlined, size: 20),
                    onPressed: () => _manage(p),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Future<void> _manage(Profile p) => showGbzSheet<void>(
        context,
        title: 'Manage ${p.displayName}',
        builder: (BuildContext ctx) => _ManageBody(
          adminId: widget.adminId,
          profile: p,
          onDone: _load,
        ),
      );
}

class _ManageBody extends StatefulWidget {
  const _ManageBody({required this.adminId, required this.profile, required this.onDone});

  final String adminId;
  final Profile profile;
  final Future<void> Function() onDone;

  @override
  State<_ManageBody> createState() => _ManageBodyState();
}

class _ManageBodyState extends State<_ManageBody> {
  final TextEditingController _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _set(String status) async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await AdminService.setUserStatus(
        widget.adminId,
        widget.profile.id,
        status,
        status == 'active' ? '' : (_reason.text.trim().isEmpty ? 'Violation of terms' : _reason.text.trim()),
      );
      await widget.onDone();
      if (!mounted) return;
      navigator.pop();
      showToast('User $status');
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ProfileRow(profile: p, subtitle: '@${p.username} · ${p.status}'),
        const SizedBox(height: 12),
        GbzField(
          controller: _reason,
          label: 'Reason (shown to the user)',
          maxLength: 200,
        ),
        Row(
          children: <Widget>[
            if (p.status != 'active')
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _set('active'),
                  child: const Text('Restore'),
                ),
              ),
            if (p.status != 'active' && p.status != 'suspended') const SizedBox(width: 8),
            if (p.status != 'suspended')
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _set('suspended'),
                  child: const Text('Suspend'),
                ),
              ),
            const SizedBox(width: 8),
            if (p.status != 'banned')
              Expanded(
                child: BusyButton(
                  label: 'Ban',
                  busy: _busy,
                  danger: true,
                  onPressed: () => _set('banned'),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Every action is written to the audit log. Admins cannot read the user\'s messages or e-mail.',
          style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .55)),
        ),
      ],
    );
  }
}

/* ───────────────────────── reports ───────────────────────── */

class _ReportsTab extends StatefulWidget {
  const _ReportsTab({required this.adminId});

  final String adminId;

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  bool _showAll = false;
  List<ReportDoc>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await AdminService.reports(all: _showAll);
      if (mounted) setState(() => _list = list);
    } catch (e) {
      failToast(e);
      if (mounted) setState(() => _list = <ReportDoc>[]);
    }
  }

  Future<void> _review(ReportDoc r, String status) async {
    try {
      await AdminService.reviewReport(widget.adminId, r.id, status, status);
      showToast('Report $status');
      await _load();
    } catch (e) {
      failToast(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = _list;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text(_showAll ? 'All reports' : 'Open reports')),
            TextButton(
              onPressed: () {
                setState(() => _showAll = !_showAll);
                _load();
              },
              child: Text(_showAll ? 'Show open only' : 'Show all'),
            ),
          ],
        ),
        if (list == null)
          const Loader()
        else if (list.isEmpty)
          const EmptyState(icon: Icons.flag_outlined, title: 'No reports')
        else
          for (final r in list)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: .35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        r.createdAt > 0 ? timeShort(r.createdAt) : '',
                        style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .55)),
                      ),
                      const Spacer(),
                      Pill(text: r.status, color: r.status == 'open' ? const Color(0xFFD97706) : const Color(0xFF34D399)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      const Text('Reported: ', style: TextStyle(fontSize: 13)),
                      Expanded(child: _NameText(uid: r.targetId)),
                    ],
                  ),
                  Row(
                    children: <Widget>[
                      const Text('By: ', style: TextStyle(fontSize: 13)),
                      Expanded(child: _NameText(uid: r.reporterId)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withValues(alpha: .4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(r.reason, style: const TextStyle(fontSize: 13)),
                  ),
                  if (r.status == 'open')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        children: <Widget>[
                          OutlinedButton(onPressed: () => _review(r, 'dismissed'), child: const Text('Dismiss')),
                          OutlinedButton(onPressed: () => _review(r, 'reviewed'), child: const Text('Reviewed')),
                          OutlinedButton(onPressed: () => _review(r, 'actioned'), child: const Text('Actioned')),
                        ],
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}

class _NameText extends StatefulWidget {
  const _NameText({required this.uid});

  final String uid;

  @override
  State<_NameText> createState() => _NameTextState();
}

class _NameTextState extends State<_NameText> {
  Profile? _profile;

  @override
  void initState() {
    super.initState();
    ProfileService.fetch(widget.uid).then((Profile? p) {
      if (mounted && p != null) setState(() => _profile = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    final label = p == null ? '${widget.uid.split('_').first}…' : '${p.displayName} (@${p.username})';
    return Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13));
  }
}

/* ───────────────────────── config ───────────────────────── */

class _ConfigTab extends StatefulWidget {
  const _ConfigTab({required this.adminId});

  final String adminId;

  @override
  State<_ConfigTab> createState() => _ConfigTabState();
}

class _ConfigTabState extends State<_ConfigTab> {
  AppConfig _cfg = AppConfig.defaults;
  final TextEditingController _name = TextEditingController();
  final TextEditingController _announcement = TextEditingController();
  bool _busy = false;
  bool _initialised = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _cfg = context.app.config;
    _name.text = _cfg.appName;
    _announcement.text = _cfg.announcement;
  }

  @override
  void dispose() {
    _name.dispose();
    _announcement.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final cfg = _cfg.copyWith(appName: _name.text.trim(), announcement: _announcement.text.trim());
      await AdminService.saveConfig(widget.adminId, cfg);
      if (mounted) {
        setState(() => _cfg = cfg);
        showToast('Settings saved');
      }
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        GbzField(controller: _name, label: 'App name', maxLength: 40),
        GbzField(controller: _announcement, label: 'Global announcement (optional)', maxLength: 200, maxLines: 2),
        SwitchListTile(
          value: _cfg.registrations,
          onChanged: (bool v) => setState(() => _cfg = _cfg.copyWith(registrations: v)),
          title: const Text('Allow new registrations'),
          subtitle: const Text('Client-side switch; closing registration in Firebase Auth is the hard lock.'),
        ),
        SwitchListTile(
          value: _cfg.groups,
          onChanged: (bool v) => setState(() => _cfg = _cfg.copyWith(groups: v)),
          title: const Text('Group chats'),
          subtitle: const Text('Hides the Groups tab for everyone.'),
        ),
        SwitchListTile(
          value: _cfg.statuses,
          onChanged: (bool v) => setState(() => _cfg = _cfg.copyWith(statuses: v)),
          title: const Text('Status / Updates'),
          subtitle: const Text('Hides the Updates tab for everyone.'),
        ),
        SwitchListTile(
          value: _cfg.pushRelay,
          onChanged: (bool v) => setState(() => _cfg = _cfg.copyWith(pushRelay: v)),
          title: const Text('Push relay queue'),
          subtitle: const Text('Enable only when your external relay is deployed.'),
        ),
        const SizedBox(height: 10),
        BusyButton(label: 'Save settings', busy: _busy, onPressed: _save),
        const SizedBox(height: 10),
        Text(
          'These flags are public and are read live by every signed-in client.',
          style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .55)),
        ),
      ],
    );
  }
}

/* ───────────────────────── audit ───────────────────────── */

class _AuditTab extends StatefulWidget {
  const _AuditTab({required this.adminId});

  final String adminId;

  @override
  State<_AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends State<_AuditTab> {
  late Future<List<AuditEntry>> _future = _load();

  Future<List<AuditEntry>> _load() async {
    AdminService.audit(widget.adminId, 'audit.view', 'admin_audit_logs').catchError((Object _) {});
    return AdminService.auditLogs();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FutureBuilder<List<AuditEntry>>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<List<AuditEntry>> snap) {
        if (!snap.hasData) return const Loader();
        final list = snap.data!;
        if (list.isEmpty) {
          return const EmptyState(icon: Icons.receipt_long_outlined, title: 'No audit entries yet');
        }
        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: list.length + 1,
          itemBuilder: (BuildContext context, int i) {
            if (i == list.length) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() => _future = _load()),
                  child: const Text('Refresh'),
                ),
              );
            }
            final entry = list[i];
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: .35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(child: Text(entry.action, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                      Text(
                        dateTimeOf(entry.createdAt),
                        style: TextStyle(fontSize: 11, color: cs.onSurface.withValues(alpha: .55)),
                      ),
                    ],
                  ),
                  Text(
                    'target: ${entry.target}${entry.detail.isEmpty ? '' : ' · ${entry.detail}'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .6)),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}


/// Shown instead of the console when /admins/{uid} does not exist. The headline
/// stays deliberately generic, but the owner needs their own uid and the exact
/// document to create, so the setup help is collapsed until it is tapped.
class _AccessDenied extends StatefulWidget {
  const _AccessDenied({required this.uid, required this.onRetry});

  final String uid;
  final VoidCallback onRetry;

  @override
  State<_AccessDenied> createState() => _AccessDeniedState();
}

class _AccessDeniedState extends State<_AccessDenied> {
  bool _help = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 12, height: 1.45, color: cs.onSurface.withValues(alpha: .7));
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: <Widget>[
          EmptyState(
            icon: Icons.lock_outline,
            title: 'Page not found',
            text: 'This area is only available to administrators.',
            action: TextButton.icon(
              onPressed: () => setState(() => _help = !_help),
              icon: Icon(_help ? Icons.expand_less : Icons.expand_more, size: 18),
              label: Text(_help ? 'Hide owner setup' : 'Owner setup'),
            ),
          ),
          if (_help) ...<Widget>[
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              color: cs.surfaceContainerHighest.withValues(alpha: .45),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text('Your user id', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: SelectableText(
                            widget.uid.isEmpty ? '(not signed in)' : widget.uid,
                            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy user id',
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: widget.uid.isEmpty
                              ? null
                              : () async {
                                  await Clipboard.setData(ClipboardData(text: widget.uid));
                                  showToast('User id copied');
                                },
                        ),
                      ],
                    ),
                    const Divider(height: 26),
                    const Text('Make yourself an owner', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(
                      '1. Open the Firebase console \u2192 Firestore Database.\n'
                      '2. Create a collection named "admins" (or add a document to the existing one).\n'
                      '3. Use your user id from above as the document id.\n'
                      '4. Add any field, for example  role = owner.\n'
                      '5. Publish the rules in firestore.rules, then tap Re-check.',
                      style: muted,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonalIcon(
                      onPressed: widget.onRetry,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Re-check access'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'The app can never create this document, and no other account can read it. '
                      'Deleting it revokes access immediately.',
                      style: TextStyle(fontSize: 11, height: 1.4, color: cs.onSurface.withValues(alpha: .5)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
