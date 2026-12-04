import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';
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
  int _mode = 0; // 0 = Find Events (AI Discovery), 1 = Show Day Live
  String _eventScope = 'needed'; // 'needed' or 'all'
  int _selectedFilterDogIdx = -1; // -1 = entire team, >= 0 = single dog
  String _selectedState = 'ALL';
  int _maxMiles = 250; // 0 = Any Distance

  final TextEditingController _originCtrl = TextEditingController(text: 'St. Louis, MO');
  double? _gpsLat;
  double? _gpsLng;
  bool _locating = false;

  bool _loading = true;
  bool _aiPowered = false;
  String _statusMessage = 'Analyzing needed events for your roster...';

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
    25: 'Within 25 mi',
    50: 'Within 50 mi',
    100: 'Within 100 mi',
    250: 'Within 250 mi',
    500: 'Within 500 mi',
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
              content: Text('Location permission denied. Allow location access in browser/device settings or enter a City/ZIP.'),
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
          _originCtrl.text = 'Current GPS (${pos.latitude.toStringAsFixed(2)}, ${pos.longitude.toStringAsFixed(2)})';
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
          _aiPowered = aiRes['ai_powered'] == true;
          _statusMessage = (aiRes['status_message'] ?? '').toString();
          _events = (aiRes['events'] as List<dynamic>? ?? []).cast<JsonObj>();
          _groundingSources = (aiRes['grounding_sources'] as List<dynamic>? ?? []).cast<JsonObj>();
          _runs = (sched['runs'] as List<dynamic>? ?? []).cast<JsonObj>();
          _conflicts = (sched['conflicts'] as List<dynamic>? ?? []).cast<String>();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Offline / Local Events Mode');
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: [
                const ButtonSegment(value: 0, icon: Icon(Icons.auto_awesome), label: Text('Find Events (AI)')),
                ButtonSegment(
                  value: 1,
                  icon: const Icon(Icons.schedule),
                  label: Text(_conflicts.isNotEmpty ? 'Show Day (${_conflicts.length} Alert)' : 'Show Day Live'),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
          ),
        ),
        Expanded(
          child: _mode == 0 ? _buildDiscoverFeed() : _buildShowDayLive(),
        ),
      ],
    );
  }

  Widget _buildDiscoverFeed() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        // AI Search & Location/State/Distance Filter Panel
        Card(
          color: const Color(0xFFF8FAFC),
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: _aiPowered ? const Color(0xFF065F46) : const Color(0xFF1E3A8A),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _statusMessage,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _aiPowered ? const Color(0xFF065F46) : const Color(0xFF1E3A8A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Scope Switcher: Needed Events vs. All Events
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'needed',
                      icon: Icon(Icons.track_changes, size: 16),
                      label: Text('Needed for Goals'),
                    ),
                    ButtonSegment(
                      value: 'all',
                      icon: Icon(Icons.public, size: 16),
                      label: Text('All Events'),
                    ),
                  ],
                  selected: {_eventScope},
                  onSelectionChanged: (s) {
                    setState(() {
                      _eventScope = s.first;
                      if (_eventScope == 'all') _selectedFilterDogIdx = -1;
                    });
                    _loadTrialsData();
                  },
                ),
                const SizedBox(height: 10),

                // Origin + State + Distance Controls
                Row(
                  children: [
                    Expanded(
                      flex: 4,
                                            child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _originCtrl,
                            textInputAction: TextInputAction.search,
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
                              labelText: 'From City, State, ZIP or GPS',
                              prefixIcon: Icon(
                                _gpsLat != null ? Icons.gps_fixed : Icons.place_outlined,
                                size: 18,
                                color: _gpsLat != null ? const Color(0xFF065F46) : null,
                              ),
                              suffixIcon: IconButton(
                                tooltip: 'Use My Current Location',
                                onPressed: _locating ? null : _useCurrentGpsLocation,
                                icon: _locating
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Icon(
                                        Icons.my_location,
                                        size: 18,
                                        color: _gpsLat != null ? const Color(0xFF065F46) : const Color(0xFF1E3A8A),
                                      ),
                              ),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _locating ? null : _useCurrentGpsLocation,
                              icon: Icon(
                                _gpsLat != null ? Icons.check_circle : Icons.my_location,
                                size: 15,
                                color: _gpsLat != null ? const Color(0xFF065F46) : const Color(0xFF1E3A8A),
                              ),
                              label: Text(
                                _locating
                                    ? 'Requesting GPS Location...'
                                    : (_gpsLat != null ? 'Using Current GPS Location' : 'Use My Location'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _gpsLat != null ? const Color(0xFF065F46) : const Color(0xFF1E3A8A),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'State',
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedState,
                            isDense: true,
                            isExpanded: true,
                            items: _usStates
                                .map((st) => DropdownMenuItem(
                                      value: st,
                                      child: Text(st == 'ALL' ? 'All States' : st, style: const TextStyle(fontSize: 13)),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _selectedState = val);
                              _loadTrialsData();
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Max Distance',
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _maxMiles,
                            isDense: true,
                            isExpanded: true,
                            items: _distanceOptions.entries
                                .map((e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(e.value, style: const TextStyle(fontSize: 13)),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _maxMiles = val);
                              _loadTrialsData();
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _loading ? null : _loadTrialsData,
                      icon: _loading
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.search, size: 18),
                      label: Text(_loading ? 'Searching...' : 'AI Search'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // Per-Dog Goal Filter Chips (shown when in 'Needed for Goals' mode)
        if (_eventScope == 'needed' && widget.dogs.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Entire Team'),
                  selected: _selectedFilterDogIdx == -1,
                  onSelected: (_) {
                    setState(() => _selectedFilterDogIdx = -1);
                    _loadTrialsData();
                  },
                ),
                const SizedBox(width: 8),
                ...List.generate(widget.dogs.length, (i) {
                  final d = widget.dogs[i];
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${d.callName} (${d.targetCode})'),
                      selected: _selectedFilterDogIdx == i,
                      onSelected: (_) {
                        setState(() => _selectedFilterDogIdx = i);
                        _loadTrialsData();
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text(
                    'Checking verified club schedules & live portals...',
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
                  'Try expanding Max Distance to "Any Distance", switching State to "All States", or toggling "All Events".',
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
                  child: const Text('Show All Nationwide Events'),
                ),
              ],
            ),
          )
        else
          ..._events.map((ev) {
            final unseenAlerts = _findUnseenJudgeAlerts(ev);
            final isMajor = ev['is_major_cluster'] == true;
            final isFeatured = ev['is_featured_sponsor'] == true;
            final aiReason = (ev['ai_match_reason'] ?? '').toString();
            final sports = (ev['sports_offered'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
            final neededDogs = (ev['needed_for_dogs'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
            final dist = ev['distance_miles'];

            return Card(
              margin: const EdgeInsets.only(bottom: 14),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (ev['data_source'] == 'verified_db')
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
                        if (isFeatured)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: Colors.amber.shade200, borderRadius: BorderRadius.circular(6)),
                            child: const Text('FEATURED CLUB', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                          ),
                        if (isMajor)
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
                    Text((ev['title'] ?? '').toString(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    Text(
                      '${ev['host_club']} • ${ev['city_state']}',
                      style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                    ),
                    if (aiReason.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Why enter: $aiReason',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1E3A8A)),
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
                    const Divider(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _openRegistrationLink(ev),
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: Text(
                              'Register (${ev['registration_site'] ?? 'Online'})',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () => _addEventToSchedule(ev),
                          icon: const Icon(Icons.add_task, size: 16),
                          label: const Text('+ Schedule', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),

        // Grounding Web Citations (when returned by Google Search Grounding)
        if (_groundingSources.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'Verified Event Sources (Google Search Grounding):',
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