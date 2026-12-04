import 'package:flutter/material.dart';
import '../../core/api_client.dart';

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

  @override
  Widget build(BuildContext context) {
    final isMajor = event['is_major_cluster'] == true;
    final isFeatured = event['is_featured_sponsor'] == true;
    final isPortal = event['data_source'] == 'live_portal_link';
    final isVerifiedDb = event['data_source'] == 'verified_db';
    final aiReason = (event['ai_match_reason'] ?? '').toString();
    final sports = (event['sports_offered'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final neededDogs = (event['needed_for_dogs'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final dist = event['distance_miles'];

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (isVerifiedDb)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Text(
                      'VERIFIED SCHEDULE',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                    ),
                  ),
                if (isPortal)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF93C5FD)),
                    ),
                    child: const Text(
                      'LIVE PORTAL',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A)),
                    ),
                  ),
                if (isFeatured)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: Colors.amber.shade200, borderRadius: BorderRadius.circular(6)),
                    child: const Text('FEATURED CLUB', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                if (isMajor && !isPortal)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: Colors.blue.shade100, borderRadius: BorderRadius.circular(6)),
                    child: const Text(
                      '3–5 PT MAJOR CLUSTER',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
                    ),
                  ),
                const Spacer(),
                if (dist != null && dist != 0)
                  Text(
                    '~$dist mi',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blueGrey),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text((event['title'] ?? '').toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              '${event['host_club']} • ${event['city_state']}',
              style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
            if (aiReason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  aiReason,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.event, size: 15, color: Colors.teal),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '${event['date_range']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                const Icon(Icons.timer_outlined, size: 15, color: Colors.deepOrange),
                const SizedBox(width: 4),
                Text(
                  '${event['closes_in']}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.deepOrange),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...neededDogs.map(
                  (dogName) => Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: const Color(0xFFFEF3C7),
                    label: Text(
                      'Needed: $dogName',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                ...sports.map(
                  (s) => Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(s.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
                ...unseenAlerts.map(
                  (alert) => Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: Colors.green.shade100,
                    avatar: const Icon(Icons.verified_user, size: 14, color: Colors.green),
                    label: Text(
                      alert,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!isPortal) ...[
                  OutlinedButton.icon(
                    onPressed: onAddToSchedule,
                    icon: const Icon(Icons.add_task, size: 16),
                    label: const Text('Add to Schedule', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed: onOpenRegistration,
                  icon: const Icon(Icons.open_in_new, size: 16),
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