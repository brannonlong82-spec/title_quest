import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/api_client.dart';

String _readDogField(dynamic dog, String snakeKey, [String? camelProp]) {
  if (dog == null) return '';
  if (dog is Map) {
    return (dog[snakeKey] ?? (camelProp != null ? dog[camelProp] : '') ?? '').toString().trim();
  }
  try {
    switch (snakeKey) {
      case 'id':
        return (dog.id ?? '').toString().trim();
      case 'call_name':
        return (dog.callName ?? '').toString().trim();
      case 'registered_name':
        return (dog.registeredName ?? '').toString().trim();
      case 'breed':
        return (dog.breed ?? '').toString().trim();
      case 'sex':
        return (dog.sex ?? '').toString().trim();
      case 'akc_number':
        return (dog.akcNumber ?? '').toString().trim();
      case 'microchip_number':
        return (dog.microchipNumber ?? '').toString().trim();
      case 'chic_number':
        return (dog.chicNumber ?? '').toString().trim();
      case 'date_of_birth':
        return (dog.dateOfBirth ?? '').toString().trim();
      case 'weight':
        return (dog.weight ?? '').toString().trim();
      case 'sire_name':
        return (dog.sireName ?? '').toString().trim();
      case 'dam_name':
        return (dog.damName ?? '').toString().trim();
      default:
        return '';
    }
  } catch (_) {
    return '';
  }
}

String _qlStr(Map<String, dynamic>? ql, List<String> keys) {
  if (ql == null) return '';
  for (final k in keys) {
    final v = (ql[k] ?? '').toString().trim();
    if (v.isNotEmpty) return v;
  }
  return '';
}

String _sanitizePdfText(String input) {
  return input
      .replaceAll('\u2014', '-')
      .replaceAll('\u2013', '-')
      .replaceAll('\u2022', '|')
      .replaceAll('\u2018', "'")
      .replaceAll('\u2019', "'")
      .replaceAll('\u201C', '"')
      .replaceAll('\u201D', '"')
      .replaceAll(RegExp(r'[^\x00-\x7F]'), '')
      .trim();
}

String _categoryHeading(String recordType) {
  switch (recordType.toLowerCase().trim()) {
    case 'ofa_clearance':
      return 'OFA & CHIC Health Clearances';
    case 'dna_panel':
      return 'DNA & Genetic Panels';
    case 'vaccine':
      return 'Vaccines & Titers';
    default:
      return 'Veterinary, Cardiac, Eye & Reproductive Exams';
  }
}

