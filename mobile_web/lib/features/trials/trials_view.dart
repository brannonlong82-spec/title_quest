import '../../core/utils/k9_haptics.dart';
import '../../core/widgets/k9_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import 'events_calendar_view.dart';
import 'event_reminders.dart';
import 'show_day_live_tab.dart';
import 'trial_event_card.dart';
import 'trials_search_toolbar.dart';

class TrialsView extends StatefulWidget {
  final TitleQuestApi api;
  final List<dynamic> dogs;
  final int? focusDogIdx;
  final int focusTrigger;
  final void Function({
    required int dogIndex,
    required String eventName,
    required String className,
    required String judgeName,
  }) onQuickLogFromSchedule;

  const TrialsView({
    super.key,
    required this.api,
    required this.dogs,
    this.focusDogIdx,
    this.focusTrigger = 0,
    required this.onQuickLogFromSchedule,
  });

  @override
  State<TrialsView> createState() => _TrialsViewState();
}

class _TrialsViewState extends State<TrialsView> {
  int _mode = 0; // 0 = Event Finder, 1 = Show Day Live, 2 = Calendar
  String _eventScope = 'needed'; // 'needed' or 'all'
  int _selectedFilterDogIdx = -1; // -1 = entire team, >= 0 = single dog
  String _selectedState = 'ALL';
  int _maxMiles = 250; // 0 = Any Distance

  final TextEditingController _originCtrl = TextEditingController(text: 'St. Louis, MO');
  double? _gpsLat;
  double? _gpsLng;
  bool _locating = false;

  bool _loading = true;
  bool _onlyWatched = false;
  String _statusMessage = 'Checking learned event sites & verifying live links...';

  List<JsonObj> _events = [];
  List<JsonObj> _groundingSources = [];
  List<JsonObj> _runs = [];
  List<String> _conflicts = [];
  final List<JsonObj> _proactiveAlerts = [];
  List<String> _lastSearchedSites = [];

  String _rosterSignature(List<dynamic> list) =>
      list.map((d) => '${d.id}:${d.callName}:${d.activeSport}:${d.targetCode}').join('|');

  Future<void> _recordPickedSites(JsonObj ev) async {
    final rawSites = ev['matched_by_sites'];
    if (rawSites is! List) return;
    for (final item in rawSites) {
      final dom = item.toString().trim();
      if (dom.isEmpty) continue;
      try {
        await widget.api.postJson('/trials/agent/feedback', {
          'domain': dom,
          'picked_event': true,
        });
      } catch (_) {}
    }
  }

