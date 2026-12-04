import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';

Uint8List? decodeAlbumDataUrlBytes(String dataUrl) {
  final int comma = dataUrl.indexOf(',');
  if (comma < 0) return null;
  try {
    return base64Decode(dataUrl.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

String albumCategoryLabel(String cat) {
  switch (cat) {
    case 'certificate':
      return 'Qual Certificate';
    case 'score_sheet':
      return 'Score Sheet';
    default:
      return 'Show Photo';
  }
}

Color albumCategoryColor(String cat) {
  switch (cat) {
    case 'certificate':
      return const Color(0xFFB45309);
    case 'score_sheet':
      return const Color(0xFF0F766E);
    default:
      return const Color(0xFF1E3A8A);
  }
}

Future<void> showAlbumItemPreviewDialog({
  required BuildContext context,
  required JsonObj item,
  required String eventName,
  required String dogCallName,
}) {
  final String dataUrl = (item['data_url'] ?? '').toString();
  final String mime = (item['mime_type'] ?? '').toString();
  final String fileName = (item['file_name'] ?? 'Attachment').toString();
  final String cat = (item['category'] ?? 'show_photo').toString();
  final bool isImage = mime.startsWith('image/') || dataUrl.startsWith('data:image/');
  final Uint8List? bytes = decodeAlbumDataUrlBytes(dataUrl);

  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(isImage ? Icons.photo : Icons.picture_as_pdf, color: albumCategoryColor(cat)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${albumCategoryLabel(cat)} • $eventName',
                          style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                        ),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const Divider(),
              Flexible(
                child: isImage && bytes != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: InteractiveViewer(
                          child: Image.memory(bytes, fit: BoxFit.contain),
                        ),
                      )
                    : Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.verified_outlined, size: 52, color: Color(0xFFB45309)),
                            const SizedBox(height: 12),
                            Text(
                              fileName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Stored securely in $dogCallName\'s Show Album (${((bytes?.lengthInBytes ?? 0) / 1024).toStringAsFixed(1)} KB)',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ShowAlbumGallerySection extends StatelessWidget {
  final List<JsonObj> items;
  final bool loading;
  final bool uploading;
  final String selectedCategory;
  final String? statusMsg;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onPickPhoto;
  final VoidCallback onPickFile;
  final ValueChanged<JsonObj> onPreviewItem;
  final ValueChanged<JsonObj> onDeleteItem;

  const ShowAlbumGallerySection({
    super.key,
    required this.items,
    required this.loading,
    required this.uploading,
    required this.selectedCategory,
    required this.statusMsg,
    required this.onSelectCategory,
    required this.onPickPhoto,
    required this.onPickFile,
    required this.onPreviewItem,
    required this.onDeleteItem,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.photo_library_outlined, size: 18, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 6),
                Text(
                  'Show Album & Qual Certificates (${items.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ],
            ),
            if (uploading)
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Tag upload as:', style: TextStyle(fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.w600)),
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: const Text('Show Photo', style: TextStyle(fontSize: 11)),
              selected: selectedCategory == 'show_photo',
              onSelected: (_) => onSelectCategory('show_photo'),
            ),
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: const Text('Qual Certificate', style: TextStyle(fontSize: 11)),
              selected: selectedCategory == 'certificate',
              onSelected: (_) => onSelectCategory('certificate'),
            ),
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: const Text('Score Sheet', style: TextStyle(fontSize: 11)),
              selected: selectedCategory == 'score_sheet',
              onSelected: (_) => onSelectCategory('score_sheet'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: uploading ? null : onPickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                label: const Text('Add Photo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: uploading ? null : onPickFile,
                icon: const Icon(Icons.upload_file, size: 17),
                label: const Text('Attach Cert / PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
        if (statusMsg != null) ...[
          const SizedBox(height: 8),
          Text(
            statusMsg!,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: statusMsg!.startsWith('Could not') || statusMsg!.startsWith('Unable')
                  ? Colors.red.shade700
                  : const Color(0xFF15803D),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (loading)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
        else if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.collections_bookmark_outlined, size: 30, color: Colors.blueGrey),
                SizedBox(height: 6),
                Text(
                  'No photos or certificates attached yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                SizedBox(height: 2),
                Text(
                  'Use Add Photo or Attach Cert / PDF above to save win photos, ribbons, or AKC certificates.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                ),
              ],
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.88,
            ),
            itemBuilder: (BuildContext ctx, int idx) {
              final JsonObj it = items[idx];
              final String dataUrl = (it['data_url'] ?? '').toString();
              final String mime = (it['mime_type'] ?? '').toString();
              final String fileName = (it['file_name'] ?? 'File').toString();
              final String cat = (it['category'] ?? 'show_photo').toString();
              final bool isImage = mime.startsWith('image/') || dataUrl.startsWith('data:image/');
              final Uint8List? bytes = isImage ? decodeAlbumDataUrlBytes(dataUrl) : null;

              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onPreviewItem(it),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                    color: Colors.white,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: bytes != null
                                ? Image.memory(bytes, fit: BoxFit.cover)
                                : Container(
                                    color: const Color(0xFFFFFBEB),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          mime.contains('pdf') ? Icons.picture_as_pdf : Icons.insert_drive_file,
                                          size: 30,
                                          color: const Color(0xFFB45309),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'CERT / PDF',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFFB45309),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            color: Colors.white,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  albumCategoryLabel(cat),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    color: albumCategoryColor(cat),
                                  ),
                                ),
                                Text(
                                  fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: InkWell(
                          onTap: () => onDeleteItem(it),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close, size: 12, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}