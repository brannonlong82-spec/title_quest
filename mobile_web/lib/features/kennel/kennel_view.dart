import '../social/social_hub_sheets.dart';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'puppy_buyer_crm_sheet.dart';

class ExpenseEntry {
  final String dogName;
  final String category;
  final String eventName;
  final double amount;
  final String dateLabel;

  ExpenseEntry({
    required this.dogName,
    required this.category,
    required this.eventName,
    required this.amount,
    required this.dateLabel,
  });
}

class SharedMember {
  final String name;
  final String email;
  final String dogName;
  final String role;

  SharedMember({
    required this.name,
    required this.email,
    required this.dogName,
    required this.role,
  });
}

class KennelView extends StatefulWidget {
  final TitleQuestApi api;
  final Map<String, dynamic> currentUser;
  final List<dynamic> dogs;
  final void Function({
    required String callName,
    required String registeredName,
    required String breed,
    required String sex,
    required String sport,
    required String targetCode,
    required String targetName,
    required String socialHandle,
  }) onAddDog;
  final SocialLinksModel? kennelSocials;
  final VoidCallback? onEditKennelSocials;
  final VoidCallback onSignOut;

  const KennelView({
    required this.api,
    super.key,
    required this.currentUser,
    required this.dogs,
    required this.onAddDog,
    this.kennelSocials,
    this.onEditKennelSocials,
    required this.onSignOut,
  });

  @override
  State<KennelView> createState() => _KennelViewState();
}

class _KennelViewState extends State<KennelView> {
  String _activeTier = 'gold';
  bool _useKennelSocialFallback = true;
  final String _kennelInstagram = '@L7Kennels';
  final String _kennelYoutube = 'youtube.com/@L7Kennels';
  String _expenseDogFilter = 'All Dogs';

  final List<SharedMember> _sharedMembers = [
    SharedMember(
      name: 'Stacy Pleta',
      email: 'stacy@example.com',
      dogName: 'Pippa',
      role: 'Co-Owner (Full Edit)',
    ),
    SharedMember(
      name: 'Jenica',
      email: 'jenica@example.com',
      dogName: 'Bowie',
      role: 'Handler (Ringside Log)',
    ),
  ];

  final List<ExpenseEntry> _expenses = [
    ExpenseEntry(
      dogName: 'Pippa',
      category: 'Entry Fee',
      eventName: 'Midwest Winter Classic (4 Days)',
      amount: 140.00,
      dateLabel: 'Dec 1, 2026',
    ),
    ExpenseEntry(
      dogName: 'Bowie',
      category: 'Entry Fee',
      eventName: 'Show-Me Indoor Agility',
      amount: 84.00,
      dateLabel: 'Nov 24, 2026',
    ),
    ExpenseEntry(
      dogName: 'Pippa',
      category: 'Travel & Lodging',
      eventName: 'Purina Farms Hotel & Fuel',
      amount: 315.50,
      dateLabel: 'Nov 15, 2026',
    ),
  ];

  int get _maxDogsAllowed {
    switch (_activeTier) {
      case 'free':
        return 1;
      case 'silver':
        return 3;
      default:
        return 999;
    }
  }

