import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';

class TrialsView extends StatefulWidget {
  final TitleQuestApi api;
  final List<dynamic> dogs;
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
    required this.onQuickLogFromSchedule,
  });

  @override
  State<TrialsView> createState() => _TrialsViewState();
}

class _TrialsViewState extends State<TrialsView> {
  int _mode = 0; // 0 = Event Finder, 1 = Show Day Live
  String _eventScope = 'needed'; // 'needed' or 'all'
  int _selectedFilterDogIdx = -1; // -1 = entire team, >= 0 = single dog
  String _selectedState = 'ALL';
  int _maxMiles = 250; // 0 = Any Distance

  final TextEditingController _originCtrl = TextEditingController(text: 'St. Louis, MO');
  double? _gpsLat;
  double? _gpsLng;
  bool _locating = false;

  bool _loading = true;
  String _statusMessage = 'Checking verified schedules & live portals...';

  List<JsonObj> _events = [];
  List<JsonObj> _groundingSources = [];
  List<JsonObj> _runs = [];
  List<String> _conflicts = [];

  static const List<String> _usStates = [
    'ALL',
    'AL', 'AK', 'AZ', 'AR', 'CA', 'CO', 'CT', 'DE', 'FL', 'GA',
    'HI', 'ID', 'IL', 'IN', 'IA', 'KS', 'KY', 'LA', 'ME', 'MD',
    'MA', 'MI', 'MN', 'MS', 'MO', 'MT', 'NE', 'NV', 'NH', 'NJ',
    'NM', 'NY', 'NC', 'ND', 'OH', 'OK', 'OR', 'PA', 'RI', 'SC',
    'SD', 'TN', 'TX', 'UT', 'VT', 'VA', 'WA', 'WV', 'WI', 'WY',
  ];

  static const Map<int, String> _distanceOptions = {
    0: 'Any Distance',
    25: '25 mi',
    50: '50 mi',
    100: '100 mi',
    250: '250 mi',
    500: '500 mi',
  };

