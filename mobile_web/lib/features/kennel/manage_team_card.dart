import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class ManageTeamCard extends StatefulWidget {
  final TitleQuestApi api;
  final String? kennelId;
  final String kennelName;

  const ManageTeamCard({
    super.key,
    required this.api,
    required this.kennelId,
    required this.kennelName,
  });

  @override
  State<ManageTeamCard> createState() => _ManageTeamCardState();
}

class _ManageTeamCardState extends State<ManageTeamCard> {
  List<JsonObj> _members = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void didUpdateWidget(covariant ManageTeamCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kennelId != widget.kennelId) {
      _loadMembers();
    }
  }

  Future<void> _loadMembers() async {
    final kId = widget.kennelId;
    if (kId == null || kId.isEmpty) {
      setState(() {
        _members = [];
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.api.fetchKennelMembers(kId);
      if (mounted) setState(() => _members = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openInviteDialog() {
    final kId = widget.kennelId;
    if (kId == null || kId.isEmpty) return;

    final emailCtrl = TextEditingController();
    String role = 'trainer';
    bool allDogsAccess = false;
    bool saving = false;
    String? dialogError;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Invite Team Member'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Add a trainer, handler, manager, or viewer to ${widget.kennelName}.',
                  style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Member Email',
                    hintText: 'trainer@example.com',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(
                    labelText: 'Role',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'manager', child: Text('Manager (Can edit & invite)')),
                    DropdownMenuItem(value: 'trainer', child: Text('Trainer (Log runs & track goals)')),
                    DropdownMenuItem(value: 'handler', child: Text('Handler (Ringside quick-log)')),
                    DropdownMenuItem(value: 'viewer', child: Text('Viewer (Read-only access)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => role = v);
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('All current & future dogs', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    allDogsAccess
                        ? 'Can access every dog in ${widget.kennelName}'
                        : 'Only dogs assigned to them individually',
                    style: const TextStyle(fontSize: 11),
                  ),
                  value: allDogsAccess,
                  onChanged: (v) => setDialogState(() => allDogsAccess = v),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 8),
                  Text(dialogError!, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      final email = emailCtrl.text.trim();
                      if (email.isEmpty) {
                        setDialogState(() => dialogError = 'Enter an email address.');
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      try {
                        await widget.api.addKennelMember(
                          kennelId: kId,
                          email: email,
                          role: role,
                          allDogsAccess: allDogsAccess,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadMembers();
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          dialogError = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              icon: saving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.person_add_alt_1, size: 16),
              label: const Text('Invite'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRemove(JsonObj m) async {
    final kId = widget.kennelId;
    if (kId == null) return;
    final userId = (m['user_id'] ?? '').toString();
    final name = (m['full_name'] ?? m['email'] ?? 'this member').toString();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $name?'),
        content: Text('They will lose access to ${widget.kennelName} immediately.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await widget.api.removeKennelMember(kennelId: kId, userId: userId);
      await _loadMembers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasKennel = widget.kennelId != null && widget.kennelId!.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Manage Team / Invite Member',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        hasKennel
                            ? '${widget.kennelName} • ${_members.length} member(s)'
                            : 'Select a specific kennel workspace to manage its team.',
                        style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
                if (hasKennel)
                  FilledButton.tonalIcon(
                    onPressed: _openInviteDialog,
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const Text('Invite'),
                  ),
              ],
            ),
            if (_loading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ] else if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
            ] else if (hasKennel && _members.isNotEmpty) ...[
              const Divider(height: 20),
              ..._members.map((m) {
                final name = (m['full_name'] ?? '').toString().trim();
                final email = (m['email'] ?? '').toString();
                final role = (m['role'] ?? 'viewer').toString().toUpperCase();
                final allDogs = m['all_dogs_access'] == true;
                final isOwner = role == 'OWNER';
                final display = name.isNotEmpty ? name : email;

                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: isOwner ? const Color(0xFFB45309) : const Color(0xFF1E3A8A),
                    child: Text(
                      display.isNotEmpty ? display[0].toUpperCase() : '?',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(display, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '$email • ${allDogs ? "All dogs" : "Assigned dogs only"}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: isOwner
                      ? Chip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Colors.amber.shade100,
                          label: const Text('OWNER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(role, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                            ),
                            IconButton(
                              tooltip: 'Remove member',
                              icon: const Icon(Icons.remove_circle_outline, size: 18, color: Colors.red),
                              onPressed: () => _confirmRemove(m),
                            ),
                          ],
                        ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}