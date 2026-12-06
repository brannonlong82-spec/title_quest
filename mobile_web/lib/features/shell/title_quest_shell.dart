import '../../core/utils/k9_haptics.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../health/health_records_tab.dart';
import '../health/heat_tracker_sheet.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import '../import/registry_importer_sheet.dart';
import '../import/unified_intake_sheet.dart';
import '../../models/dog_profile.dart';
import '../auth/auth_screen.dart';
import '../kennel/kennel_view.dart';
import '../logs/center_action_menu.dart';
import '../my_team/dog_form_sheet.dart';
import '../history/dog_change_history_sheet.dart';
import '../import/import_conflict_helper.dart';
import '../my_team/my_team_view.dart';
import '../ocr/ocr_scanner_sheet.dart';
import '../path_title/path_to_title_view.dart';
import 'quick_log_sheet.dart';
import '../subscription/subscription_sheet.dart';
import '../trials/trials_view.dart';

class TitleQuestShell extends StatefulWidget {
  final bool outdoorMode;
  final VoidCallback onToggleOutdoorMode;

  const TitleQuestShell({
    super.key,
    required this.outdoorMode,
    required this.onToggleOutdoorMode,
  });


  @override
  State<TitleQuestShell> createState() => _TitleQuestShellState();
}

class _TitleQuestShellState extends State<TitleQuestShell> {
  final _api = TitleQuestApi();
  bool _checkingSession = true;
  bool _loadingRoster = false;
  JsonObj? _currentUser;

  int _tabIndex = 0;
  int _selectedDogIdx = 0;
  int? _trialsFocusDogIdx;
  int _trialsFocusTrigger = 0;

  JsonObj? _activeRoadmap;
  bool _loadingRoadmap = false;
  String _apiStatus = 'Connecting to Supabase...';

  List<DogProfile> _dogs = [];
  Map<String, List<ShowHistoryItem>> _historyByDogId = {};

  String get _currentTier => (_currentUser?['tier'] ?? 'free').toString().toLowerCase();
  int get _maxDogs => maxDogsForSubscriptionTier(_currentTier);

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString('tq_auth_token');
    final savedUserJson = prefs.getString('tq_user_json');

    if (savedToken != null && savedToken.isNotEmpty) {
      _api.authToken = savedToken;
      if (savedUserJson != null) {
        _currentUser = jsonDecode(savedUserJson) as JsonObj;
      }
      try {
        final freshUser = await _api.fetchCurrentUser();
        _currentUser = freshUser;
        await prefs.setString('tq_user_json', jsonEncode(freshUser));
      } catch (_) {}
    }

