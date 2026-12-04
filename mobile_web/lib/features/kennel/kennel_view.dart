import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api_client.dart';
import '../../models/dog_profile.dart';
import '../social/social_hub_sheets.dart';
import 'puppy_buyer_crm_sheet.dart';

class KennelView extends StatefulWidget {
  final TitleQuestApi api;
  final JsonObj currentUser;
  final List<DogProfile> dogs;
  final SocialLinksModel? kennelSocials;
  final VoidCallback? onEditKennelSocials;
  final Future<void> Function({
    required String callName,
    required String registeredName,
    required String breed,
    required String sex,
    required String sport,
    required String targetCode,
    required String targetName,
    required String socialHandle,
  }) onAddDog;
  final VoidCallback onSignOut;

  const KennelView({
    super.key,
    required this.api,
    required this.currentUser,
    required this.dogs,
    this.kennelSocials,
    this.onEditKennelSocials,
    required this.onAddDog,
    required this.onSignOut,
  });

  @override
  State<KennelView> createState() => _KennelViewState();
}

class _KennelViewState extends State<KennelView> {
  // User-entered session state (starts empty — zero hardcoded mock records)
  final List<Map<String, String>> _litters = [];
  final List<Map<String, String>> _teamMembers = [];
  final List<Map<String, dynamic>> _expenses = [];

