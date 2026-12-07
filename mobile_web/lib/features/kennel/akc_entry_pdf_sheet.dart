import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/api_client.dart';
import '../../models/dog_profile.dart';

class AkcEntryPdfSheet extends StatefulWidget {
  final DogProfile dog;
  final JsonObj currentUser;

  const AkcEntryPdfSheet({
    super.key,
    required this.dog,
    required this.currentUser,
  });

  @override
  State<AkcEntryPdfSheet> createState() => _AkcEntryPdfSheetState();
}

class _AkcEntryPdfSheetState extends State<AkcEntryPdfSheet> {
  late final TextEditingController _clubCtrl;
  late final TextEditingController _eventDateCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _classCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _sireCtrl;
  late final TextEditingController _damCtrl;
  late final TextEditingController _breederCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _agentCtrl;
  String _birthPlace = 'USA';
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    final d = widget.dog;
    final ownerName = (widget.currentUser['full_name'] ?? '').toString();
    final defaultClass = switch (d.activeSport.toLowerCase()) {
      'conformation' => d.targetCode.startsWith('GCH') ? 'Best of Breed' : 'Open',
      'agility' => 'Master / Excellent Standard (${d.jumpHeight})',
      'rally' => 'Rally ${d.targetName}',
      'obedience' => d.targetName,
      'fast_cat' => 'Fast CAT 100-Yard Dash',
      _ => 'Regular Class',
    };