Future<Uint8List> buildHealthRecordPdfBytes({
  required dynamic dog,
  required List<JsonObj> records,
  Map<String, dynamic>? quickLook,
  String kennelName = '',
}) async {
  final doc = pw.Document();

  pw.MemoryImage? logoImage;
  try {
    final logoBytes = await rootBundle.load('assets/icons/thumbnail/k9_atlas.png');
    logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
  } catch (_) {
    logoImage = null;
  }

  final callName = _sanitizePdfText(
    _readDogField(dog, 'call_name').isEmpty ? 'Dog' : _readDogField(dog, 'call_name'),
  );
  final regName = _sanitizePdfText(_readDogField(dog, 'registered_name'));
  final breed = _sanitizePdfText(_readDogField(dog, 'breed'));
  final rawSex = _readDogField(dog, 'sex');
  final sexDisplay = _sanitizePdfText(
    _qlStr(quickLook, ['sex_status', 'altered_status', 'reproductive_status']).isNotEmpty
        ? _qlStr(quickLook, ['sex_status', 'altered_status', 'reproductive_status'])
        : rawSex,
  );
  final akcNum = _sanitizePdfText(_readDogField(dog, 'akc_number'));
  final microchip = _sanitizePdfText(_readDogField(dog, 'microchip_number'));
  final chicNum = _sanitizePdfText(_readDogField(dog, 'chic_number'));
  final dob = _sanitizePdfText(
    _qlStr(quickLook, ['dob', 'date_of_birth']).isNotEmpty
        ? _qlStr(quickLook, ['dob', 'date_of_birth'])
        : _readDogField(dog, 'date_of_birth'),
  );
  final weight = _sanitizePdfText(
    _qlStr(quickLook, ['latest_weight_lbs', 'weight', 'weight_lbs']).isNotEmpty
        ? _qlStr(quickLook, ['latest_weight_lbs', 'weight', 'weight_lbs'])
        : _readDogField(dog, 'weight'),
  );
  final sireName = _sanitizePdfText(_readDogField(dog, 'sire_name'));
  final damName = _sanitizePdfText(_readDogField(dog, 'dam_name'));

  // Quick Look Insurance, Vet & Temperament
  final insProvider = _sanitizePdfText(_qlStr(quickLook, ['pet_insurance_provider', 'insurance_provider', 'ins_provider']));
  final insPolicy = _sanitizePdfText(_qlStr(quickLook, ['pet_insurance_policy_number', 'insurance_policy', 'policy_number', 'ins_policy']));
  final insPhone = _sanitizePdfText(_qlStr(quickLook, ['pet_insurance_phone', 'insurance_phone', 'claims_phone', 'ins_phone']));
  final insRenewal = _sanitizePdfText(_qlStr(quickLook, ['pet_insurance_renewal_date', 'insurance_renewal', 'ins_renewal']));
  final vetName = _sanitizePdfText(_qlStr(quickLook, ['primary_vet_name', 'vet_name', 'primary_vet', 'vet_clinic']));
  final vetPhone = _sanitizePdfText(_qlStr(quickLook, ['primary_vet_phone', 'vet_phone', 'clinic_phone']));

  final temperamentTags = <String>[
    if (_qlStr(quickLook, ['temperament_people', 'people_friendly']).isNotEmpty)
      'People: ${_sanitizePdfText(_qlStr(quickLook, ['temperament_people', 'people_friendly']))}',
    if (_qlStr(quickLook, ['temperament_children', 'kids_friendly', 'temperament_kids']).isNotEmpty)
      'Kids: ${_sanitizePdfText(_qlStr(quickLook, ['temperament_children', 'kids_friendly', 'temperament_kids']))}',
    if (_qlStr(quickLook, ['temperament_dogs', 'dogs_friendly']).isNotEmpty)
      'Dogs: ${_sanitizePdfText(_qlStr(quickLook, ['temperament_dogs', 'dogs_friendly']))}',
    if (_qlStr(quickLook, ['temperament_other_animals', 'cats_friendly', 'animals_friendly', 'temperament_animals']).isNotEmpty)
      'Animals: ${_sanitizePdfText(_qlStr(quickLook, ['temperament_other_animals', 'cats_friendly', 'animals_friendly', 'temperament_animals']))}',
    if (_qlStr(quickLook, ['temperament_notes', 'handling_notes', 'grooming_notes', 'sensitivity_notes']).isNotEmpty)
      _sanitizePdfText(_qlStr(quickLook, ['temperament_notes', 'handling_notes', 'grooming_notes', 'sensitivity_notes'])),
  ];

  final now = DateTime.now().toLocal();
  final generatedLabel =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  const categoryOrder = ['ofa_clearance', 'dna_panel', 'vaccine', 'vet_exam'];
  final grouped = <String, List<JsonObj>>{};
  for (final rec in records) {
    final rawType = (rec['record_type'] ?? 'vet_exam').toString().toLowerCase().trim();
    final key = categoryOrder.contains(rawType) ? rawType : 'vet_exam';
    grouped.putIfAbsent(key, () => <JsonObj>[]).add(rec);
  }

  const navy = PdfColor.fromInt(0xFF1E3A8A);
  const slate = PdfColor.fromInt(0xFF475569);
  const lightBg = PdfColor.fromInt(0xFFF8FAFC);
  const zebraBg = PdfColor.fromInt(0xFFF1F5F9);
  const borderCol = PdfColor.fromInt(0xFFCBD5E1);
  const accentTeal = PdfColor.fromInt(0xFF0F766E);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(32),
      header: (pw.Context ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        margin: const pw.EdgeInsets.only(bottom: 14),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: navy, width: 2.2)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logoImage != null) ...[
              pw.Container(
                width: 42,
                height: 42,
                decoration: pw.BoxDecoration(
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.ClipRRect(
                  horizontalRadius: 8,
                  verticalRadius: 8,
                  child: pw.Image(logoImage, fit: pw.BoxFit.cover),
                ),
              ),
              pw.SizedBox(width: 12),
            ],
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'OFFICIAL HEALTH & OFA RECORD DOSSIER',
                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: navy, letterSpacing: 0.6),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    regName.isNotEmpty ? '$callName - $regName' : callName,
                    style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 16),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (kennelName.isNotEmpty)
                  pw.Text(_sanitizePdfText(kennelName), style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                pw.Text('Generated: $generatedLabel', style: const pw.TextStyle(fontSize: 8.5, color: slate)),
                pw.Text('K9 Atlas Health Vault', style: const pw.TextStyle(fontSize: 8, color: slate)),
              ],
            ),
          ],
        ),
      ),
      footer: (pw.Context ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: borderCol, width: 0.8)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Confidential Canine Health & Clearance Summary | K9 Atlas',
              style: const pw.TextStyle(fontSize: 8, color: slate),
            ),
            pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: slate),
            ),
          ],
        ),
      ),
      build: (pw.Context ctx) => [
        // Quick Look Vital Profile Card
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: lightBg,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            border: pw.Border.all(color: borderCol, width: 0.8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Wrap(
                spacing: 22,
                runSpacing: 9,
                children: [
                  _metaItem('Call Name', callName),
                  if (breed.isNotEmpty) _metaItem('Breed', breed),
                  if (sexDisplay.isNotEmpty) _metaItem('Sex / Status', sexDisplay),
                  if (dob.isNotEmpty) _metaItem('Date of Birth', dob),
                  if (weight.isNotEmpty) _metaItem('Weight', weight.contains('lb') ? weight : '$weight lb'),
                  if (akcNum.isNotEmpty) _metaItem('AKC / Reg #', akcNum),
                  if (microchip.isNotEmpty) _metaItem('Microchip #', microchip),
                  if (chicNum.isNotEmpty) _metaItem('CHIC #', chicNum),
                  if (sireName.isNotEmpty) _metaItem('Sire', sireName),
                  if (damName.isNotEmpty) _metaItem('Dam', damName),
                  _metaItem('Total Logged Records', '${records.length}'),
                ],
              ),

              // Temperament & Care Tags
              if (temperamentTags.isNotEmpty) ...[
                pw.SizedBox(height: 10),
                pw.Divider(color: borderCol, height: 1, thickness: 0.6),
                pw.SizedBox(height: 8),
                pw.Text(
                  'TEMPERAMENT & HANDLING NOTES',
                  style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: slate),
                ),
                pw.SizedBox(height: 4),
                pw.Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: temperamentTags
                      .map((tag) => pw.Container(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: pw.BoxDecoration(
                              color: PdfColors.white,
                              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
                              border: pw.Border.all(color: borderCol, width: 0.6),
                            ),
                            child: pw.Text(
                              tag,
                              style: pw.TextStyle(fontSize: 8.2, fontWeight: pw.FontWeight.bold, color: navy),
                            ),
                          ))
                      .toList(),
                ),
              ],

              // Pet Insurance & Primary Vet
              if (insProvider.isNotEmpty || vetName.isNotEmpty || vetPhone.isNotEmpty) ...[
                pw.SizedBox(height: 10),
                pw.Divider(color: borderCol, height: 1, thickness: 0.6),
                pw.SizedBox(height: 8),
                pw.Wrap(
                  spacing: 24,
                  runSpacing: 6,
                  children: [
                    if (insProvider.isNotEmpty)
                      _metaItem(
                        'Pet Insurance',
                        '$insProvider${insPolicy.isNotEmpty ? ' | Policy #$insPolicy' : ''}${insRenewal.isNotEmpty ? ' | Renews $insRenewal' : ''}',
                        valueColor: accentTeal,
                      ),
                    if (insPhone.isNotEmpty)
                      _metaItem('Claims / Emergency Phone', insPhone),
                    if (vetName.isNotEmpty || vetPhone.isNotEmpty)
                      _metaItem(
                        'Primary Vet Clinic',
                        [vetName, vetPhone].where((s) => s.isNotEmpty).join(' | '),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        pw.SizedBox(height: 18),

        if (records.isEmpty)
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: borderCol),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Text(
              'No health clearances, DNA panels, or vaccination records have been logged for $callName yet.',
              style: const pw.TextStyle(fontSize: 10.5, color: slate),
            ),
          )
        else
          for (final catKey in categoryOrder)
            if (grouped.containsKey(catKey) && grouped[catKey]!.isNotEmpty) ...[
              pw.Text(
                _categoryHeading(catKey),
                style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold, color: navy),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                border: pw.TableBorder.all(color: borderCol, width: 0.6),
                headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: navy),
                oddRowDecoration: const pw.BoxDecoration(color: zebraBg),
                cellStyle: const pw.TextStyle(fontSize: 8.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5.5),
                columnWidths: {
                  0: const pw.FlexColumnWidth(2.3),
                  1: const pw.FlexColumnWidth(1.3),
                  2: const pw.FlexColumnWidth(1.7),
                  3: const pw.FlexColumnWidth(1.2),
                  4: const pw.FlexColumnWidth(1.2),
                  5: const pw.FlexColumnWidth(2.4),
                },
                headers: const ['Test / Vaccine', 'Result', 'OFA / Cert #', 'Exam Date', 'Next Due', 'Notes'],
                data: grouped[catKey]!.map((rec) {
                  final title = _sanitizePdfText((rec['title'] ?? '').toString());
                  final result = _sanitizePdfText((rec['result_or_status'] ?? '').toString());
                  final cert = _sanitizePdfText((rec['cert_number'] ?? '').toString());
                  final examDate = _sanitizePdfText((rec['administered_date'] ?? '').toString());
                  final due = _sanitizePdfText((rec['next_due_date'] ?? '').toString());
                  final rawNotes = _sanitizePdfText((rec['notes'] ?? '').toString().replaceAll(RegExp(r'Imported from .*?\(ocr_document\)\s*', caseSensitive: false), '').replaceAll('\n', ' | ')).trim();
                  return [
                    title.isEmpty ? '-' : title,
                    result.isEmpty ? 'N/A' : result,
                    cert.isEmpty ? 'N/A' : cert,
                    examDate.isEmpty ? 'N/A' : examDate,
                    due.isEmpty ? 'N/A' : due,
                    rawNotes.isEmpty ? '-' : rawNotes,
                  ];
                }).toList(),
              ),
              pw.SizedBox(height: 15),
            ],
      ],
    ),
  );

  return doc.save();
}