    if (mounted) {
      setState(() => _checkingSession = false);
      if (_currentUser != null) {
        await _loadRosterFromSupabase();
      }
    }
  }

  Future<void> _handleAuthenticated(String token, JsonObj user, bool staySignedIn) async {
    final prefs = await SharedPreferences.getInstance();
    if (staySignedIn) {
      await prefs.setString('tq_auth_token', token);
      await prefs.setString('tq_user_json', jsonEncode(user));
    } else {
      await prefs.remove('tq_auth_token');
      await prefs.remove('tq_user_json');
    }
    _api.authToken = token;

    setState(() => _currentUser = user);
    await _loadRosterFromSupabase();
  }

  Future<void> _signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('tq_auth_token');
    await prefs.remove('tq_user_json');
    _api.authToken = null;
    setState(() {
      _currentUser = null;
      _dogs = [];
      _historyByDogId = {};
      _tabIndex = 0;
    });
  }

  Future<void> _loadRosterFromSupabase() async {
    setState(() => _loadingRoster = true);
    try {
      final data = await _api.fetchRosterAndLogs();
      final rawDogs = (data['dogs'] as List<dynamic>? ?? []);
      final rawLogsMap = (data['logs_by_dog'] as Map<String, dynamic>? ?? {});

            final loadedDogs = rawDogs.map((d) => DogProfile.fromJson(d as JsonObj)).toList();
      try {
        final extrasMap = await _api.fetchAllDogExtras();
        for (final dog in loadedDogs) {
          final ex = extrasMap[dog.id];
          if (ex is Map) {
            final photo = (ex['profile_photo_url'] ?? '').toString();
            final handle = (ex['social_handle'] ?? '').toString();
            final rawSoc = ex['socials'];
            if (photo.isNotEmpty) dog.profilePhotoUrl = photo;
            if (handle.isNotEmpty) dog.socialHandle = handle;
            if (rawSoc is Map) {
              dog.socials = rawSoc.map((k, v) => MapEntry(k.toString(), v.toString()));
            }
          }
        }
      } catch (_) {}
      final loadedHistory = <String, List<ShowHistoryItem>>{};

      rawLogsMap.forEach((dogId, listDyn) {
        final items = (listDyn as List<dynamic>).map((raw) {
          final j = raw as JsonObj;
          final sport = (j['sport'] ?? '').toString();
          final pts = (j['points_earned'] as num?)?.toInt() ?? 0;
          final isMajor = (j['is_major'] as bool?) ?? false;
          final outcome = (j['outcome'] ?? '').toString().toUpperCase();
          final score = (j['score'] as num?)?.toDouble() ?? 0.0;

          String badge = outcome;
          if (sport == 'conformation') {
            badge = isMajor ? 'WB • $pts-Pt MAJOR' : 'WB • $pts Pt(s)';
          } else if (outcome == 'Q') {
            badge = score > 0 ? 'Q • ${score.toStringAsFixed(1)}' : 'Q • Qualifying Leg';
          }

          return ShowHistoryItem(
              id: (j['id'] ?? '').toString(),
              sport: (j['sport'] ?? '').toString(),
            eventName: (j['event_name'] ?? 'AKC Event').toString(),
            dateLabel: (j['event_date'] ?? '').toString(),
            className: (j['class_name'] ?? '').toString(),
            resultBadge: badge,
            judgeName: (j['judge_name'] ?? '').toString(),
            isMajorOrQ: isMajor || outcome == 'Q',
          );
        }).toList();
        loadedHistory[dogId] = items;
      });

      if (mounted) {
        setState(() {
          _dogs = loadedDogs;
          _historyByDogId = loadedHistory;
          if (_selectedDogIdx >= _dogs.length) {
            _selectedDogIdx = _dogs.isEmpty ? 0 : _dogs.length - 1;
          }
          _apiStatus = 'Synced with Supabase • ${_dogs.length} Dog(s)';
        });
        if (_dogs.isNotEmpty) {
          _loadRoadmapForSelectedDog();
        }
      }
    } catch (_) {
      if (mounted) setState(() => _apiStatus = 'Supabase Sync Error');
    } finally {
      if (mounted) setState(() => _loadingRoster = false);
    }
  }

  Future<void> _loadRoadmapForSelectedDog() async {
    if (_dogs.isEmpty) return;
    setState(() => _loadingRoadmap = true);
    try {
      final data = await _api.fetchRoadmap(_dogs[_selectedDogIdx].targetCode);
      if (mounted) setState(() => _activeRoadmap = data);
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingRoadmap = false);
    }
  }

  void _openSubscriptionSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SubscriptionSheet(
        api: _api,
        currentTier: _currentTier,
        currentDogCount: _dogs.length,
        onSelectTier: (newTier) async {
          final messenger = ScaffoldMessenger.of(context);
          final prefs = await SharedPreferences.getInstance();
          final res = await _api.updateSubscriptionTier(newTier);
          final updatedUser = res['user'] as JsonObj;
          await prefs.setString('tq_user_json', jsonEncode(updatedUser));
          if (mounted) {
            setState(() => _currentUser = updatedUser);
            messenger.showSnackBar(
              SnackBar(content: Text('Subscription updated to ${newTier.toUpperCase()}!')),
            );
          }
        },
      ),
    );
  }

  void _openAddDogSheet() {
    if (_dogs.length >= _maxDogs) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Your ${_currentTier.toUpperCase()} plan allows up to $_maxDogs dog(s). Upgrade to add more!'),
          action: SnackBarAction(label: 'Upgrade', onPressed: _openSubscriptionSheet),
        ),
      );
      _openSubscriptionSheet(
        );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DogFormSheet(
        onSave: (payload) async {
          final messenger = ScaffoldMessenger.of(context);
                    final created = await _api.createDog(payload);
          final createdId = (created['id'] ?? '').toString();
          if (createdId.isNotEmpty) {
            try {
              await _api.updateDogExtras(createdId, {
                'profile_photo_url': payload['profile_photo_url'] ?? '',
                'social_handle': payload['social_handle'] ?? '',
                'socials': payload['socials'] ?? {},
              });
            } catch (_) {}
          }
          await _loadRosterFromSupabase();
          messenger.showSnackBar(
            SnackBar(content: Text('Added ${payload['call_name']} to Supabase!')),
          );
        },
      ),
    );
  }


  void _openChangeHistorySheet(String dogId, String dogName) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DogChangeHistorySheet(
        api: _api,
        dogId: dogId,
        dogName: dogName,
      ),
    );
  }
  void _openEditDogSheet(DogProfile dog) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DogFormSheet(
        existingDog: dog.toJson(),
        onOpenHistory: () => _openChangeHistorySheet(dog.id, dog.callName),
        onSave: (payload) async {
          final messenger = ScaffoldMessenger.of(context);
                    await _api.updateDog(dog.id, payload);
          try {
            await _api.updateDogExtras(dog.id, {
              'profile_photo_url': payload['profile_photo_url'] ?? '',
              'social_handle': payload['social_handle'] ?? '',
              'socials': payload['socials'] ?? {},
            });
          } catch (_) {}
          await _loadRosterFromSupabase();
          messenger.showSnackBar(
            SnackBar(content: Text('Updated ${payload['call_name']}')),
          );
        },
        onDelete: () async {
          final messenger = ScaffoldMessenger.of(context);
          await _api.deleteDog(dog.id);
          await _loadRosterFromSupabase();
          messenger.showSnackBar(
            SnackBar(content: Text('Deleted ${dog.callName}')),
          );
        },
      ),
    );
  }

  void _openQuickLogSheet([
    int? dogIndex,
    String? prefillEvent,
    String? prefillJudge,
    String? prefillClass,
  ]) {
    if (_dogs.isEmpty) {
      _openAddDogSheet();
      return;
    }
    final int initialIdx = (dogIndex ?? _selectedDogIdx).clamp(0, _dogs.length - 1);
    final String division = (_currentUser?['akc_division'] ?? 'Division 4 (Midwest)').toString();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => QuickLogSheet(
        api: _api,
        dogs: _dogs,
        initialDogIndex: initialIdx,
        akcDivision: division,
        historyByDogId: _historyByDogId,
        prefillEvent: prefillEvent,
        prefillClass: prefillClass,
        prefillJudge: prefillJudge,
        onSaved: () async {
          await _loadRosterFromSupabase();
          await _loadRoadmapForSelectedDog();
        },
      ),
    );
  }

  void _openOcrScanner() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => OcrScannerSheet(api: _api, 
        userKey: (_currentUser?['email'] ?? 'default-user').toString(),
        currentTier: _currentTier,
        onApplyScannedDog: (parsed) async {
          if (_dogs.length >= _maxDogs) {
            _openSubscriptionSheet();
            return;
          }
          final messenger = ScaffoldMessenger.of(context);
          final rawCall = (parsed['call_name_hint'] ?? parsed['call_name'] ?? '').toString().trim();
          final regName = (parsed['registered_name'] ?? '').toString().trim();
          final callName = rawCall.isNotEmpty
              ? rawCall
              : (regName.isNotEmpty ? regName.split(RegExp(r'\s+')).last : 'New Dog');
          final displayRegName = regName.isNotEmpty ? regName : callName;
          final breed = (parsed['breed'] ?? '').toString().trim().isNotEmpty
              ? (parsed['breed'] ?? '').toString().trim()
              : 'All-American Dog';
          final rawSex = (parsed['sex'] ?? 'F').toString().trim().toUpperCase();
          final sex = rawSex.startsWith('M') ? 'M' : 'F';
          final dob = (parsed['date_of_birth'] ?? '').toString().trim();
          final sport = (parsed['sport'] ?? 'conformation').toString().trim();
          final targetCode = (parsed['title_code'] ?? 'CH').toString().trim();
          final sourceRef = (parsed['source_reference'] ?? parsed['imported_file_name'] ?? '').toString().trim();
          final sourceSys = (parsed['source_system'] ?? 'ocr_certificate').toString().trim();

          await _api.createDog({
            'call_name': callName,
            'registered_name': displayRegName,
            'breed': breed,
            'sex': sex,
            if (dob.isNotEmpty) 'date_of_birth': dob,
            'akc_number': (parsed['akc_number'] ?? '').toString().trim(),
            'active_sport': sport,
            'target_code': targetCode,
            'target_name': targetCode == 'CH' ? 'Champion' : targetCode,
            'required_count': sport == 'conformation' ? 15 : 3,
            'source_system': sourceSys,
            'source_reference': sourceRef,
            'imported_at': DateTime.now().toUtc().toIso8601String(),
          });
          await _loadRosterFromSupabase();
          messenger.showSnackBar(SnackBar(content: Text('Saved $callName to Supabase!')));
        },
        onApplyScannedResult: (parsed) async {
          final messenger = ScaffoldMessenger.of(context);
          if (_dogs.isEmpty) {
            messenger.showSnackBar(
              const SnackBar(content: Text('Add a dog first before applying a scanned result.')),
            );
            return;
          }
          final sport = (parsed['sport'] ?? 'conformation').toString();
          final dogIdx = _dogs.indexWhere((d) => d.activeSport == sport);
          final dog = _dogs[dogIdx >= 0 ? dogIdx : 0];
          final defeated = (parsed['dogs_defeated'] as num?)?.toInt() ?? 0;
          final pts = sport == 'conformation' ? (defeated >= 11 ? 3 : 2) : 0;

          await _api.createShowLog({
            'dog_id': dog.id,
            'event_name': (parsed['event_name'] ?? 'Scanned AKC Event').toString(),
            'sport': sport,
            'class_name': (parsed['class_name'] ?? 'Regular Class').toString(),
            'outcome': sport == 'conformation' ? 'winners' : 'q',
            'score': (parsed['score'] as num?)?.toDouble() ?? 0.0,
            'points_earned': pts,
            'is_major': pts >= 3,
            'judge_name': (parsed['judge_name'] ?? 'R. Vance').toString(),
          });
          await _loadRosterFromSupabase();
          messenger.showSnackBar(SnackBar(content: Text('OCR Result Saved for ${dog.callName}!')));
        },
      ),
    );
  }

    void _openRegistryImporter() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => RegistryImporterSheet(api: _api, 
        existingDogs: _dogs,
        onImportConfirmed: (payload, targetDogId) async {
          final healthItems = (payload['health_records'] as List<dynamic>?) ?? [];
          final sourceSys = (payload['source_system'] ?? 'akc_org').toString();
          final sourceRef = (payload['source_reference'] ?? '').toString();
          final importedAt = (payload['imported_at'] ?? DateTime.now().toUtc().toIso8601String()).toString();

          String? resolvedDogId = targetDogId;
          if (resolvedDogId == null || resolvedDogId.isEmpty) {
            final regName = (payload['registered_name'] ?? '').toString();
            final callName = (payload['call_name'] ?? '').toString().isNotEmpty
                ? payload['call_name'].toString()
                : (regName.isNotEmpty ? regName.split(' ').last : 'Imported Dog');
            final created = await _api.createDog({
              'call_name': callName,
              'registered_name': regName.isNotEmpty ? regName : callName,
              'akc_number': (payload['akc_number'] ?? '').toString(),
              'microchip_number': (payload['microchip'] ?? '').toString(),
              'breed': (payload['breed'] ?? 'Australian Shepherd').toString(),
              'sex': (payload['sex'] ?? 'F').toString(),
              'sire_name': (payload['sire_name'] ?? '').toString(),
              'dam_name': (payload['dam_name'] ?? '').toString(),
              'ofa_url': (payload['ofa_url'] ?? '').toString(),
              'source_system': sourceSys,
              'source_reference': sourceRef,
              'imported_at': importedAt,
            });
            resolvedDogId = created['id']?.toString();
          }

          JsonObj finalPayload = payload;
          final existingIdx = _dogs.indexWhere((d) => d.id == targetDogId);
          if (existingIdx >= 0) {
            final existingDog = _dogs[existingIdx];
            final resolved = await applyImportWithConflictCheck(
              context: context,
              dogName: existingDog.callName,
              existingDog: existingDog.toJson(),
              incomingFields: Map<String, dynamic>.from(payload),
              existingSource: 'Current Profile',
              incomingSource: sourceRef.isNotEmpty ? sourceRef : sourceSys,
            );
            finalPayload = JsonObj.from(resolved);
          }
          if (resolvedDogId != null && resolvedDogId.isNotEmpty) {
            for (final item in healthItems) {
              await _api.createHealthRecord({
                'dog_id': resolvedDogId,
                'record_type': (item['category'] ?? 'ofa_clearance').toString(),
                'title': (item['title'] ?? 'Health Record').toString(),
                'result_or_status': (item['result_value'] ?? '').toString(),
                'cert_number': (payload['chic_number'] ?? '').toString(),
                'administered_date': (item['recorded_date'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString(),
                'notes': 'Imported from $sourceSys ($sourceRef) at $importedAt',
              });
            }
          }

          await _loadRosterFromSupabase();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Imported & saved with provenance from $sourceSys!')),
            );
          }
        },
      ),
    );
  }

  void _openHeatTrackerSheet([DogProfile? initialDog]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => HeatTrackerSheet(api: _api, 
        dogs: _dogs,
        initialDog: initialDog,
      ),
    );
  }

  void _openCenterActionMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CenterActionMenu(
        currentTier: _currentTier,
        onQuickLog: _openQuickLogSheet,
        onScanOcr: _openOcrScanner,
        onAddDog: _openAddDogSheet,
        onOpenSubscription: _openSubscriptionSheet,
      ),
    );
  }

    void _openUnifiedIntakeSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => UnifiedIntakeSheet(
        onPickFileOrScan: _openOcrScanner,
        onOpenRegistryImport: _openRegistryImporter,
        onAddDogManually: _openAddDogSheet,
        onQuickLogRun: _openQuickLogSheet,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingSession) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_currentUser == null) {
      return AuthScreen(api: _api, onAuthenticated: _handleAuthenticated);
    }

    final kennelTitle = (_currentUser?['kennel_name'] as String?)?.isNotEmpty == true
        ? _currentUser!['kennel_name'] as String
        : (_currentUser?['full_name'] as String? ?? 'Title Quest');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(kennelTitle, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
            Text(_apiStatus, style: const TextStyle(fontSize: 11, color: Colors.teal)),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ActionChip(
              avatar: Icon(
                (_currentTier == 'gold' || _currentTier == 'beta')
                    ? Icons.workspace_premium
                    : (_currentTier == 'silver' ? Icons.verified : Icons.star_outline),
                size: 16,
              ),
              label: Text(
                '${_currentTier.toUpperCase()} PLAN',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
              ),
              onPressed: _openSubscriptionSheet,
            ),
          ),
          IconButton(
            tooltip: 'Add New Dog',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: _openAddDogSheet,
          ),
          IconButton(
            tooltip: 'Import from AKC, OFA, K9-Data, Web or File',
            icon: const Icon(LucideIcons.downloadCloud),
            onPressed: _openRegistryImporter,
          ),
          IconButton(
            tooltip: 'Scan, Import File or Add Dog',
            icon: const Icon(LucideIcons.scanLine),
            onPressed: _openUnifiedIntakeSheet,
          ),
          IconButton(
            tooltip: 'Outdoor High-Contrast Mode',
            icon: Icon(widget.outdoorMode ? Icons.wb_sunny : Icons.wb_sunny_outlined),
            onPressed: widget.onToggleOutdoorMode,
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          MyTeamView(
            dogs: _dogs,
            loading: _loadingRoster,
            currentTier: _currentTier,
            maxDogs: _maxDogs,
            onRefresh: _loadRosterFromSupabase,
            onAddDog: _openAddDogSheet,
            onScanOcr: _openOcrScanner,
            onOpenSubscription: _openSubscriptionSheet,
            onSelectDogForRoadmap: (dogIdx) {
              setState(() {
                _selectedDogIdx = dogIdx;
                _tabIndex = 1;
              });
              _loadRoadmapForSelectedDog();
            },
            onEditDog: _openEditDogSheet,
            onOpenDogHistory: (d) => _openChangeHistorySheet(d.id, d.callName),
            onQuickLogDog: (dogIdx) => _openQuickLogSheet(dogIdx),
            onOpenHeatTracker: (dog) => _openHeatTrackerSheet(dog),
          ),
          _dogs.isEmpty
              ? Center(
                  child: FilledButton.icon(
                    onPressed: _openAddDogSheet,
                    icon: const Icon(Icons.add),
                    label: const Text('Add a Dog to View Path to Title'),
                  ),
                )
              : PathToTitleView(
              api: _api,
                  dogs: _dogs,
                  selectedDogIdx: _selectedDogIdx,
                  onSelectDog: (i) {
                    setState(() => _selectedDogIdx = i);
                    _loadRoadmapForSelectedDog();
                  },
                  roadmap: _activeRoadmap,
                  loadingRoadmap: _loadingRoadmap,
                  historyByDogId: _historyByDogId,
                  onOpenQuickLog: () => _openQuickLogSheet(_selectedDogIdx),
                  onFindEvent: () => setState(() {
                    _trialsFocusDogIdx = _selectedDogIdx;
                    _trialsFocusTrigger++;
                    _tabIndex = 2;
                  }),
                  onDeleteLog: (logId) async {
                    final messenger = ScaffoldMessenger.of(context);
                    await _api.deleteShowLog(logId);
                    await _loadRosterFromSupabase();
                    messenger.showSnackBar(const SnackBar(content: Text('Show log deleted.')));
                  },
                ),
          TrialsView(
              api: _api,
              focusDogIdx: _trialsFocusDogIdx,
              focusTrigger: _trialsFocusTrigger, 
            dogs: _dogs,
            onQuickLogFromSchedule: ({
              required int dogIndex,
              required String eventName,
              required String className,
              required String judgeName,
            }) {
              _openQuickLogSheet(dogIndex, eventName, judgeName, className);
            },
          ),
          HealthRecordsTab(
            api: _api,
            currentTier: _currentTier,
            dogs: _dogs,
            onRequestUpgrade: _openSubscriptionSheet,
          ),
          KennelView(
            api: _api,
            currentUser: _currentUser!,
            dogs: _dogs,
            onAddDog: ({
              required String callName,
              required String registeredName,
              required String breed,
              required String sex,
              required String sport,
              required String targetCode,
              required String targetName,
              required String socialHandle,
            }) async {
              if (_dogs.length >= _maxDogs) {
                _openSubscriptionSheet(
        );
                return;
              }
              await _api.createDog({
                'call_name': callName,
                'registered_name': registeredName,
                'breed': breed,
                'sex': sex,
                'active_sport': sport,
                'target_code': targetCode,
                'target_name': targetName,
                'social_handle': socialHandle,
                'required_count': sport == 'conformation' ? 15 : 3,
              });
              await _loadRosterFromSupabase();
            },
            onSignOut: _signOut,
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: FloatingActionButton(
        onPressed: _openCenterActionMenu,
        tooltip: 'Ringside Quick Actions & OCR Scanner',
        child: const Icon(Icons.add, size: 30),
      ),
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) { K9Haptics.tap(); setState(() => _tabIndex = i); },
        destinations: [
          NavigationDestination(
            icon: Image.asset('assets/icons/nav/MyTeam.png', width: 24, height: 24, fit: BoxFit.contain, excludeFromSemantics: true),
            selectedIcon: Image.asset('assets/icons/nav/MyTeam.png', width: 26, height: 26, fit: BoxFit.contain, excludeFromSemantics: true),
            label: 'My Team',
          ),
          NavigationDestination(
            icon: Image.asset('assets/icons/nav/PathTitle.png', width: 24, height: 24, fit: BoxFit.contain, excludeFromSemantics: true),
            selectedIcon: Image.asset('assets/icons/nav/PathTitle.png', width: 26, height: 26, fit: BoxFit.contain, excludeFromSemantics: true),
            label: 'Path to Title',
          ),
          NavigationDestination(
            icon: Image.asset('assets/icons/nav/Trials.png', width: 24, height: 24, fit: BoxFit.contain, excludeFromSemantics: true),
            selectedIcon: Image.asset('assets/icons/nav/Trials.png', width: 26, height: 26, fit: BoxFit.contain, excludeFromSemantics: true),
            label: 'Trials',
          ),
          NavigationDestination(
            icon: Image.asset('assets/icons/nav/Health.png', width: 24, height: 24, fit: BoxFit.contain, excludeFromSemantics: true),
            selectedIcon: Image.asset('assets/icons/nav/Health.png', width: 26, height: 26, fit: BoxFit.contain, excludeFromSemantics: true),
            label: 'Health',
          ),
          NavigationDestination(
            icon: Image.asset('assets/icons/nav/Kennel.png', width: 24, height: 24, fit: BoxFit.contain, excludeFromSemantics: true),
            selectedIcon: Image.asset('assets/icons/nav/Kennel.png', width: 26, height: 26, fit: BoxFit.contain, excludeFromSemantics: true),
            label: 'Kennel',
          ),
        ],
      ),
    );
  }
}