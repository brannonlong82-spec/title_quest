import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import '../../core/widgets/k9_empty_state.dart';

class PuppyBuyerCrmSheet extends StatefulWidget {
  final TitleQuestApi api;
  final String kennelName;
  final VoidCallback? onChanged;

  const PuppyBuyerCrmSheet({
    super.key,
    required this.api,
    required this.kennelName,
    this.onChanged,
  });

  @override
  State<PuppyBuyerCrmSheet> createState() => _PuppyBuyerCrmSheetState();
}

class _PuppyBuyerCrmSheetState extends State<PuppyBuyerCrmSheet> {
  List<JsonObj> _litters = [];
  bool _loading = true;
  int _selectedLitterIdx = 0;

  @override
  void initState() {
    super.initState();
    _loadLitters();
  }

  Future<void> _loadLitters() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchLitters();
      if (mounted) {
        setState(() {
          _litters = list;
          if (_selectedLitterIdx >= _litters.length) _selectedLitterIdx = 0;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _daysUntilNextBirthday(String whelpedStr) {
    final whelped = DateTime.tryParse(whelpedStr);
    if (whelped == null) return 999;
    final now = DateTime.now();
    var nextBday = DateTime(now.year, whelped.month, whelped.day);
    if (nextBday.isBefore(DateTime(now.year, now.month, now.day))) {
      nextBday = DateTime(now.year + 1, whelped.month, whelped.day);
    }
    return nextBday.difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  void _openAddLitterDialog() {
    final labelCtrl = TextEditingController();
    final sireCtrl = TextEditingController();
    final damCtrl = TextEditingController();
    final whelpCtrl = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Litter Group'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Litter Label (e.g., 2026 Spring Litter)',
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
                controller: whelpCtrl,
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
                'whelped_date': whelpCtrl.text.trim(),
              });
              widget.onChanged?.call();
              await _loadLitters();
            },
            child: const Text('Save Litter'),
          ),
        ],
      ),
    );
  }

  void _openAddPuppyBuyerDialog(String litterId) {
    final pupNameCtrl = TextEditingController();
    final regNameCtrl = TextEditingController();
    final buyerNameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final newsCtrl = TextEditingController();
    String sex = 'F';
    String placement = 'companion';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Puppy & Buyer Contact'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: pupNameCtrl,
                  decoration: const InputDecoration(labelText: 'Puppy Call Name *', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: regNameCtrl,
                  decoration: const InputDecoration(labelText: 'Registered Name (Optional)', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: sex,
                        decoration: const InputDecoration(labelText: 'Sex', border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'F', child: Text('Female')),
                          DropdownMenuItem(value: 'M', child: Text('Male')),
                        ],
                        onChanged: (v) => setDialogState(() => sex = v ?? 'F'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: placement,
                        decoration: const InputDecoration(labelText: 'Home Type', border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'companion', child: Text('Companion')),
                          DropdownMenuItem(value: 'performance', child: Text('Performance')),
                          DropdownMenuItem(value: 'show_prospect', child: Text('Show Prospect')),
                          DropdownMenuItem(value: 'co_own', child: Text('Co-Own')),
                        ],
                        onChanged: (v) => setDialogState(() => placement = v ?? 'companion'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: buyerNameCtrl,
                  decoration: const InputDecoration(labelText: 'Buyer / Owner Name', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Buyer Email Address *', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: newsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Accomplishments / Titles (Optional)',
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
              onPressed: () async {
                if (pupNameCtrl.text.trim().isEmpty || emailCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                await widget.api.addPuppyBuyer(litterId, {
                  'puppy_call_name': pupNameCtrl.text.trim(),
                  'puppy_registered_name': regNameCtrl.text.trim(),
                  'sex': sex,
                  'placement_type': placement,
                  'buyer_name': buyerNameCtrl.text.trim(),
                  'buyer_email': emailCtrl.text.trim(),
                  'receive_birthday_emails': true,
                  'receive_holiday_updates': true,
                  'accomplishments': newsCtrl.text.trim().isNotEmpty ? [newsCtrl.text.trim()] : <String>[],
                });
                widget.onChanged?.call();
                await _loadLitters();
              },
              child: const Text('Save Puppy Buyer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGreetingComposer(JsonObj litter, String greetingType) async {
    final noteCtrl = TextEditingController();
    final generated = await widget.api.composeLitterGreeting(
      litterId: litter['id'].toString(),
      greetingType: greetingType,
      kennelName: widget.kennelName,
    );
    if (!mounted) return;

    final subject = generated['subject'].toString();
    final bodyText = generated['body_text'].toString();
    final recipients = (generated['bcc_recipients'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 18,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                greetingType == 'birthday'
                    ? 'Annual Birthday Greeting Card'
                    : 'Holiday & Year-in-Review Update Card',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                recipients.isEmpty
                    ? 'No buyer emails added yet for this litter.'
                    : 'BCC Recipients (${recipients.length}): ${recipients.join(", ")}',
                style: const TextStyle(fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: greetingType == 'birthday'
                        ? [const Color(0xFF1E3A8A), const Color(0xFF2563EB)]
                        : [const Color(0xFF065F46), const Color(0xFF047857)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subject,
                      style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      bodyText,
                      style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Add Personal Postscript (Optional)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final extra = noteCtrl.text.trim().isNotEmpty ? '\n\n${noteCtrl.text.trim()}' : '';
                        Clipboard.setData(ClipboardData(text: 'BCC: ${recipients.join(", ")}\nSubject: $subject\n\n$bodyText$extra'));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied BCC emails & greeting card to clipboard!')),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copy Card & Emails'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final extra = noteCtrl.text.trim().isNotEmpty ? '\n\n${noteCtrl.text.trim()}' : '';
                        final mailUri = Uri(
                          scheme: 'mailto',
                          queryParameters: {
                            'bcc': recipients.join(','),
                            'subject': subject,
                            'body': '$bodyText$extra',
                          },
                        );
                        await launchUrl(mailUri);
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadLitters();
                      },
                      icon: const Icon(Icons.send, size: 16),
                      label: const Text('Open Email App'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentLitter = _litters.isNotEmpty ? _litters[_selectedLitterIdx] : null;
    final puppies = (currentLitter?['puppies'] as List<dynamic>? ?? []).cast<JsonObj>();
    final daysToBday = currentLitter != null ? _daysUntilNextBirthday((currentLitter['whelped_date'] ?? '').toString()) : 999;

    return DraggableScrollableSheet(
      initialChildSize: 0.90,
      minChildSize: 0.65,
      maxChildSize: 0.96,
      expand: false,
      builder: (ctx, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Puppy Buyers & Holiday Cards',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                ),
                TextButton.icon(
                  onPressed: _openAddLitterDialog,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('New Litter'),
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (currentLitter == null)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const K9EmptyState(
                        compact: true,
                        type: K9EmptyIllustrationType.kennel,
                        title: 'No Litters Created Yet',
                        subtitle: 'Create a litter group to store puppy buyer contacts and send one-tap Birthday & Holiday digests.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _openAddLitterDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('Create First Litter'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              SizedBox(
                height: 42,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _litters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) => ChoiceChip(
                    label: Text(_litters[idx]['litter_label'].toString()),
                    selected: idx == _selectedLitterIdx,
                    onSelected: (_) => setState(() => _selectedLitterIdx = idx),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                color: const Color(0xFFF8FAFC),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Whelped: ${(currentLitter['whelped_date'] ?? '').toString().isNotEmpty ? currentLitter['whelped_date'] : 'Not set'}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          if (daysToBday < 366)
                            Chip(
                              backgroundColor: daysToBday <= 14 ? Colors.amber.shade200 : Colors.blue.shade50,
                              label: Text(
                                daysToBday == 0 ? 'BIRTHDAY TODAY!' : 'Birthday in $daysToBday days',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                              ),
                            ),
                        ],
                      ),
                      Text('Sire: ${(currentLitter['sire_name'] ?? '').toString().isNotEmpty ? currentLitter['sire_name'] : 'TBA'}', style: const TextStyle(fontSize: 12)),
                      Text('Dam: ${(currentLitter['dam_name'] ?? '').toString().isNotEmpty ? currentLitter['dam_name'] : 'TBA'}', style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: () => _openGreetingComposer(currentLitter, 'birthday'),
                              icon: const Icon(Icons.cake_outlined, size: 17),
                              label: const Text('Birthday Card'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _openGreetingComposer(currentLitter, 'holiday'),
                              icon: const Icon(Icons.card_giftcard, size: 17),
                              label: const Text('Holiday Update'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Puppy Homes (${puppies.length})',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _openAddPuppyBuyerDialog(currentLitter['id'].toString()),
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const Text('+ Add Puppy Buyer'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: puppies.isEmpty
                    ? const Center(
                        child: Text(
                          'No puppy buyers added to this litter yet.',
                          style: TextStyle(color: Colors.blueGrey, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        itemCount: puppies.length,
                        itemBuilder: (_, idx) {
                          final p = puppies[idx];
                          final wins = (p['accomplishments'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
                          final call = (p['puppy_call_name'] ?? '?').toString();
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF1E3A8A),
                                child: Text(
                                  call.isNotEmpty ? call[0].toUpperCase() : '?',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                              title: Text(
                                '$call — ${p['buyer_name'] ?? ''}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text((p['buyer_email'] ?? '').toString(), style: const TextStyle(fontSize: 12, color: Color(0xFF1E3A8A))),
                                  if (wins.isNotEmpty)
                                    Text(
                                      'Highlights: ${wins.join(" • ")}',
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF065F46), fontWeight: FontWeight.w600),
                                    ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      (p['placement_type'] ?? 'companion').toString().toUpperCase(),
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove Puppy Buyer',
                                    icon: const Icon(Icons.delete_outline, size: 18),
                                    onPressed: () async {
                                      await widget.api.deletePuppyBuyer(
                                        currentLitter['id'].toString(),
                                        p['id'].toString(),
                                      );
                                      widget.onChanged?.call();
                                      await _loadLitters();
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}