pw.Widget _metaItem(String label, String value, {PdfColor? valueColor}) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text(
        label.toUpperCase(),
        style: pw.TextStyle(fontSize: 7.2, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF64748B)),
      ),
      pw.SizedBox(height: 1.5),
      pw.Text(
        value,
        style: pw.TextStyle(
          fontSize: 9.5,
          fontWeight: pw.FontWeight.bold,
          color: valueColor ?? const PdfColor.fromInt(0xFF0F172A),
        ),
      ),
    ],
  );
}

Future<void> exportAndShareHealthRecordPdf({
  required BuildContext context,
  required dynamic dog,
  required List<JsonObj> records,
  Map<String, dynamic>? quickLook,
  String kennelName = '',
  bool shareDirectly = false,
}) async {
  final callName = _readDogField(dog, 'call_name').isEmpty ? 'Dog' : _readDogField(dog, 'call_name');
  final safeFileName = '${callName.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}_Health_Records.pdf';

  try {
    final bytes = await buildHealthRecordPdfBytes(
      dog: dog,
      records: records,
      quickLook: quickLook,
      kennelName: kennelName,
    );

    if (shareDirectly) {
      await Printing.sharePdf(bytes: bytes, filename: safeFileName);
    } else {
      await Printing.layoutPdf(
        name: safeFileName,
        onLayout: (_) async => bytes,
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate Health Record PDF: $e')),
      );
    }
  }
}