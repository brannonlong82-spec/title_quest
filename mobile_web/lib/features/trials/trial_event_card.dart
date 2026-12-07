import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'event_reminders.dart';

List<JsonObj> buildOfflinePortalEvents(String originText, String selectedState) {
  final String cleanOrigin = originText.trim().isEmpty ? 'United States' : originText.trim();
  return [
    {
      'id': 'live-akc-portal',
      'title': 'Live AKC Event Search',
      'host_club': 'American Kennel Club Official Calendar',
      'city_state': cleanOrigin,
      'date_range': 'Live Upcoming Dates',
      'closes_in': 'Real-Time Closing Dates',
      'sports_offered': ['conformation', 'agility', 'rally', 'obedience', 'scent_work', 'fast_cat'],
      'ai_match_reason': 'Official AKC national event calendar across all Conformation and Performance sports.',
      'registration_site': 'AKC.org',
      'registration_url': 'https://webapps.akc.org/event-search/',
      'data_source': 'live_portal_link',
    },
    {
      'id': 'live-infodog-portal',
      'title': 'Live InfoDog / MB-F Show Calendar',
      'host_club': 'MB-F Superintendent & Online Entry',
      'city_state': selectedState == 'ALL' ? 'All States' : selectedState,
      'date_range': 'Live Show Clusters & Judging Programs',
      'closes_in': 'Real-Time Premiums & Closing Dates',
      'sports_offered': ['conformation', 'obedience', 'rally'],
      'ai_match_reason': 'Direct MB-F / InfoDog superintendent listings, premium lists, and judging programs.',
      'registration_site': 'InfoDog.com',
      'registration_url': 'https://www.infodog.com/show/state_shows.htm',
      'data_source': 'live_portal_link',
    },
    {
      'id': 'live-baray-portal',
      'title': 'Live BaRay Events Show Calendar',
      'host_club': 'BaRay Event Services Superintendent',
      'city_state': 'National & Regional Specialties',
      'date_range': 'Live All-Breed & Specialty Shows',
      'closes_in': 'Real-Time Premiums & Online Entry',
      'sports_offered': ['conformation', 'obedience', 'rally'],
      'ai_match_reason': 'Direct BaRay Events superintendent portal for all-breed clusters and specialties.',
      'registration_site': 'BaRayEvents.com',
      'registration_url': 'https://barayevents.com/entered-shows',
      'data_source': 'live_portal_link',
    },
    {
      'id': 'live-perfdog-portal',
      'title': 'Live PerfDog Trial & Hunt Test Search',
      'host_club': 'PerfDog Online Entry Portal',
      'city_state': cleanOrigin,
      'date_range': 'Live Opening & Closing Dates',
      'closes_in': 'Real-Time Entry Status',
      'sports_offered': ['agility', 'rally', 'obedience', 'scent_work'],
      'ai_match_reason': 'Direct PerfDog search index for Agility, Rally, Obedience, Scent Work, and Hunt Tests.',
      'registration_site': 'PerfDog.com',
      'registration_url': 'https://app.perfdog.com/events',
      'data_source': 'live_portal_link',
    },
  ];
}

class TrialEventCard extends StatelessWidget {
  final JsonObj event;
  final List<String> unseenAlerts;
  final VoidCallback onAddToSchedule;
  final VoidCallback onOpenRegistration;

  const TrialEventCard({
    super.key,
    required this.event,
    required this.unseenAlerts,
    required this.onAddToSchedule,
    required this.onOpenRegistration,
  });

