import 'package:flutter/material.dart';
import 'manage_team_card.dart';
import 'package:flutter/services.dart';
import '../../core/api_client.dart';
import '../../core/widgets/k9_empty_state.dart';
import '../../models/dog_profile.dart';
import '../social/social_hub_sheets.dart';
import 'akc_entry_pdf_sheet.dart';
import 'puppy_buyer_crm_sheet.dart';

class KennelView extends StatefulWidget {
  final TitleQuestApi api;
  final JsonObj currentUser;
  final String currentTier;
  final List<DogProfile> dogs;
  final SocialLinksModel? kennelSocials;
  final VoidCallback? onEditKennelSocials;
  final VoidCallback? onOpenSubscription;
  final ValueChanged<JsonObj>? onUserUpdated;
  final VoidCallback? onQuickAddDog;
  final VoidCallback onSignOut;
  final String? activeKennelId;
  final String activeKennelName;

  const KennelView({
    super.key,
    required this.api,
    required this.currentUser,
    this.currentTier = 'free',
    required this.dogs,
    this.kennelSocials,
    this.onEditKennelSocials,
    this.onOpenSubscription,
    this.onUserUpdated,
    this.onQuickAddDog,
    required this.onSignOut,
    this.activeKennelId,
    this.activeKennelName = 'My Show Day',
  });

  @override
  State<KennelView> createState() => _KennelViewState();
}

class _KennelViewState extends State<KennelView> {
  static const List<String> _akcDivisions = [
    'Division 1 (CT, MA, ME, NH, NY, RI, VT)',
    'Division 2 (DE, NJ, PA)',
    'Division 3 (DC, MD, NC, TN, VA, WV)',
    'Division 4 (FL, GA, SC)',
    'Division 5 (IN, KY, MI, OH)',
    'Division 6 (CO, IA, IL, KS, MN, MO, NE, WI)',
    'Division 7 (AR, LA, NM, OK, TX)',
    'Division 8 (AK, ID, MT, ND, OR, SD, WA, WY)',
    'Division 9 (AZ, CA, HI, NV, UT)',
  ];

  bool _loading = true;
  List<JsonObj> _litters = [];
  List<JsonObj> _teamMembers = [];
  List<JsonObj> _expenses = [];
  String _expenseDogFilter = 'ALL';

  bool get _hasSilverOrHigher {
    final t = widget.currentTier.toLowerCase().trim();
    return t == 'silver' || t == 'gold' || t == 'beta' || t == 'lifetime_gold';
  }

  @override
  void initState() {
    super.initState();
    _loadKennelHubData();
  }

