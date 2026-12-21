import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../social/social_hub_sheets.dart';

void showTitleBragModal({
  required BuildContext context,
  required dynamic dog,
  required JsonObj goal,
  bool initialWatermarkFree = false,
  ValueChanged<bool>? onWatermarkChanged,
  TitleQuestApi? api,
}) {
  final String sport = (goal['sport'] ?? dog.activeSport ?? 'conformation').toString().toLowerCase();
  final String code = (goal['target_code'] ?? dog.targetCode ?? '').toString().toUpperCase();
  final String name = (goal['target_name'] ?? dog.targetName ?? code).toString();
  final int reqCount = (goal['required_count'] is num)
      ? (goal['required_count'] as num).toInt()
      : ((dog.requiredCount is int) ? dog.requiredCount as int : 3);
  final int earned = (dog.earned is int) ? dog.earned as int : 0;
  final int shows = (dog.showsEntered is int) ? dog.showsEntered as int : 0;
  final bool isConf = sport == 'conformation';

  final String statsSummary = isConf
      ? '$earned/$reqCount Pts • $shows Shows'
      : '$earned/$reqCount Legs • $shows Trials';

  SocialLinksModel effectiveLinks = const SocialLinksModel();
  try {
    final dynamic rawSocials = dog.socials;
    if (rawSocials is Map) {
      effectiveLinks = SocialLinksModel.fromMap(rawSocials);
    }
  } catch (_) {}

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => CanvaPostStudioSheet(
      api: api,
      dogName: (dog.callName ?? 'Dog').toString(),
      registeredName: (dog.registeredName ?? '').toString(),
      titleCode: code,
      titleName: name,
      statsSummary: statsSummary,
      kennelName: 'K9 Atlas',
      effectiveLinks: effectiveLinks,
    ),
  );
}