  Widget _badge(String text, Color bg, Color fg, {Color? border}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: border != null ? Border.all(color: border) : null,
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMajor = event['is_major_cluster'] == true;
    final isFastFill = event['is_fast_fill'] == true;
    final isFeatured = event['is_featured_sponsor'] == true;
    final isPortal = event['data_source'] == 'live_portal_link';
    final isVerifiedDb = event['data_source'] == 'verified_db';
    final aiReason = (event['ai_match_reason'] ?? '').toString();
    final sports = (event['sports_offered'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final neededDogs = (event['needed_for_dogs'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final dist = event['distance_miles'];
    final visibleAlerts = unseenAlerts.take(2).toList();
    final extraAlertsCount = unseenAlerts.length - visibleAlerts.length;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    if (isVerifiedDb)
                      _badge(
                        'VERIFIED SCHEDULE',
                        const Color(0xFFECFDF5),
                        const Color(0xFF065F46),
                        border: const Color(0xFFA7F3D0),
                      ),
                    if (isPortal)
                      _badge(
                        'LIVE PORTAL',
                        const Color(0xFFEFF6FF),
                        const Color(0xFF1E3A8A),
                        border: const Color(0xFF93C5FD),
                      ),
                    if (isFeatured)
                      _badge('FEATURED CLUB', Colors.amber.shade200, const Color(0xFF78350F)),
                    if (isFastFill)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFF59E0B)),
                    ),
                    child: const Text(
                      'FAST-FILL ALERT',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF92400E)),
                    ),
                  ),
                if (isMajor && !isPortal)
                      _badge('3–5 PT MAJOR CLUSTER', Colors.blue.shade100, const Color(0xFF1E3A8A)),
                  ],
                ),
                const Spacer(),
                if (dist != null && dist != 0)
                  Text(
                    '~$dist mi',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Colors.blueGrey),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              (event['title'] ?? '').toString(),
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
            ),
            Text(
              '${event['host_club']} • ${event['city_state']}',
              style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
            if (aiReason.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  aiReason,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
              ),
            ],
            const SizedBox(height: 7),
            ValueListenableBuilder<int>(
              valueListenable: EventReminderStore.instance.revision,
              builder: (_, _, _) {
                final bool watched = EventReminderStore.instance.isWatched(event);
                final String summary = EventReminderStore.instance.reminderSummary(event);
                return Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: watched ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: watched ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        watched ? Icons.notifications_active : Icons.notifications_none,
                        size: 15,
                        color: watched ? const Color(0xFFB45309) : Colors.blueGrey,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: watched ? const Color(0xFF78350F) : const Color(0xFF334155),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () async {
                          await EventReminderStore.instance.toggleWatchWithNotification(event);
                          final bool nowWatched = EventReminderStore.instance.isWatched(event);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                nowWatched
                                    ? 'Watching ${event['title'] ?? 'event'} — opening & closing reminders enabled'
                                    : 'Removed ${event['title'] ?? 'event'} from Watchlist',
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: watched ? const Color(0xFFFEF3C7) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: watched ? const Color(0xFFD97706) : const Color(0xFFCBD5E1),
                            ),
                          ),
                          child: Text(
                            watched ? 'Watching' : 'Watch',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: watched ? const Color(0xFF92400E) : const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            Row(
              children: [
                const Icon(Icons.event, size: 14, color: Colors.teal),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '${event['date_range']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                const Icon(Icons.timer_outlined, size: 14, color: Colors.deepOrange),
                const SizedBox(width: 4),
                Text(
                  '${event['closes_in']}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Colors.deepOrange),
                ),
              ],
            ),
            if (neededDogs.isNotEmpty || sports.isNotEmpty || visibleAlerts.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  ...neededDogs.map(
                    (dogName) => _badge(
                      'Needed: $dogName',
                      const Color(0xFFFEF3C7),
                      const Color(0xFF78350F),
                    ),
                  ),
                  ...sports.map(
                    (s) => _badge(
                      s.toUpperCase(),
                      const Color(0xFFF1F5F9),
                      const Color(0xFF334155),
                    ),
                  ),
                  ...visibleAlerts.map(
                    (alert) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.green.shade300),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified_user, size: 12, color: Colors.green.shade800),
                          const SizedBox(width: 4),
                          Text(
                            alert,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.green.shade900),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (extraAlertsCount > 0)
                    _badge('+$extraAlertsCount more judges', Colors.green.shade50, Colors.green.shade900),
                ],
              ),
            ],
            const Divider(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!isPortal) ...[
                  OutlinedButton.icon(
                    onPressed: onAddToSchedule,
                    icon: const Icon(Icons.add_task, size: 15),
                    label: const Text('Add to Schedule', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed: onOpenRegistration,
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: Text(
                    isPortal
                        ? 'Search on ${event['registration_site'] ?? 'Portal'}'
                        : 'Register (${event['registration_site'] ?? 'Online'})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}