  Future<void> _showLearnedSitesDialog() async {
    final urlCtrl = TextEditingController();
    final labelCtrl = TextEditingController();
    bool saving = false;
    String? errMsg;
    List<dynamic> sources = const [];

    try {
      final res = await widget.api.getJson('/trials/agent/sources');
      final list = res['sources'];
      if (list is List) sources = list;
    } catch (e) {
      errMsg = 'Could not load learned sites: $e';
    }

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Learned Event Sites'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Add trial, club, or superintendent websites. The agent searches each site individually, ranks top & regional sites higher, verifies live links, and merges duplicates.',
                    style: TextStyle(fontSize: 12.5, color: Colors.blueGrey),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: urlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Website URL or Domain (https://...)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: labelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Friendly Site Name (optional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  if (errMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errMsg!,
                      style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              if (urlCtrl.text.trim().isEmpty) {
                                setDlg(() => errMsg = 'Please enter a URL or domain.');
                                return;
                              }
                              setDlg(() {
                                saving = true;
                                errMsg = null;
                              });
                              try {
                                await widget.api.postJson('/trials/agent/sources', {
                                  'url': urlCtrl.text.trim(),
                                  'label': labelCtrl.text.trim(),
                                  'state_hint': _selectedState == 'ALL' ? '' : _selectedState,
                                });
                                final refreshed = await widget.api.getJson('/trials/agent/sources');
                                final list = refreshed['sources'];
                                setDlg(() {
                                  saving = false;
                                  if (list is List) sources = list;
                                  urlCtrl.clear();
                                  labelCtrl.clear();
                                });
                              } catch (e) {
                                setDlg(() {
                                  saving = false;
                                  errMsg = 'Failed to save site: $e';
                                });
                              }
                            },
                      icon: const Icon(Icons.add_circle_outline, size: 16),
                      label: Text(saving ? 'Saving...' : 'Save & Prioritize Site'),
                    ),
                  ),
                  if (sources.isNotEmpty) ...[
                    const Divider(height: 20),
                    const Text(
                      'Ranked Sites (Highest Trust First)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    ...sources.map((s) {
                      final m = s is Map ? s : const {};
                      final dom = (m['domain'] ?? '').toString();
                      final lbl = (m['label'] ?? dom).toString();
                      final st = (m['state_hint'] ?? '').toString();
                      final score = ((m['trust_score'] as num?)?.toDouble() ?? 1.0).toStringAsFixed(2);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                st.isNotEmpty ? '$lbl ($dom • $st)' : '$lbl ($dom)',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Trust $score',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFastFillAlertsBanner() {
    if (_proactiveAlerts.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt, size: 18, color: Color(0xFFD97706)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Fast-Fill & Goal Alerts (${_proactiveAlerts.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => EventReminderStore.instance.notifyAgentAlerts(_proactiveAlerts),
                child: const Text('Send Alert', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          ..._proactiveAlerts.take(3).map((al) {
            final title = (al['title'] ?? 'Event').toString();
            final reason = (al['reason'] ?? '').toString();
            final fastFill = al['is_fast_fill'] == true;
            final prefix = fastFill ? '[FAST-FILL] ' : '• ';
            final suffix = reason.isNotEmpty ? ' — $reason' : '';
            return Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$prefix$title$suffix',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF78350F)),
              ),
            );
          }),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.focusDogIdx != null &&
        widget.focusDogIdx! >= 0 &&
        widget.focusDogIdx! < widget.dogs.length) {
      _selectedFilterDogIdx = widget.focusDogIdx!;
    }
    _loadTrialsData();
  }

  @override
  void didUpdateWidget(covariant TrialsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    bool shouldReload = false;

    if (widget.focusTrigger != oldWidget.focusTrigger) {
      _mode = 0;
      _eventScope = 'needed';
      if (widget.focusDogIdx != null &&
          widget.focusDogIdx! >= 0 &&
          widget.focusDogIdx! < widget.dogs.length) {
        _selectedFilterDogIdx = widget.focusDogIdx!;
      } else {
        _selectedFilterDogIdx = -1;
      }
      shouldReload = true;
    }

    if (_rosterSignature(widget.dogs) != _rosterSignature(oldWidget.dogs)) {
      if (_selectedFilterDogIdx >= widget.dogs.length) {
        _selectedFilterDogIdx = -1;
      }
      shouldReload = true;
    }

    if (shouldReload) {
      _loadTrialsData();
    }
  }

  @override
  void dispose() {
    _originCtrl.dispose();
    super.dispose();
  }

  Future<void> _useCurrentGpsLocation() async {
    setState(() => _locating = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location services are disabled on this device.')),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location permission denied. Enable location in browser/device settings or enter a City/ZIP.'),
            ),
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      );

      if (mounted) {
        setState(() {
          _gpsLat = pos.latitude;
          _gpsLng = pos.longitude;
          _originCtrl.text = 'GPS (${pos.latitude.toStringAsFixed(2)}, ${pos.longitude.toStringAsFixed(2)})';
        });
        await _loadTrialsData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read GPS location: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  String _inferNeededSport(dynamic dog) {
    final rawSport = _normalizeSportKey((dog.activeSport ?? '').toString());
    if (rawSport.isNotEmpty) return rawSport;
    final code = (dog.targetCode ?? '').toString().toUpperCase().trim();
    if (code.startsWith('SW') || code.startsWith('SC') || code.startsWith('SI') || code.startsWith('SE') || code.startsWith('SB')) {
      return 'scent_work';
    }
    if (code.startsWith('NA') || code.startsWith('OA') || code.startsWith('AX') || code.startsWith('MX') || code.contains('MACH') || code.contains('JWW')) {
      return 'agility';
    }
    if (code.startsWith('RN') || code.startsWith('RI') || code.startsWith('RA') || code.startsWith('RE') || code.startsWith('RM') || code.contains('RACH')) {
      return 'rally';
    }
    if (code.startsWith('CD') || code.startsWith('UD') || code.contains('OTCH')) {
      return 'obedience';
    }
    if (code.contains('CAT')) return 'fast_cat';
    if (code.startsWith('THD')) return 'therapy';
    return 'conformation';
  }

  List<String> _collectNeededSportsForQuery() {
    if (_eventScope != 'needed') return const [];
    final targetDogs = (_selectedFilterDogIdx >= 0 && _selectedFilterDogIdx < widget.dogs.length)
        ? [widget.dogs[_selectedFilterDogIdx]]
        : widget.dogs;
    final sports = <String>{};
    for (final d in targetDogs) {
      final sp = _inferNeededSport(d);
      if (sp.isNotEmpty) sports.add(sp);
    }
    return sports.toList();
  }

  List<String> _computeRealNeededDogs(JsonObj ev) {
    final targetDogs = (_selectedFilterDogIdx >= 0 && _selectedFilterDogIdx < widget.dogs.length)
        ? [widget.dogs[_selectedFilterDogIdx]]
        : widget.dogs;
    if (targetDogs.isEmpty) return const [];

    final sports = ((ev['sports_offered'] as List<dynamic>?) ?? [])
        .map((s) => _normalizeSportKey(s.toString()))
        .where((s) => s.isNotEmpty)
        .toSet();

    final matched = <String>[];
    final seen = <String>{};
    for (final d in targetDogs) {
      final name = ((d.callName ?? '').toString()).trim();
      if (name.isEmpty) continue;
      final dogSport = _inferNeededSport(d);
      final label = '$name (${d.targetCode})';
      if (!seen.contains(label) && (sports.isEmpty || sports.contains(dogSport))) {
        seen.add(label);
        matched.add(label);
      }
    }
    return matched;
  }

  Future<void> _showAddEventFromUrlDialog() async {
    final urlCtrl = TextEditingController();
    bool submitting = false;
    String? errMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Add Event From Website'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste a trial, premium, or club page URL and AI will create an event card and teach the agent this domain.',
                style: TextStyle(fontSize: 12.5, color: Colors.blueGrey),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Event Website URL (https://...)',
                  hintText: 'https://...',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (errMsg != null) ...[
                const SizedBox(height: 8),
                Text(errMsg!, style: TextStyle(fontSize: 12, color: Colors.red.shade700)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: submitting
                  ? null
                  : () async {
                      final raw = urlCtrl.text.trim();
                      if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
                        setDlgState(() => errMsg = 'Enter a valid http:// or https:// link.');
                        return;
                      }
                      setDlgState(() {
                        submitting = true;
                        errMsg = null;
                      });
                      try {
                        // Also teach the Smart Event Agent about this domain
                        try {
                          await widget.api.postJson('/trials/agent/sources', {
                            'url': raw,
                            'state_hint': _selectedState == 'ALL' ? '' : _selectedState,
                          });
                        } catch (_) {}

                        final res = await widget.api.postJson('/trials/from-url', {
                          'url': raw,
                          'origin_location': _originCtrl.text.trim(),
                          'state': _selectedState,
                        });
                        final ev = (res['event'] as Map?)?.cast<String, dynamic>();
                        if (ev != null && mounted) {
                          setState(() {
                            _events = [ev, ..._events];
                          });
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          final addedTitle = (ev?['title'] ?? 'Event').toString();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Added "$addedTitle" & learned website')),
                          );
                        }
                      } catch (e) {
                        setDlgState(() {
                          submitting = false;
                          errMsg = 'Could not create event from URL: $e';
                        });
                      }
                    },
              icon: submitting
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_awesome, size: 16),
              label: Text(submitting ? 'Creating...' : 'Create Event'),
            ),
          ],
        ),
      ),
    );
  }

  List<JsonObj> _serializeDogsForAI() {
    final targetDogs = (_selectedFilterDogIdx >= 0 && _selectedFilterDogIdx < widget.dogs.length)
        ? [widget.dogs[_selectedFilterDogIdx]]
        : widget.dogs;

    return targetDogs.map<JsonObj>((d) {
      return {
        'call_name': (d.callName ?? '').toString(),
        'breed': (d.breed ?? '').toString(),
        'active_sport': (d.activeSport ?? '').toString(),
        'target_code': (d.targetCode ?? '').toString(),
        'earned': d.earned as int,
        'required': d.requiredCount as int,
        'majors_earned': d.majorsEarned as int,
        'seen_judges': (d.judges as List<dynamic>).map((j) => j.toString()).toList(),
      };
    }).toList();
  }

  Future<void> _loadTrialsData() async {
    setState(() => _loading = true);
    try {
      final serializedDogs = _serializeDogsForAI();
      final neededSports = _collectNeededSportsForQuery();
      JsonObj? agentRes;

      try {
        agentRes = await widget.api.postJson('/trials/agent/search', {
          'origin_location': _originCtrl.text.trim(),
          'state': _selectedState == 'ALL' ? '' : _selectedState,
          'max_miles': _maxMiles,
          'scope': _eventScope,
          'sports_needed': neededSports,
          'dogs': serializedDogs,
          'max_sites': 6,
          'auto_sync_calendar': true,
        });
      } catch (_) {}

      final sched = await widget.api.fetchShowSchedule();
      List<JsonObj> loadedEvents = [];
      List<JsonObj> loadedSources = [];
      String nextStatus = '';

      if (agentRes != null && (agentRes['events'] is List) && (agentRes['events'] as List).isNotEmpty) {
        loadedEvents = (agentRes['events'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();

        final alertsRaw = agentRes['proactive_alerts'];
        final parsedAlerts = alertsRaw is List
            ? alertsRaw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
            : const <Map<String, dynamic>>[];
        _proactiveAlerts
          ..clear()
          ..addAll(parsedAlerts);

        final fastFillAlerts = parsedAlerts.where((a) => a['is_fast_fill'] == true).toList();
        if (fastFillAlerts.isNotEmpty) {
          EventReminderStore.instance.notifyAgentAlerts(fastFillAlerts);
        }

        final reportsRaw = agentRes['site_reports'];
        if (reportsRaw is List) {
          _lastSearchedSites = reportsRaw
              .whereType<Map>()
              .map((m) => (m['domain'] ?? '').toString().trim())
              .where((dom) => dom.isNotEmpty)
              .toList();
          loadedSources = reportsRaw
              .whereType<Map>()
              .map((m) {
                final dom = (m['domain'] ?? '').toString().trim();
                final lbl = (m['label'] ?? dom).toString();
                return <String, dynamic>{
                  'title': lbl,
                  'url': dom.startsWith('http') ? dom : 'https://$dom',
                };
              })
              .toList();
        }

        final sitesCount = (agentRes['sites_searched'] as num?)?.toInt() ?? _lastSearchedSites.length;
        final dupsMerged = (agentRes['duplicates_merged'] as num?)?.toInt() ?? 0;
        final deadFiltered = (agentRes['dead_links_filtered'] as num?)?.toInt() ?? 0;
        nextStatus =
            'Searched $sitesCount learned sites • ${loadedEvents.length} verified events ($dupsMerged dups merged, $deadFiltered dead filtered)';
      } else {
        final sportFilter = (_eventScope == 'needed' &&
                _selectedFilterDogIdx >= 0 &&
                _selectedFilterDogIdx < widget.dogs.length)
            ? (widget.dogs[_selectedFilterDogIdx].activeSport ?? '').toString()
            : null;

        final aiRes = await widget.api.aiDiscoverTrials(
          originLocation: _originCtrl.text.trim(),
          userLat: _gpsLat,
          userLng: _gpsLng,
          state: _selectedState == 'ALL' ? '' : _selectedState,
          maxMiles: _maxMiles,
          scope: _eventScope,
          sport: sportFilter,
          dogs: serializedDogs,
        );
        _proactiveAlerts.clear();
        nextStatus = (aiRes['status_message'] ?? '').toString();
        loadedEvents = (aiRes['events'] as List<dynamic>? ?? []).cast<JsonObj>();
        loadedSources = (aiRes['grounding_sources'] as List<dynamic>? ?? []).cast<JsonObj>();
      }

      var mergedRuns = (sched['runs'] as List<dynamic>? ?? []).cast<JsonObj>();
      final calAdditionsRaw = agentRes?['calendar_additions'];
      if (calAdditionsRaw is List && calAdditionsRaw.isNotEmpty) {
        final existingNames = mergedRuns.map((r) => (r['event_name'] ?? '').toString().toLowerCase()).toSet();
        final newCalItems = calAdditionsRaw
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .where((m) => !existingNames.contains((m['event_name'] ?? '').toString().toLowerCase()))
            .toList();
        mergedRuns = [...mergedRuns, ...newCalItems];
      }

      if (mounted) {
        setState(() {
          _statusMessage = nextStatus;
          _events = loadedEvents;
          _groundingSources = loadedSources;
          _runs = mergedRuns;
          _conflicts = (sched['conflicts'] as List<dynamic>? ?? []).cast<String>();
        });
      }
    } catch (_) {
      if (mounted) {
        _proactiveAlerts.clear();
        setState(() {
          _statusMessage = 'Offline mode • Showing direct official event portals';
          _events = buildOfflinePortalEvents(_originCtrl.text, _selectedState);
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _normalizeSportKey(String raw) {
    final s = raw.toLowerCase().trim().replaceAll(RegExp(r'[\s-]+'), '_');
    if (s.contains('scent')) return 'scent_work';
    if (s.contains('agil')) return 'agility';
    if (s.contains('rally')) return 'rally';
    if (s.contains('obed')) return 'obedience';
    if (s.contains('conf') || s.contains('show')) return 'conformation';
    if (s.contains('fast_cat') || s.contains('coursing')) return 'fast_cat';
    if (s.contains('therap')) return 'therapy';
    return s;
  }

  List<String> _findUnseenJudgeAlerts(JsonObj event) {
    final judges = (event['judges'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final sports = (event['sports_offered'] as List<dynamic>? ?? []).map((e) => e.toString().toLowerCase()).toList();
    final alerts = <String>[];

    for (final dog in widget.dogs) {
      if (!sports.contains((dog.activeSport ?? '').toString().toLowerCase())) continue;
      final seen = (dog.judges as List<dynamic>).map((j) => j.toString().toLowerCase()).toSet();
      for (final j in judges) {
        if (j.isNotEmpty && !seen.contains(j.toLowerCase())) {
          alerts.add('Unseen Judge $j • ${dog.callName}');
          break;
        }
      }
    }
    return alerts;
  }

  Future<void> _openRegistrationLink(JsonObj ev) async {
    await _recordPickedSites(ev);
    final rawUrl = (ev['registration_url'] ?? 'https://webapps.akc.org/event-search/').toString().trim();
    final uri = Uri.tryParse(rawUrl.startsWith('http') ? rawUrl : 'https://$rawUrl');
    if (uri == null) return;

    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $rawUrl')),
      );
    }
  }

  Future<void> _addEventToSchedule(JsonObj ev) async {
    await _recordPickedSites(ev);
    final targetDog = (_selectedFilterDogIdx >= 0 && _selectedFilterDogIdx < widget.dogs.length)
        ? widget.dogs[_selectedFilterDogIdx]
        : (widget.dogs.isNotEmpty ? widget.dogs.first : null);

    if (targetDog != null) {
      final judges = (ev['judges'] as List<dynamic>? ?? []);
      final firstJudge = judges.isNotEmpty ? judges.first.toString() : 'TBA';

      await widget.api.saveScheduledRun({
        'event_name': (ev['title'] ?? 'Upcoming Show').toString(),
        'day_label': (ev['date_range'] ?? 'Upcoming').toString(),
        'ring_number': 'Ring TBA',
        'time_display': '9:00 AM',
        'minutes_from_mid': 540,
        'dog_id': targetDog.id,
        'dog_name': targetDog.callName,
        'armband': '#TBA',
        'sport': targetDog.activeSport,
        'class_name': 'Entered Class',
        'judge_name': firstJudge,
        'dogs_ahead': 0,
        'assigned_handler': 'Me',
      });
      await _loadTrialsData();
    }

    if (mounted) {
      final addedTitle = (ev['title'] ?? 'Event').toString();
      setState(() => _mode = 1);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added "$addedTitle" to Show Day Live!')),
      );
    }
  }

  Future<void> _cycleHandler(JsonObj run) async {
    K9Haptics.impact();
    const handlers = ['Me', 'Co-Owner', 'Agent / Trainer'];
    final curr = (run['assigned_handler'] ?? 'Me').toString();
    final next = handlers[(handlers.indexOf(curr) + 1) % handlers.length];

    final updated = JsonObj.from(run)..['assigned_handler'] = next;
    await widget.api.saveScheduledRun(updated);
    await _loadTrialsData();

    if (mounted) {
      final dogName = (run['dog_name'] ?? 'Dog').toString();
      final ringNum = (run['ring_number'] ?? 'Ring').toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Assigned $dogName ($ringNum) to: $next')),
      );
    }
  }

  Widget _buildCalendarTab() {
    return EventsCalendarView(
      events: _events,
      scheduledRuns: _runs,
      dogs: widget.dogs,
      onOpenEvent: (ev) async {
        final bool isPortal = ev['data_source'] == 'live_portal_link';
        if (isPortal) {
          await _openRegistrationLink(ev);
        } else {
          await _addEventToSchedule(ev);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final learnedLabel = _lastSearchedSites.isNotEmpty
        ? 'Learned Sites (${_lastSearchedSites.length})'
        : 'Learned Sites';

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: [
                  SegmentedButton<int>(
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    segments: [
                      const ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.travel_explore, size: 16),
                        label: Text('Event Finder'),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: const Icon(Icons.schedule, size: 16),
                        label: Text(_conflicts.isNotEmpty ? 'Show Day (${_conflicts.length})' : 'Show Day Live'),
                      ),
                      const ButtonSegment(
                        value: 2,
                        icon: Icon(Icons.calendar_month, size: 16),
                        label: Text('Calendar'),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) {
                      K9Haptics.tap();
                      setState(() => _mode = s.first);
                    },
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _showLearnedSitesDialog,
                    icon: const Icon(Icons.travel_explore, size: 16),
                    label: Text(
                      learnedLabel,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_mode == 0)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.verified_outlined, size: 14, color: Color(0xFF1E3A8A)),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _statusMessage,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1E3A8A),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _mode == 0
                  ? _buildDiscoverFeed()
                  : (_mode == 1
                      ? ShowDayLiveTab(
                          runs: _runs,
                          conflicts: _conflicts,
                          dogs: widget.dogs,
                          onCycleHandler: _cycleHandler,
                          onQuickLogFromSchedule: widget.onQuickLogFromSchedule,
                        )
                      : _buildCalendarTab()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscoverFeed() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 660;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
            _buildFastFillAlertsBanner(),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ValueListenableBuilder<int>(
                    valueListenable: EventReminderStore.instance.revision,
                    builder: (_, _, _) => FilterChip(
                      avatar: Icon(
                        _onlyWatched ? Icons.notifications_active : Icons.notifications_none,
                        size: 16,
                      ),
                      label: Text('Watched (${EventReminderStore.instance.watchedCount})'),
                      selected: _onlyWatched,
                      onSelected: (bool v) => setState(() => _onlyWatched = v),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showAddEventFromUrlDialog,
                    icon: const Icon(Icons.add_link, size: 16),
                    label: const Text('Add Event From URL', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            TrialsSearchToolbar(
              isWide: isWide,
              eventScope: _eventScope,
              selectedFilterDogIdx: _selectedFilterDogIdx,
              dogs: widget.dogs,
              originCtrl: _originCtrl,
              gpsActive: _gpsLat != null,
              locating: _locating,
              selectedState: _selectedState,
              maxMiles: _maxMiles,
              loading: _loading,
              onSelectNeededAll: () {
                setState(() {
                  _eventScope = 'needed';
                  _selectedFilterDogIdx = -1;
                });
                _loadTrialsData();
              },
              onSelectAllEvents: () {
                setState(() {
                  _eventScope = 'all';
                  _selectedFilterDogIdx = -1;
                });
                _loadTrialsData();
              },
              onSelectDogIdx: (i) {
                setState(() {
                  _eventScope = 'needed';
                  _selectedFilterDogIdx = i;
                });
                _loadTrialsData();
              },
              onOriginChanged: () {
                if (_gpsLat != null || _gpsLng != null) {
                  setState(() {
                    _gpsLat = null;
                    _gpsLng = null;
                  });
                }
              },
              onUseGpsLocation: _useCurrentGpsLocation,
              onStateChanged: (val) {
                setState(() => _selectedState = val);
                _loadTrialsData();
              },
              onMaxMilesChanged: (val) {
                setState(() => _maxMiles = val);
                _loadTrialsData();
              },
              onSearch: _loadTrialsData,
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text(
                        'Searching learned event sites individually & verifying links...',
                        style: TextStyle(fontSize: 13, color: Colors.blueGrey, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              )
            else if (_events.isEmpty)
              K9EmptyState(
                type: K9EmptyIllustrationType.trials,
                title: 'No Matching Trials in This Radius',
                subtitle: 'Expand Radius to "Any Distance", switch State to "All States", or add a regional website under Learned Sites.',
                primaryLabel: 'Reset Search Filters',
                onPrimaryPressed: () {
                  setState(() {
                    _selectedState = 'ALL';
                    _maxMiles = 0;
                    _eventScope = 'all';
                  });
                  _loadTrialsData();
                },
              )
            else
              ..._events.where((ev) => !_onlyWatched || EventReminderStore.instance.isWatched(ev)).map(
                (ev) => TrialEventCard(
                  event: JsonObj.from(ev)..['needed_for_dogs'] = _computeRealNeededDogs(ev),
                  unseenAlerts: _findUnseenJudgeAlerts(ev),
                  onAddToSchedule: () => _addEventToSchedule(ev),
                  onOpenRegistration: () => _openRegistrationLink(ev),
                ),
              ),
            if (_groundingSources.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Verified Event Sources:',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _groundingSources.take(6).map((src) {
                  final title = (src['title'] ?? 'Event Source').toString();
                  final url = (src['url'] ?? '').toString();
                  return ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.link, size: 14),
                    label: Text(title, style: const TextStyle(fontSize: 11)),
                    onPressed: () async {
                      final u = Uri.tryParse(url);
                      if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
                    },
                  );
                }).toList(),
              ),
            ],
          ],
        );
      },
    );
  }
}