  @override
  void initState() {
    super.initState();
    _loadTrialsData();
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

  List<JsonObj> _serializeDogsForAI() {
    final targetDogs = (_selectedFilterDogIdx >= 0 && _selectedFilterDogIdx < widget.dogs.length)
        ? [widget.dogs[_selectedFilterDogIdx]]
        : widget.dogs;

    return targetDogs.map<JsonObj>((d) {
      return {
        'call_name': d.callName.toString(),
        'breed': d.breed.toString(),
        'active_sport': d.activeSport.toString(),
        'target_code': d.targetCode.toString(),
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
      final sportFilter = (_eventScope == 'needed' &&
              _selectedFilterDogIdx >= 0 &&
              _selectedFilterDogIdx < widget.dogs.length)
          ? widget.dogs[_selectedFilterDogIdx].activeSport.toString()
          : null;

      final aiRes = await widget.api.aiDiscoverTrials(
        originLocation: _originCtrl.text.trim(),
        userLat: _gpsLat,
        userLng: _gpsLng,
        state: _selectedState == 'ALL' ? '' : _selectedState,
        maxMiles: _maxMiles,
        scope: _eventScope,
        sport: sportFilter,
        dogs: _serializeDogsForAI(),
      );
      final sched = await widget.api.fetchShowSchedule();

      if (mounted) {
        setState(() {
          _statusMessage = (aiRes['status_message'] ?? '').toString();
          _events = (aiRes['events'] as List<dynamic>? ?? []).cast<JsonObj>();
          _groundingSources = (aiRes['grounding_sources'] as List<dynamic>? ?? []).cast<JsonObj>();
          _runs = (sched['runs'] as List<dynamic>? ?? []).cast<JsonObj>();
          _conflicts = (sched['conflicts'] as List<dynamic>? ?? []).cast<String>();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Offline mode • Showing direct official event portals';
          _events = [
            {
              'id': 'live-akc-portal',
              'title': 'Live AKC Event Search',
              'host_club': 'American Kennel Club Official Calendar',
              'city_state': _originCtrl.text.trim().isEmpty ? 'United States' : _originCtrl.text.trim(),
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
              'city_state': _selectedState == 'ALL' ? 'All States' : _selectedState,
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
              'city_state': _originCtrl.text.trim().isEmpty ? 'United States' : _originCtrl.text.trim(),
              'date_range': 'Live Opening & Closing Dates',
              'closes_in': 'Real-Time Entry Status',
              'sports_offered': ['agility', 'rally', 'obedience', 'scent_work'],
              'ai_match_reason': 'Direct PerfDog search index for Agility, Rally, Obedience, Scent Work, and Hunt Tests.',
              'registration_site': 'PerfDog.com',
              'registration_url': 'https://app.perfdog.com/events',
              'data_source': 'live_portal_link',
            },
          ];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> _findUnseenJudgeAlerts(JsonObj event) {
    final judges = (event['judges'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final sports = (event['sports_offered'] as List<dynamic>? ?? []).map((e) => e.toString().toLowerCase()).toList();
    final alerts = <String>[];

    for (final dog in widget.dogs) {
      if (!sports.contains(dog.activeSport.toString().toLowerCase())) continue;
      final seen = (dog.judges as List<dynamic>).map((j) => j.toString().toLowerCase()).toSet();
      for (final j in judges) {
        if (j.isNotEmpty && !seen.contains(j.toLowerCase())) {
          alerts.add('Unseen Judge $j for ${dog.callName} (${dog.targetCode})');
          break;
        }
      }
    }
    return alerts;
  }

  Future<void> _openRegistrationLink(JsonObj ev) async {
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
      setState(() => _mode = 1);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added "${ev['title']}" to Show Day Live!')),
      );
    }
  }

  Future<void> _cycleHandler(JsonObj run) async {
    const handlers = ['Me', 'Co-Owner', 'Agent / Trainer'];
    final curr = (run['assigned_handler'] ?? 'Me').toString();
    final next = handlers[(handlers.indexOf(curr) + 1) % handlers.length];

    final updated = JsonObj.from(run)..['assigned_handler'] = next;
    await widget.api.saveScheduledRun(updated);
    await _loadTrialsData();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Assigned ${run['dog_name']} (${run['ring_number']}) to: $next')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          children: [
            // Sleek Compact Mode Header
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
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() => _mode = s.first),
                  ),
                  const Spacer(),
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
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1E3A8A)),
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
              child: _mode == 0 ? _buildDiscoverFeed() : _buildShowDayLive(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchToolbar(bool isWide) {
    final bool gpsActive = _gpsLat != null;

    final locationField = TextField(
      controller: _originCtrl,
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      onChanged: (_) {
        if (_gpsLat != null || _gpsLng != null) {
          setState(() {
            _gpsLat = null;
            _gpsLng = null;
          });
        }
      },
      onSubmitted: (_) => _loadTrialsData(),
      decoration: InputDecoration(
        labelText: 'Origin City, State or ZIP',
        labelStyle: const TextStyle(fontSize: 12),
        prefixIcon: Icon(
          gpsActive ? Icons.gps_fixed : Icons.place_outlined,
          size: 18,
          color: gpsActive ? const Color(0xFF059669) : const Color(0xFF475569),
        ),
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: gpsActive ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
              foregroundColor: gpsActive ? const Color(0xFF065F46) : const Color(0xFF1E3A8A),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: _locating ? null : _useCurrentGpsLocation,
            icon: _locating
                ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(gpsActive ? Icons.check_circle : Icons.my_location, size: 14),
            label: Text(
              _locating ? 'Locating...' : (gpsActive ? 'GPS Active' : 'Use My Location'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        suffixIconConstraints: const BoxConstraints(minHeight: 32),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        isDense: true,
      ),
    );

    final stateDropdown = InputDecorator(
      decoration: InputDecoration(
        labelText: 'State',
        labelStyle: const TextStyle(fontSize: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        isDense: true,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedState,
          isDense: true,
          isExpanded: true,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
          items: _usStates
              .map((st) => DropdownMenuItem(
                    value: st,
                    child: Text(st == 'ALL' ? 'All States' : st),
                  ))
              .toList(),
          onChanged: (val) {
            if (val == null) return;
            setState(() => _selectedState = val);
            _loadTrialsData();
          },
        ),
      ),
    );

    final distanceDropdown = InputDecorator(
      decoration: InputDecoration(
        labelText: 'Radius',
        labelStyle: const TextStyle(fontSize: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        isDense: true,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _maxMiles,
          isDense: true,
          isExpanded: true,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
          items: _distanceOptions.entries
              .map((e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value),
                  ))
              .toList(),
          onChanged: (val) {
            if (val == null) return;
            setState(() => _maxMiles = val);
            _loadTrialsData();
          },
        ),
      ),
    );

    final searchButton = SizedBox(
      height: 42,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: _loading ? null : _loadTrialsData,
        icon: _loading
            ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.search, size: 18),
        label: Text(_loading ? 'Searching' : 'Search', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Filter Pill Strip: Needed vs All + Roster Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.track_changes, size: 15),
                  label: const Text('Needed for Goals', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  selected: _eventScope == 'needed' && _selectedFilterDogIdx == -1,
                  onSelected: (_) {
                    setState(() {
                      _eventScope = 'needed';
                      _selectedFilterDogIdx = -1;
                    });
                    _loadTrialsData();
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.public, size: 15),
                  label: const Text('All Events', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  selected: _eventScope == 'all',
                  onSelected: (_) {
                    setState(() {
                      _eventScope = 'all';
                      _selectedFilterDogIdx = -1;
                    });
                    _loadTrialsData();
                  },
                ),
                if (widget.dogs.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Container(width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                  const SizedBox(width: 10),
                  ...List.generate(widget.dogs.length, (i) {
                    final d = widget.dogs[i];
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('${d.callName} • ${d.targetCode}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        selected: _eventScope == 'needed' && _selectedFilterDogIdx == i,
                        onSelected: (_) {
                          setState(() {
                            _eventScope = 'needed';
                            _selectedFilterDogIdx = i;
                          });
                          _loadTrialsData();
                        },
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Unified Proportional Search Row (Responsive Desktop vs Mobile)
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 5, child: locationField),
                const SizedBox(width: 8),
                SizedBox(width: 120, child: stateDropdown),
                const SizedBox(width: 8),
                SizedBox(width: 135, child: distanceDropdown),
                const SizedBox(width: 8),
                searchButton,
              ],
            )
          else
            Column(
              children: [
                locationField,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(flex: 3, child: stateDropdown),
                    const SizedBox(width: 8),
                    Expanded(flex: 3, child: distanceDropdown),
                    const SizedBox(width: 8),
                    searchButton,
                  ],
                ),
              ],
            ),
        ],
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
            _buildSearchToolbar(isWide),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text(
                        'Checking verified schedules & live portals...',
                        style: TextStyle(fontSize: 13, color: Colors.blueGrey, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              )
            else if (_events.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.travel_explore, size: 36, color: Colors.blueGrey),
                    const SizedBox(height: 8),
                    const Text(
                      'No matching events within those filters.',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Try expanding Radius to "Any Distance", switching State to "All States", or selecting "All Events".',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _selectedState = 'ALL';
                          _maxMiles = 0;
                          _eventScope = 'all';
                        });
                        _loadTrialsData();
                      },
                      child: const Text('Reset Filters'),
                    ),
                  ],
                ),
              )
            else
              ..._events.map((ev) {
                final unseenAlerts = _findUnseenJudgeAlerts(ev);
                final isMajor = ev['is_major_cluster'] == true;
                final isFeatured = ev['is_featured_sponsor'] == true;
                final isPortal = ev['data_source'] == 'live_portal_link';
                final isVerifiedDb = ev['data_source'] == 'verified_db';
                final aiReason = (ev['ai_match_reason'] ?? '').toString();
                final sports = (ev['sports_offered'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
                final neededDogs = (ev['needed_for_dogs'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
                final dist = ev['distance_miles'];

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
                        Text((ev['title'] ?? '').toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(
                          '${ev['host_club']} • ${ev['city_state']}',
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
                                '${ev['date_range']}',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                              ),
                            ),
                            const Icon(Icons.timer_outlined, size: 15, color: Colors.deepOrange),
                            const SizedBox(width: 4),
                            Text(
                              '${ev['closes_in']}',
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
                                onPressed: () => _addEventToSchedule(ev),
                                icon: const Icon(Icons.add_task, size: 16),
                                label: const Text('Add to Schedule', style: TextStyle(fontSize: 12)),
                              ),
                              const SizedBox(width: 8),
                            ],
                            FilledButton.icon(
                              onPressed: () => _openRegistrationLink(ev),
                              icon: const Icon(Icons.open_in_new, size: 16),
                              label: Text(
                                isPortal
                                    ? 'Search on ${ev['registration_site'] ?? 'Portal'}'
                                    : 'Register (${ev['registration_site'] ?? 'Online'})',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),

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
                children: _groundingSources.take(5).map((src) {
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

  Widget _buildShowDayLive() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        if (_conflicts.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.amber.shade100,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.shade700, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
                    const SizedBox(width: 8),
                    Text(
                      'Ring-Time Overlap Detected (${_conflicts.length})',
                      style: TextStyle(fontWeight: FontWeight.w900, color: Colors.amber.shade900),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ..._conflicts.map((c) => Text('• $c', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
              ],
            ),
          )
        else
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade300),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green, size: 20),
                SizedBox(width: 8),
                Text('Zero ring conflicts! All gate times clear.', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ],
            ),
          ),
        ..._runs.map((run) {
          final handler = (run['assigned_handler'] ?? 'Me').toString();
          final dogsAhead = run['dogs_ahead'] ?? 0;
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E3A8A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${run['time_display']} • ${run['ring_number']}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${run['dog_name']} (${run['armband']})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.person, size: 14),
                        label: Text(handler, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: () => _cycleHandler(run),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${run['event_name']} • ${run['class_name']} • Judge ${run['judge_name']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Run Order: $dogsAhead dogs ahead of you', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          final idx = widget.dogs.indexWhere((d) => d.id == run['dog_id']);
                          widget.onQuickLogFromSchedule(
                            dogIndex: idx >= 0 ? idx : 0,
                            eventName: (run['event_name'] ?? 'Upcoming Show').toString(),
                            className: (run['class_name'] ?? 'Open Class').toString(),
                            judgeName: (run['judge_name'] ?? 'TBA').toString(),
                          );
                        },
                        icon: const Icon(Icons.edit_note, size: 18),
                        label: const Text('Log Run'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}