    _clubCtrl = TextEditingController(text: '');
    _eventDateCtrl = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
    _locationCtrl = TextEditingController(text: '');
    _classCtrl = TextEditingController(text: defaultClass);
    _feeCtrl = TextEditingController(text: '36.00');
    _sireCtrl = TextEditingController(text: '');
    _damCtrl = TextEditingController(text: '');
    _breederCtrl = TextEditingController(text: (widget.currentUser['kennel_name'] ?? '').toString());
    _ownerCtrl = TextEditingController(text: ownerName);
    _addressCtrl = TextEditingController(text: '');
    _agentCtrl = TextEditingController(text: '');
  }

  @override
  void dispose() {
    _clubCtrl.dispose();
    _eventDateCtrl.dispose();
    _locationCtrl.dispose();
    _classCtrl.dispose();
    _feeCtrl.dispose();
    _sireCtrl.dispose();
    _damCtrl.dispose();
    _breederCtrl.dispose();
    _ownerCtrl.dispose();
    _addressCtrl.dispose();
    _agentCtrl.dispose();
    super.dispose();
  }

  Future<Uint8List> _buildEntryPdfBytes() async {
    final doc = pw.Document();
    final d = widget.dog;
    final email = (widget.currentUser['email'] ?? '').toString();
    final division = (widget.currentUser['akc_division'] ?? '').toString();
    final sexLabel = d.sex.toUpperCase() == 'M' ? 'Male (Dog)' : 'Female (Bitch)';
    final clubTitle = _clubCtrl.text.trim().isNotEmpty ? _clubCtrl.text.trim() : 'AMERICAN KENNEL CLUB SANCTIONED EVENT';

    pw.Widget cell(String label, String value, {int flex = 1}) {
      return pw.Expanded(
        flex: flex,
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.blueGrey300, width: 0.7),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                label.toUpperCase(),
                style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey700),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                value.trim().isEmpty ? '—' : value.trim(),
                style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.black),
              ),
            ],
          ),
        ),
      );
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E3A8A)),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'OFFICIAL AKC ENTRY FORM WORKSHEET',
                        style: pw.TextStyle(color: PdfColors.white, fontSize: 13, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        clubTitle,
                        style: const pw.TextStyle(color: PdfColors.amber200, fontSize: 9.5),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.amber100,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      'FEE ENCLOSED: \$${_feeCtrl.text.trim().isEmpty ? "0.00" : _feeCtrl.text.trim()}',
                      style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.black),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Row(children: [
              cell('Event Date(s)', _eventDateCtrl.text, flex: 1),
              cell('Location / Show Superintendent', _locationCtrl.text, flex: 2),
              cell('Sport / Point Division', '${d.activeSport.toUpperCase()}${division.isNotEmpty ? " • $division" : ""}', flex: 2),
            ]),
            pw.Row(children: [
              cell('Dog Show / Trial Class', _classCtrl.text, flex: 2),
              cell('Jump Height (If Applicable)', d.jumpHeight, flex: 1),
              cell('Target Title Goal', '${d.targetCode} (${d.targetName})', flex: 1),
            ]),
            pw.SizedBox(height: 8),
            pw.Text(
              'DOG VITAL & REGISTRY DETAILS',
              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF1E3A8A)),
            ),
            pw.SizedBox(height: 3),
            pw.Row(children: [
              cell('Full AKC Registered Name of Dog', d.registeredName.isNotEmpty ? d.registeredName : d.callName, flex: 3),
              cell('Call Name', d.callName, flex: 1),
            ]),
            pw.Row(children: [
              cell('Breed / Variety', d.breed, flex: 2),
              cell('Sex', sexLabel, flex: 1),
              cell('Date of Birth', d.dateOfBirth.isNotEmpty ? d.dateOfBirth : 'On File', flex: 1),
              cell('Place of Birth', _birthPlace, flex: 1),
            ]),
            pw.Row(children: [
              cell('AKC Reg. / PAL / FSS Number', d.akcNumber.isNotEmpty ? d.akcNumber : 'Pending / See Cert', flex: 2),
              cell('Microchip / Tattoo Number', d.microchipNumber, flex: 2),
              cell('OFA / CHIC Reference', d.ofaUrl, flex: 2),
            ]),
            pw.Row(children: [
              cell('Breeder(s)', _breederCtrl.text, flex: 1),
            ]),
            pw.Row(children: [
              cell('Sire Registered Name', _sireCtrl.text, flex: 1),
            ]),
            pw.Row(children: [
              cell('Dam Registered Name', _damCtrl.text, flex: 1),
            ]),
            pw.SizedBox(height: 8),
            pw.Text(
              'OWNER & HANDLER / AGENT DECLARATION',
              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF1E3A8A)),
            ),
            pw.SizedBox(height: 3),
            pw.Row(children: [
              cell('Actual Owner(s)', _ownerCtrl.text, flex: 2),
              cell('Owner Email', email, flex: 2),
            ]),
            pw.Row(children: [
              cell('Owner Mailing Address (Street, City, State, ZIP)', _addressCtrl.text, flex: 3),
              cell('Name of Handler / Agent at Show', _agentCtrl.text, flex: 2),
            ]),
            pw.SizedBox(height: 12),
            pw.Container(
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
              ),
              child: pw.Text(
                'CERTIFICATION & AGREEMENT: I certify that I am the actual owner of the dog, or that I am the duly authorized agent of the actual owner whose name I have entered above. In consideration of the acceptance of this entry, I (we) agree to abide by the rules and regulations of The American Kennel Club in effect at the time of this event, and any additional rules and regulations appearing in the premium list of this event.',
                style: const pw.TextStyle(fontSize: 7.5, lineSpacing: 1.5),
              ),
            ),
            pw.SizedBox(height: 22),
            pw.Row(
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.only(top: 4),
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(top: pw.BorderSide(color: PdfColors.black, width: 0.9)),
                    ),
                    child: pw.Text(
                      'SIGNATURE OF OWNER OR AUTHORIZED AGENT',
                      style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ),
                pw.SizedBox(width: 24),
                pw.Expanded(
                  flex: 1,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.only(top: 4),
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(top: pw.BorderSide(color: PdfColors.black, width: 0.9)),
                    ),
                    child: pw.Text(
                      'DATE SIGNED',
                      style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
            pw.Spacer(),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'Generated via Title Quest • Verify club-specific superintendent box prior to mailing',
                style: const pw.TextStyle(fontSize: 7, color: PdfColors.blueGrey500),
              ),
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }

  Future<void> _printOrPreviewPdf() async {
    setState(() => _generating = true);
    try {
      final bytes = await _buildEntryPdfBytes();
      await Printing.layoutPdf(
        name: '${widget.dog.callName}_AKC_Entry_Form.pdf',
        onLayout: (_) async => bytes,
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _downloadOrSharePdf() async {
    setState(() => _generating = true);
    try {
      final bytes = await _buildEntryPdfBytes();
      await Printing.sharePdf(
        bytes: bytes,
        filename: '${widget.dog.callName}_AKC_Entry_Form.pdf',
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  void _copyPlainTextSummary() {
    final d = widget.dog;
    final text = '''
AKC OFFICIAL ENTRY WORKSHEET — ${d.callName}
Club / Event:    ${_clubCtrl.text.trim().isEmpty ? 'TBA' : _clubCtrl.text.trim()} (${_eventDateCtrl.text.trim()})
Registered Name: ${d.registeredName}
AKC Number:      ${d.akcNumber.isNotEmpty ? d.akcNumber : 'Pending'}
Microchip:       ${d.microchipNumber}
Breed / Sex:     ${d.breed} (${d.sex}) • DOB: ${d.dateOfBirth} ($_birthPlace)
Class / Fee:     ${_classCtrl.text.trim()} • \$${_feeCtrl.text.trim()}
Sire:            ${_sireCtrl.text.trim()}
Dam:             ${_damCtrl.text.trim()}
Breeder:         ${_breederCtrl.text.trim()}
Owner:           ${_ownerCtrl.text.trim()}
''';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Entry details copied to clipboard!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dog;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${d.callName} — AKC Entry Form PDF',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        '${d.registeredName} • ${d.breed} (${d.sex})',
                        style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              ],
            ),
            const Divider(height: 18),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _clubCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Host Kennel Club / Trial Name',
                      hintText: 'e.g., Heart of America Kennel Club',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _eventDateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Event Date',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _classCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Class Entered',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _feeCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Entry Fee (\$)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _locationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'City, State / Superintendent (Foy Trent, MB-F, Onofrio)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _birthPlace,
                    decoration: const InputDecoration(labelText: 'Birthplace', border: OutlineInputBorder(), isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'USA', child: Text('USA')),
                      DropdownMenuItem(value: 'Canada', child: Text('Canada')),
                      DropdownMenuItem(value: 'Foreign', child: Text('Foreign')),
                    ],
                    onChanged: (v) => setState(() => _birthPlace = v ?? 'USA'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _sireCtrl,
                    decoration: const InputDecoration(labelText: 'Sire Registered Name', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _damCtrl,
                    decoration: const InputDecoration(labelText: 'Dam Registered Name', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _breederCtrl,
                    decoration: const InputDecoration(labelText: 'Breeder Name(s)', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _ownerCtrl,
                    decoration: const InputDecoration(labelText: 'Actual Owner(s)', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _addressCtrl,
                    decoration: const InputDecoration(labelText: 'Owner Mailing Address', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _agentCtrl,
                    decoration: const InputDecoration(labelText: 'Handler / Agent (Optional)', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: _copyPlainTextSummary,
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Copy Text'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _generating ? null : _downloadOrSharePdf,
                  icon: const Icon(Icons.download, size: 17),
                  label: const Text('Download PDF'),
                ),
                FilledButton.icon(
                  onPressed: _generating ? null : _printOrPreviewPdf,
                  icon: const Icon(Icons.picture_as_pdf, size: 17),
                  label: Text(_generating ? 'Building PDF...' : 'Preview & Print PDF'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}