  void _openAddLitterDialog() {
    final labelCtrl = TextEditingController();
    final sireCtrl = TextEditingController();
    final damCtrl = TextEditingController();
    final dateCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Litter Group'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Litter Name (e.g., 2026 Spring Litter)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: sireCtrl,
                decoration: const InputDecoration(
                  labelText: 'Sire Registered Name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: damCtrl,
                decoration: const InputDecoration(
                  labelText: 'Dam Registered Name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(
                  labelText: 'Whelped Date (YYYY-MM-DD)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (labelCtrl.text.trim().isEmpty) return;
              setState(() {
                _litters.add({
                  'label': labelCtrl.text.trim(),
                  'sire': sireCtrl.text.trim(),
                  'dam': damCtrl.text.trim(),
                  'date': dateCtrl.text.trim(),
                });
              });
              Navigator.pop(ctx);
            },
            child: const Text('Save Litter'),
          ),
        ],
      ),
    );
  }

  void _openInviteMemberDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    String selectedRole = 'Co-Owner (Full Edit)';
    String selectedDog = widget.dogs.isNotEmpty ? widget.dogs.first.callName : 'All Roster Dogs';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Invite Co-Owner or Handler'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Person Name', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Access Role', border: OutlineInputBorder(), isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'Co-Owner (Full Edit)', child: Text('Co-Owner (Full Edit)')),
                    DropdownMenuItem(value: 'Handler / Trainer (Ringside Log)', child: Text('Handler / Trainer (Ringside Log)')),
                    DropdownMenuItem(value: 'Breeder / Fan (View Only)', child: Text('Breeder / Fan (View Only)')),
                  ],
                  onChanged: (v) => setDialogState(() => selectedRole = v ?? selectedRole),
                ),
                if (widget.dogs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedDog,
                    decoration: const InputDecoration(labelText: 'Assigned Dog', border: OutlineInputBorder(), isDense: true),
                    items: [
                      const DropdownMenuItem(value: 'All Roster Dogs', child: Text('All Roster Dogs')),
                      ...widget.dogs.map((d) => DropdownMenuItem(value: d.callName, child: Text(d.callName))),
                    ],
                    onChanged: (v) => setDialogState(() => selectedDog = v ?? selectedDog),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                setState(() {
                  _teamMembers.add({
                    'name': nameCtrl.text.trim(),
                    'email': emailCtrl.text.trim(),
                    'role': selectedRole,
                    'dog': selectedDog,
                  });
                });
                Navigator.pop(ctx);
              },
              child: const Text('Send Invite'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddExpenseDialog() {
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String category = 'Entry Fees';
    String dogName = widget.dogs.isNotEmpty ? widget.dogs.first.callName : 'General Kennel';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Log Show / Travel Expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder(), isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'Entry Fees', child: Text('Entry Fees')),
                    DropdownMenuItem(value: 'Travel & Lodging', child: Text('Travel & Lodging')),
                    DropdownMenuItem(value: 'Handler / Training', child: Text('Handler / Training')),
                  ],
                  onChanged: (v) => setDialogState(() => category = v ?? category),
                ),
                const SizedBox(height: 10),
                if (widget.dogs.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    initialValue: dogName,
                    decoration: const InputDecoration(labelText: 'Dog', border: OutlineInputBorder(), isDense: true),
                    items: [
                      const DropdownMenuItem(value: 'General Kennel', child: Text('General Kennel')),
                      ...widget.dogs.map((d) => DropdownMenuItem(value: d.callName, child: Text(d.callName))),
                    ],
                    onChanged: (v) => setDialogState(() => dogName = v ?? dogName),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description / Event Name', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount (\$)', border: OutlineInputBorder(), isDense: true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) return;
                setState(() {
                  _expenses.add({
                    'category': category,
                    'dog': dogName,
                    'desc': descCtrl.text.trim().isEmpty ? category : descCtrl.text.trim(),
                    'amount': amt,
                  });
                });
                Navigator.pop(ctx);
              },
              child: const Text('Save Expense'),
            ),
          ],
        ),
      ),
    );
  }

  void _openEntryPdfPreview(DogProfile dog) {
    final ownerName = (widget.currentUser['full_name'] ?? '').toString();
    final ownerEmail = (widget.currentUser['email'] ?? '').toString();
    final division = (widget.currentUser['akc_division'] ?? '').toString();

    final summary = '''
AKC OFFICIAL ENTRY SUMMARY
----------------------------------------
Dog Call Name:     ${dog.callName}
Registered Name:   ${dog.registeredName}
AKC Number:        ${dog.akcNumber.isNotEmpty ? dog.akcNumber : 'Not entered yet'}
Microchip:         ${dog.microchipNumber.isNotEmpty ? dog.microchipNumber : 'Not entered yet'}
Breed / Sex:       ${dog.breed} (${dog.sex})
Active Sport:      ${dog.activeSport.toUpperCase()}
Target Goal:       ${dog.targetCode} (${dog.targetName})
Owner / Handler:   $ownerName ($ownerEmail)
AKC Division:      $division
''';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${dog.callName} — AKC Entry Data'),
        content: SelectableText(
          summary,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: summary));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Entry details copied to clipboard!')),
              );
            },
            child: const Text('Copy Entry Info'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fullName = (widget.currentUser['full_name'] ?? 'Handler Account').toString();
    final email = (widget.currentUser['email'] ?? '').toString();
    final kennelName = (widget.currentUser['kennel_name'] ?? '').toString();
    final akcDivision = (widget.currentUser['akc_division'] ?? '').toString();
    final tier = (widget.currentUser['tier'] ?? 'free').toString().toUpperCase();

    final totalSpend = _expenses.fold<double>(0.0, (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0.0));
    final totalEarned = widget.dogs.fold<int>(0, (sum, d) => sum + d.earned);
    final totalShows = widget.dogs.fold<int>(0, (sum, d) => sum + d.showsEntered);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            // 1. Owner & Kennel Identity Card (100% driven by widget.currentUser)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: const Color(0xFF1E3A8A),
                          child: Text(
                            (kennelName.isNotEmpty ? kennelName : fullName)[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                kennelName.isNotEmpty ? kennelName : fullName,
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                kennelName.isNotEmpty ? '$fullName • $email' : email,
                                style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                              ),
                            ],
                          ),
                        ),
                        Chip(
                          backgroundColor: Colors.amber.shade100,
                          label: Text(tier, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                        ),
                      ],
                    ),
                    if (akcDivision.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'AKC Point Division: $akcDivision',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                    ],
                    const Divider(height: 22),
                    const Text(
                      'Owner & Trainer Social Media Feeds',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    SocialFeedRow(
                      links: widget.kennelSocials ?? SocialLinksModel(),
                      onEditTap: widget.onEditKennelSocials,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 2. Breeder & Litter Rollups (Dynamic from widget.dogs + user-added litters)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Breeder & Litter Rollups', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        TextButton.icon(
                          onPressed: _openAddLitterDialog,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add Litter'),
                        ),
                      ],
                    ),
                    Text(
                      'Active Roster: ${widget.dogs.length} Dog(s) • $totalEarned Total Pts/Legs • $totalShows Total Entries',
                      style: const TextStyle(fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    if (_litters.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Text(
                          'No litters recorded yet. Tap "+ Add Litter" to group offspring or manage puppy buyer updates.',
                          style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                        ),
                      )
                    else
                      ..._litters.map(
                        (lit) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.pets, color: Color(0xFF1E3A8A)),
                          title: Text(lit['label'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text(
                            'Sire: ${lit['sire']!.isNotEmpty ? lit['sire'] : 'TBA'} • Dam: ${lit['dam']!.isNotEmpty ? lit['dam'] : 'TBA'}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                            ),
                            builder: (_) => PuppyBuyerCrmSheet(
                              api: widget.api,
                              kennelName: kennelName.isNotEmpty ? kennelName : fullName,
                            ),
                          );
                        },
                        icon: const Icon(Icons.cake_outlined, size: 18),
                        label: const Text('Puppy Buyers, Birthday & Holiday Cards'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 3. Co-Owners, Handlers & Access Sharing (Starts empty until user invites someone)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Co-Owners & Handlers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        TextButton.icon(
                          onPressed: _openInviteMemberDialog,
                          icon: const Icon(Icons.person_add_alt_1, size: 16),
                          label: const Text('Invite'),
                        ),
                      ],
                    ),
                    if (_teamMembers.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Text(
                          'No co-owners or handlers added yet. Invite a co-owner, handler, or breeder to share specific dogs.',
                          style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                        ),
                      )
                    else
                      ..._teamMembers.map(
                        (m) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(child: Icon(Icons.person, size: 18)),
                          title: Text(m['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text('${m['role']} • ${m['dog']}', style: const TextStyle(fontSize: 12)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () => setState(() => _teamMembers.remove(m)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 4. Season Expense & Travel Tracker (Starts at $0.00 until user logs expenses)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Season Expense Tracker', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            Text(
                              'Season Total: \$${totalSpend.toStringAsFixed(2)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                            ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: _openAddExpenseDialog,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Log Expense'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_expenses.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Text(
                          'No expenses logged yet. Track entry fees, hotel stays, and handler fees per dog.',
                          style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                        ),
                      )
                    else
                      ..._expenses.map(
                        (e) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text('${e['desc']} (${e['dog']})', style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(e['category'].toString(), style: const TextStyle(fontSize: 11)),
                          trailing: Text(
                            '\$${((e['amount'] as num).toDouble()).toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 5. AKC Entry Paperwork Vault (Uses real dogs from widget.dogs)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('AKC Entry & Vital Records Vault', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    if (widget.dogs.isEmpty)
                      const Text(
                        'Add a dog on My Team to generate pre-filled AKC entry summaries.',
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: widget.dogs
                            .map(
                              (d) => ActionChip(
                                avatar: const Icon(Icons.description_outlined, size: 16),
                                label: Text('${d.callName} Entry Sheet'),
                                onPressed: () => _openEntryPdfPreview(d),
                              ),
                            )
                            .toList(),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 6. Sign Out
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: widget.onSignOut,
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}