  void _openAddDogDialog() {
    if (widget.dogs.length >= _maxDogsAllowed) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${_activeTier.toUpperCase()} Tier Dog Limit Reached'),
          content: Text(
            _activeTier == 'free'
                ? 'The Free Starter tier supports 1 dog with unlimited goals & 2 OCR scans/month. Switch to Silver (up to 3 dogs) or Gold (unlimited dogs) below to add more dogs.'
                : 'The Silver tier supports up to 3 dogs. Switch to Gold (\$29.99/yr) for unlimited dogs, breeder rollups, and auto-fill AKC entry PDFs.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            FilledButton(
              onPressed: () {
                setState(() => _activeTier = 'gold');
                Navigator.pop(ctx);
                _openAddDogDialog();
              },
              child: const Text('Switch to Gold'),
            ),
          ],
        ),
      );
      return;
    }

    final callCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    final breedCtrl = TextEditingController(text: 'Australian Shepherd');
    final handleCtrl = TextEditingController(text: _kennelInstagram);
    String sex = 'F';
    String sport = 'conformation';
    String targetCode = 'CH';
    String targetName = 'Champion';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF065F46),
                  minimumSize: const Size(double.infinity, 46),
                ),
                onPressed: () {
                  final kName = (widget.currentUser['kennel_name'] ?? '').toString().isNotEmpty
                      ? widget.currentUser['kennel_name'].toString()
                      : 'Title Quest Kennels';
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    builder: (_) => PuppyBuyerCrmSheet(
                      api: widget.api,
                      kennelName: kName,
                    ),
                  );
                },
                icon: const Icon(Icons.cake_outlined),
                label: const Text('Puppy Buyers, Birthday & Holiday Cards'),
              ),
                const Text('Add New Dog to Roster', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: callCtrl, decoration: const InputDecoration(labelText: 'Call Name (e.g., Maverick)', border: OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: regCtrl, decoration: const InputDecoration(labelText: 'AKC Registered Name', border: OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(flex: 2, child: TextField(controller: breedCtrl, decoration: const InputDecoration(labelText: 'Breed', border: OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: sex,
                        decoration: const InputDecoration(labelText: 'Sex', border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'F', child: Text('Female')),
                          DropdownMenuItem(value: 'M', child: Text('Male')),
                        ],
                        onChanged: (v) => setSheetState(() => sex = v ?? 'F'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: sport,
                  decoration: const InputDecoration(labelText: 'Primary Sport & Initial Goal', border: OutlineInputBorder(), isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'conformation', child: Text('Conformation → Champion (CH)')),
                    DropdownMenuItem(value: 'agility', child: Text('Agility → Novice Agility (NA)')),
                    DropdownMenuItem(value: 'rally', child: Text('Rally → Rally Novice (RN)')),
                    DropdownMenuItem(value: 'obedience', child: Text('Obedience → Companion Dog (CD)')),
                  ],
                  onChanged: (v) {
                    setSheetState(() {
                      sport = v ?? 'conformation';
                      if (sport == 'conformation') {
                        targetCode = 'CH';
                        targetName = 'Champion';
                      } else if (sport == 'agility') {
                        targetCode = 'NA';
                        targetName = 'Novice Agility';
                      } else if (sport == 'rally') {
                        targetCode = 'RN';
                        targetName = 'Rally Novice';
                      } else {
                        targetCode = 'CD';
                        targetName = 'Companion Dog';
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                TextField(controller: handleCtrl, decoration: const InputDecoration(labelText: 'Dog Social Handle (optional)', border: OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.pets),
                    label: const Text('Save Dog & Build AKC Roadmap'),
                    onPressed: () {
                      if (callCtrl.text.trim().isEmpty) return;
                      widget.onAddDog(
                        callName: callCtrl.text.trim(),
                        registeredName: regCtrl.text.trim().isEmpty ? "${callCtrl.text.trim()} of L7" : regCtrl.text.trim(),
                        breed: breedCtrl.text.trim(),
                        sex: sex,
                        sport: sport,
                        targetCode: targetCode,
                        targetName: targetName,
                        socialHandle: handleCtrl.text.trim().isEmpty ? _kennelInstagram : handleCtrl.text.trim(),
                      );
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Added ${callCtrl.text.trim()} with pre-programmed $targetCode rules!')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAddExpenseDialog() {
    String selectedDog = widget.dogs.isNotEmpty ? widget.dogs.first.callName as String : 'Pippa';
    String category = 'Entry Fee';
    final eventCtrl = TextEditingController(text: 'Midwest Winter Classic');
    final amtCtrl = TextEditingController(text: '35.00');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Log Season Expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedDog,
                decoration: const InputDecoration(labelText: 'Dog', border: OutlineInputBorder(), isDense: true),
                items: widget.dogs
                    .map((d) => DropdownMenuItem(value: d.callName as String, child: Text(d.callName as String)))
                    .toList(),
                onChanged: (v) => setDialogState(() => selectedDog = v ?? selectedDog),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder(), isDense: true),
                items: const [
                  DropdownMenuItem(value: 'Entry Fee', child: Text('Entry Fee')),
                  DropdownMenuItem(value: 'Travel & Lodging', child: Text('Travel & Lodging')),
                  DropdownMenuItem(value: 'Handler / Training', child: Text('Handler / Training')),
                ],
                onChanged: (v) => setDialogState(() => category = v ?? category),
              ),
              const SizedBox(height: 10),
              TextField(controller: eventCtrl, decoration: const InputDecoration(labelText: 'Show / Note', border: OutlineInputBorder(), isDense: true)),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (\$)', border: OutlineInputBorder(), isDense: true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final parsed = double.tryParse(amtCtrl.text) ?? 0;
                setState(() {
                  _expenses.insert(
                    0,
                    ExpenseEntry(
                      dogName: selectedDog,
                      category: category,
                      eventName: eventCtrl.text,
                      amount: parsed,
                      dateLabel: 'Today',
                    ),
                  );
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

  void _openEntryPdfPreview(dynamic dog) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.picture_as_pdf, color: Colors.red),
            SizedBox(width: 8),
            Text('Auto-Filled AKC Entry Form', style: TextStyle(fontSize: 17)),
          ],
        ),
        content: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade400),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('OFFICIAL AMERICAN KENNEL CLUB ENTRY DATA', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
              const Divider(),
              const Text('Event: Midwest Winter Classic (Dec 11–14, 2026)', style: TextStyle(fontSize: 12)),
              Text('Registered Name: ${dog.registeredName}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              Text('Breed: ${dog.breed}  |  Sex: ${dog.sex}', style: const TextStyle(fontSize: 12)),
              Text('Sport / Class: ${dog.activeSport.toUpperCase()} — Target ${dog.targetCode}', style: const TextStyle(fontSize: 12)),
              Text('Owner / Handler: ${widget.currentUser['full_name'] ?? ''}', style: const TextStyle(fontSize: 12)),
              Text('Email: ${widget.currentUser['email'] ?? ''}', style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Generated AKC Entry PDF for ${dog.callName}!')),
              );
            },
            icon: const Icon(Icons.download),
            label: const Text('Export PDF'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredExpenses = _expenseDogFilter == 'All Dogs'
        ? _expenses
        : _expenses.where((e) => e.dogName == _expenseDogFilter).toList();
    final totalSpend = filteredExpenses.fold<double>(0, (sum, e) => sum + e.amount);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 24,
                      backgroundColor: Color(0xFF1E3A8A),
                      child: Icon(Icons.house_siding, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (widget.currentUser['kennel_name'] as String?)?.isNotEmpty == true
                                ? widget.currentUser['kennel_name'] as String
                                : (widget.currentUser['full_name'] as String? ?? 'My Kennel'),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '${widget.currentUser['email'] ?? ''} • ${widget.currentUser['akc_division'] ?? 'Division 4'}',
                            style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sign Out',
                      icon: const Icon(Icons.logout),
                      onPressed: widget.onSignOut,
                    ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  children: [
                    Chip(avatar: const Icon(Icons.camera_alt, size: 15), label: Text(_kennelInstagram, style: const TextStyle(fontSize: 12))),
                    const SizedBox(width: 8),
                    Chip(avatar: const Icon(Icons.play_circle_outline, size: 15), label: Text(_kennelYoutube, style: const TextStyle(fontSize: 12))),
                  ],
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use Kennel socials as fallback on Brag Cards', style: TextStyle(fontSize: 13)),
                  value: _useKennelSocialFallback,
                  onChanged: (v) => setState(() => _useKennelSocialFallback = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Kennel Roster (${widget.dogs.length} Dogs)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    FilledButton.icon(
                      onPressed: _openAddDogDialog,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Dog'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Breeder Litter Rollup: 2025 Starlight Litter • 4 Active Competitors • 18 Combined AKC Points/Legs',
                  style: TextStyle(fontSize: 12, color: Colors.teal, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('One-Tap Auto-Fill AKC Entry PDFs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text('Pre-populates official AKC entry fields from your stored dog & kennel records.', style: TextStyle(fontSize: 12, color: Colors.blueGrey)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.dogs.map((d) {
                    return ActionChip(
                      avatar: const Icon(Icons.picture_as_pdf, size: 16, color: Colors.red),
                      label: Text('${d.callName} Entry PDF'),
                      onPressed: () => _openEntryPdfPreview(d),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Co-Owners & Handlers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    TextButton.icon(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Invite link copied to clipboard!')),
                        );
                      },
                      icon: const Icon(Icons.link, size: 18),
                      label: const Text('Invite Link'),
                    ),
                  ],
                ),
                ..._sharedMembers.map((m) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(radius: 16, child: Text(m.name[0])),
                      title: Text('${m.name} (${m.dogName})', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(m.role),
                    )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Season Expenses: \$${totalSpend.toStringAsFixed(2)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    TextButton.icon(
                      onPressed: _openAddExpenseDialog,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Log Expense'),
                    ),
                  ],
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['All Dogs', ...widget.dogs.map((d) => d.callName as String)].map((name) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(name, style: const TextStyle(fontSize: 11)),
                          selected: _expenseDogFilter == name,
                          onSelected: (_) => setState(() => _expenseDogFilter = name),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 8),
                ...filteredExpenses.map((e) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${e.dogName} • ${e.eventName}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('${e.category} • ${e.dateLabel}'),
                      trailing: Text('\$${e.amount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Subscription Plan & Tier Preview',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: const Text(
                        '100% AD-FREE',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  r'• 30-Day Trial ($0): Up to 2 Dogs + 3 trial OCR scans' '\n'
                  r'• Basic ($9.99/yr): 1 Dog + 5 OCR scans/mo + unlimited photos' '\n'
                  r'• Silver ($4.99/mo or $49.99/yr): Up to 4 Dogs + Health/OFA Vault + Auto-Fill Entry PDFs + 20 scans/mo' '\n'
                  r'• Gold ($8.99/mo or $79.99/yr): Unlimited Dogs + Show Day Live + Breeder/Litter & Expense Suite',
                  style: TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'basic', label: Text('Basic (1 Dog)')),
                      ButtonSegment(value: 'silver', label: Text('Silver (4 Dogs)')),
                      ButtonSegment(value: 'gold', label: Text('Gold (∞)')),
                    ],
                    selected: {
                      (_activeTier == 'silver' || _activeTier == 'gold') ? _activeTier : 'basic'
                    },
                    onSelectionChanged: (s) => setState(() => _activeTier = s.first),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}