  Future<void> _loadKennelHubData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.fetchLitters().catchError((_) => <JsonObj>[]),
        widget.api.fetchKennelTeam().catchError((_) => <JsonObj>[]),
        widget.api.fetchKennelExpenses().catchError((_) => <JsonObj>[]),
      ]);
      if (mounted) {
        setState(() {
          _litters = results[0];
          _teamMembers = results[1];
          _expenses = results[2];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openEditKennelProfileDialog() {
    final fullNameCtrl = TextEditingController(text: (widget.currentUser['full_name'] ?? '').toString());
    final kennelCtrl = TextEditingController(text: (widget.currentUser['kennel_name'] ?? '').toString());
    final existingDiv = (widget.currentUser['akc_division'] ?? '').toString();
    String selectedDivision = _akcDivisions.contains(existingDiv)
        ? existingDiv
        : (existingDiv.isNotEmpty ? existingDiv : _akcDivisions[5]);
    final divisionChoices = <String>[
      if (existingDiv.isNotEmpty && !_akcDivisions.contains(existingDiv)) existingDiv,
      ..._akcDivisions,
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Edit Kennel & Handler Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: kennelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kennel Prefix / Name',
                    hintText: 'e.g., Oakridge Kennels',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: fullNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Owner / Handler Full Name',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedDivision,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Default AKC Conformation Division',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: divisionChoices
                      .map((d) => DropdownMenuItem(value: d, child: Text(d, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setModalState(() => selectedDivision = v ?? selectedDivision),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(ctx);
                try {
                  final res = await widget.api.updateKennelProfile(
                    fullName: fullNameCtrl.text.trim(),
                    kennelName: kennelCtrl.text.trim(),
                    akcDivision: selectedDivision,
                  );
                  final updatedUser = (res['user'] as Map?)?.cast<String, dynamic>();
                  if (updatedUser != null) {
                    widget.onUserUpdated?.call({...widget.currentUser, ...updatedUser});
                  }
                  messenger.showSnackBar(const SnackBar(content: Text('Kennel profile saved to Supabase!')));
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text('Could not save profile: $e')));
                }
              },
              child: const Text('Save Profile'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddLitterDialog() {
    final labelCtrl = TextEditingController();
    final sireCtrl = TextEditingController();
    final damCtrl = TextEditingController();
    final dateCtrl = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));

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
                  labelText: 'Litter Name (e.g., 2026 Spring Litter) *',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: sireCtrl,
                decoration: const InputDecoration(labelText: 'Sire Registered Name', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: damCtrl,
                decoration: const InputDecoration(labelText: 'Dam Registered Name', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(labelText: 'Whelped Date (YYYY-MM-DD)', border: OutlineInputBorder(), isDense: true),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (labelCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              await widget.api.createLitter({
                'litter_label': labelCtrl.text.trim(),
                'sire_name': sireCtrl.text.trim(),
                'dam_name': damCtrl.text.trim(),
                'whelped_date': dateCtrl.text.trim(),
              });
              await _loadKennelHubData();
            },
            child: const Text('Save Litter'),
          ),
        ],
      ),
    );
  }

  void _copyKennelBragSheet(String kennelTitle) {
    final buf = StringBuffer();
    buf.writeln('🏆 $kennelTitle — AKC SEASON ROLLUP');
    buf.writeln('========================================');
    for (final d in widget.dogs) {
      final unit = d.activeSport == 'conformation' ? 'Pts (${d.majorsEarned} Majors)' : 'Legs';
      buf.writeln('• ${d.callName} (${d.registeredName}) — Chasing ${d.targetCode}: ${d.earned}/${d.requiredCount} $unit across ${d.showsEntered} event(s)');
    }
    if (_litters.isNotEmpty) {
      buf.writeln('\nBREEDING & LITTER GROUPS (${_litters.length}):');
      for (final l in _litters) {
        final pups = (l['puppies'] as List?)?.length ?? 0;
        buf.writeln('• ${l['litter_label']} (${l['sire_name']} x ${l['dam_name']}) — $pups Puppy Home(s)');
      }
    }
    Clipboard.setData(ClipboardData(text: buf.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kennel Brag Sheet copied to clipboard!')),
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
                  decoration: const InputDecoration(labelText: 'Person Name *', border: OutlineInputBorder(), isDense: true),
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
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                String matchedDogId = '';
                for (final d in widget.dogs) {
                  if (d.callName == selectedDog) {
                    matchedDogId = d.id;
                    break;
                  }
                }
                await widget.api.addKennelTeamMember({
                  'name': nameCtrl.text.trim(),
                  'email': emailCtrl.text.trim(),
                  'role': selectedRole,
                  'dog_id': matchedDogId,
                  'dog_name': selectedDog,
                });
                await _loadKennelHubData();
              },
              child: const Text('Save Access'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddExpenseDialog() {
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final splitCtrl = TextEditingController(text: '100');
    final dateCtrl = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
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
                    DropdownMenuItem(value: 'Health & Vet', child: Text('Health & Vet')),
                  ],
                  onChanged: (v) => setDialogState(() => category = v ?? category),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: dogName,
                  decoration: const InputDecoration(labelText: 'Assigned Dog', border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem(value: 'General Kennel', child: Text('General Kennel')),
                    ...widget.dogs.map((d) => DropdownMenuItem(value: d.callName, child: Text(d.callName))),
                  ],
                  onChanged: (v) => setDialogState(() => dogName = v ?? dogName),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Event / Description',
                    hintText: 'e.g., Midwest Winter Classic 4-Day Cluster',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Total Amount (\$) *', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: splitCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'My Share %', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)', border: OutlineInputBorder(), isDense: true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) return;
                final split = (double.tryParse(splitCtrl.text.trim()) ?? 100.0).clamp(1.0, 100.0);
                Navigator.pop(ctx);
                String matchedDogId = '';
                for (final d in widget.dogs) {
                  if (d.callName == dogName) {
                    matchedDogId = d.id;
                    break;
                  }
                }
                await widget.api.addKennelExpense({
                  'category': category,
                  'dog_id': matchedDogId,
                  'dog_name': dogName,
                  'description': descCtrl.text.trim().isEmpty ? category : descCtrl.text.trim(),
                  'amount': amt,
                  'split_percent': split,
                  'expense_date': dateCtrl.text.trim(),
                });
                await _loadKennelHubData();
              },
              child: const Text('Save Expense'),
            ),
          ],
        ),
      ),
    );
  }

  void _openEntryPdfBuilder(DogProfile dog) {
    if (!_hasSilverOrHigher) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Auto-Fill AKC Entry Form PDFs'),
          content: const Text(
            'Printable & downloadable Official AKC Entry Form PDFs are included in Silver (\$49.99/yr) and Gold (\$79.99/yr) plans.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            if (widget.onOpenSubscription != null)
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onOpenSubscription!();
                },
                child: const Text('Upgrade Plan'),
              ),
          ],
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AkcEntryPdfSheet(
        dog: dog,
        currentUser: widget.currentUser,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fullName = (widget.currentUser['full_name'] ?? 'Handler Account').toString();
    final email = (widget.currentUser['email'] ?? '').toString();
    final kennelName = (widget.currentUser['kennel_name'] ?? '').toString();
    final akcDivision = (widget.currentUser['akc_division'] ?? '').toString();
    final tierLabel = widget.currentTier.toUpperCase();
    final displayTitle = kennelName.isNotEmpty ? kennelName : fullName;

    final filteredExpenses = _expenseDogFilter == 'ALL'
        ? _expenses
        : _expenses.where((e) => (e['dog_name'] ?? '').toString() == _expenseDogFilter).toList();

    final totalGrossSpend = filteredExpenses.fold<double>(
      0.0,
      (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0.0),
    );
    final totalMyShareSpend = filteredExpenses.fold<double>(
      0.0,
      (sum, e) {
        final amt = (e['amount'] as num?)?.toDouble() ?? 0.0;
        final pct = (e['split_percent'] as num?)?.toDouble() ?? 100.0;
        return sum + (amt * (pct / 100.0));
      },
    );

    final totalEarned = widget.dogs.fold<int>(0, (sum, d) => sum + d.earned);
    final totalShows = widget.dogs.fold<int>(0, (sum, d) => sum + d.showsEntered);
    final totalPuppiesPlaced = _litters.fold<int>(
      0,
      (sum, l) => sum + ((l['puppies'] as List?)?.length ?? 0),
    );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: RefreshIndicator(
          onRefresh: _loadKennelHubData,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              // 1. Owner & Kennel Identity + Plan Management Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 23,
                            backgroundColor: const Color(0xFF1E3A8A),
                            child: Text(
                              displayTitle.isNotEmpty ? displayTitle[0].toUpperCase() : 'K',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayTitle,
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  kennelName.isNotEmpty ? '$fullName • $email' : email,
                                  style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit Kennel Name & AKC Division',
                            icon: const Icon(Icons.edit_outlined, size: 19),
                            onPressed: _openEditKennelProfileDialog,
                          ),
                          ActionChip(
                            backgroundColor: Colors.amber.shade100,
                            avatar: const Icon(Icons.workspace_premium, size: 15, color: Color(0xFFB45309)),
                            label: Text(tierLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                            onPressed: widget.onOpenSubscription,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              akcDivision.isNotEmpty
                                  ? 'AKC Point Division: $akcDivision'
                                  : 'AKC Point Division: Tap Edit to select Division 1–9',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                          ),
                          if (widget.onQuickAddDog != null)
                            TextButton.icon(
                              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                              onPressed: widget.onQuickAddDog,
                              icon: const Icon(Icons.pets, size: 15),
                              label: const Text('Add Dog to Roster', style: TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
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
              ManageTeamCard(
                api: widget.api,
                kennelId: widget.activeKennelId,
                kennelName: widget.activeKennelName,
              ),
              // 2. Breeder & Litter Rollups (100% Synced with Supabase & PuppyBuyerCrmSheet)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text('Breeder & Litter Rollups', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          ),
                          if (widget.dogs.isNotEmpty)
                            TextButton.icon(
                              onPressed: () => _copyKennelBragSheet(displayTitle),
                              icon: const Icon(Icons.share_outlined, size: 15),
                              label: const Text('Brag Sheet'),
                            ),
                          TextButton.icon(
                            onPressed: _openAddLitterDialog,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Litter'),
                          ),
                        ],
                      ),
                      Text(
                        'Roster: ${widget.dogs.length} Dog(s) • $totalEarned Pts/Legs • $totalShows Entries • $totalPuppiesPlaced Puppy Home(s)',
                        style: const TextStyle(fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      else if (_litters.isEmpty)
                        const K9EmptyState(
                          compact: true,
                          type: K9EmptyIllustrationType.kennel,
                          title: 'No Litters Logged Yet',
                          subtitle: 'Track whelpings, puppy placements, and combined offspring AKC title progress.',
                        )
                      else
                        ..._litters.map((lit) {
                          final pups = (lit['puppies'] as List?)?.length ?? 0;
                          final sire = (lit['sire_name'] ?? '').toString();
                          final dam = (lit['dam_name'] ?? '').toString();
                          final whelped = (lit['whelped_date'] ?? '').toString();
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(
                              radius: 18,
                              backgroundColor: Color(0xFFEFF6FF),
                              child: Icon(Icons.pets, size: 18, color: Color(0xFF1E3A8A)),
                            ),
                            title: Text(
                              '${lit['litter_label'] ?? ''} ($pups Pup${pups == 1 ? "" : "s"})',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            subtitle: Text(
                              'Sire: ${sire.isNotEmpty ? sire : 'TBA'} • Dam: ${dam.isNotEmpty ? dam : 'TBA'}${whelped.isNotEmpty ? " • Whelped $whelped" : ""}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: IconButton(
                              tooltip: 'Delete Litter',
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () async {
                                await widget.api.deleteLitter(lit['id'].toString());
                                await _loadKennelHubData();
                              },
                            ),
                          );
                        }),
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
                                kennelName: displayTitle,
                                onChanged: _loadKennelHubData,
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

              // 3. Co-Owners, Handlers & Access Sharing (Persisted in Supabase)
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
                        const K9EmptyState(
                          compact: true,
                          type: K9EmptyIllustrationType.kennel,
                          title: 'No Co-Owners or Handlers Linked',
                          subtitle: 'Share ringside logging or full edit access with your co-owners, trainers, and agents.',
                        )
                      else
                        ..._teamMembers.map(
                          (m) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(child: Icon(Icons.person, size: 18)),
                            title: Text((m['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            subtitle: Text(
                              '${m['role'] ?? ''} • ${m['dog_name'] ?? 'All Roster Dogs'}${(m['email'] ?? '').toString().isNotEmpty ? " • ${m['email']}" : ""}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () async {
                                await widget.api.deleteKennelTeamMember(m['id'].toString());
                                await _loadKennelHubData();
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 4. Season Expense & Co-Owner Split Tracker (Persisted in Supabase)
              Card(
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
                                const Text('Season Expense & Split Tracker', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                Text(
                                  totalGrossSpend != totalMyShareSpend
                                      ? 'Total: \$${totalGrossSpend.toStringAsFixed(2)} • My Co-Own Share: \$${totalMyShareSpend.toStringAsFixed(2)}'
                                      : 'Season Total: \$${totalGrossSpend.toStringAsFixed(2)}'
                                        '${totalEarned > 0 && totalGrossSpend > 0 ? " (\$${(totalGrossSpend / totalEarned).toStringAsFixed(2)} / Pt or Leg)" : ""}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _openAddExpenseDialog,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Log Expense'),
                          ),
                        ],
                      ),
                      if (_expenses.isNotEmpty && widget.dogs.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('All', style: TextStyle(fontSize: 11)),
                              selected: _expenseDogFilter == 'ALL',
                              onSelected: (_) => setState(() => _expenseDogFilter = 'ALL'),
                            ),
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('General Kennel', style: TextStyle(fontSize: 11)),
                              selected: _expenseDogFilter == 'General Kennel',
                              onSelected: (_) => setState(() => _expenseDogFilter = 'General Kennel'),
                            ),
                            ...widget.dogs.map(
                              (d) => ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(d.callName, style: const TextStyle(fontSize: 11)),
                                selected: _expenseDogFilter == d.callName,
                                onSelected: (_) => setState(() => _expenseDogFilter = d.callName),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (filteredExpenses.isEmpty)
                        const K9EmptyState(
                          compact: true,
                          type: K9EmptyIllustrationType.kennel,
                          title: 'No Season Expenses Logged',
                          subtitle: 'Record entry fees, hotel stays, and handler travel with co-owner split percentages.',
                        )
                      else
                        ...filteredExpenses.map((e) {
                          final amt = (e['amount'] as num?)?.toDouble() ?? 0.0;
                          final split = (e['split_percent'] as num?)?.toDouble() ?? 100.0;
                          final dt = (e['expense_date'] ?? '').toString();
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: Text(
                              '${e['description'] ?? e['category']} (${e['dog_name'] ?? 'General Kennel'})',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${e['category']}${dt.isNotEmpty ? " • $dt" : ""}${split < 100 ? " • My Share ${split.toStringAsFixed(0)}% (\$${(amt * split / 100).toStringAsFixed(2)})" : ""}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '\$${amt.toStringAsFixed(2)}',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 17),
                                  onPressed: () async {
                                    await widget.api.deleteKennelExpense(e['id'].toString());
                                    await _loadKennelHubData();
                                  },
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 5. Real Printable & Downloadable AKC Entry Form PDF Vault
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text('Auto-Fill AKC Entry Form PDFs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          ),
                          if (!_hasSilverOrHigher)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: Colors.amber.shade50,
                              avatar: const Icon(Icons.lock_outline, size: 14, color: Color(0xFFB45309)),
                              label: const Text('SILVER / GOLD', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                            ),
                        ],
                      ),
                      const Text(
                        'Select a dog to customize class, club, and fee details and print or download an official-format AKC Entry PDF.',
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                      const SizedBox(height: 10),
                      if (widget.dogs.isEmpty)
                        const K9EmptyState(
                          compact: true,
                          type: K9EmptyIllustrationType.kennel,
                          title: 'No Dogs on Roster Yet',
                          subtitle: 'Add a dog on My Team to generate printable AKC entry PDFs.',
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.dogs
                              .map(
                                (d) => ActionChip(
                                  avatar: Icon(
                                    _hasSilverOrHigher ? Icons.picture_as_pdf : Icons.lock_outline,
                                    size: 16,
                                    color: const Color(0xFF1E3A8A),
                                  ),
                                  label: Text('${d.callName} — AKC Entry PDF'),
                                  onPressed: () => _openEntryPdfBuilder(d),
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
      ),
    );
  }
}