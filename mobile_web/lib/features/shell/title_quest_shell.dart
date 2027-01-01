import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import '../../core/services/revenuecat_service.dart';
import '../../core/utils/k9_haptics.dart';
import '../../models/dog_profile.dart';
import '../auth/auth_screen.dart';
import '../auth/change_password_dialog.dart';
import '../health/health_records_tab.dart';
import '../health/heat_tracker_sheet.dart';
import '../history/dog_change_history_sheet.dart';
import '../import/add_new_data_sheet.dart';
import '../import/import_conflict_helper.dart';
import '../import/registry_importer_sheet.dart';
import '../kennel/kennel_view.dart';
import '../social/social_hub_sheets.dart';
import '../social/social_media_view.dart';
import '../logs/center_action_menu.dart';
import '../my_team/dog_form_sheet.dart';
import '../my_team/my_team_view.dart';
import '../path_title/path_to_title_view.dart';
import '../subscription/billing_url_cleaner.dart';
import '../subscription/subscription_sheet.dart';
import '../trials/trials_view.dart';
import 'quick_log_sheet.dart';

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
  int _healthRefreshCounter = 0;
  String? _healthFocusDogId;
  int? _trialsFocusDogIdx;
  int _trialsFocusTrigger = 0;

  JsonObj? _activeRoadmap;
  bool _loadingRoadmap = false;
  String _apiStatus = 'Connecting to Supabase...';

      List<DogProfile> _dogs = [];
  List<JsonObj> _kennels = [];
  String? _activeKennelId; // null = "My Show Day (All My Dogs)"
  SocialLinksModel _kennelSocials = SocialLinksModel();
  bool _fallbackToKennelSocials = true;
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
        final uid = (_currentUser?['id'] ?? '').toString();
        if (uid.isNotEmpty) {
          await RevenueCatService.instance.logIn(uid);
        }
        await _handleBillingReturnFromWeb();
        await _loadRosterFromSupabase();
      }
    }
  }

  Future<void> _refreshCurrentUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final freshUser = await _api.fetchCurrentUser();
      await prefs.setString('tq_user_json', jsonEncode(freshUser));
      if (mounted) {
        setState(() => _currentUser = freshUser);
      }
    } catch (_) {}
  }

  Future<void> _handleBillingReturnFromWeb() async {
    if (!kIsWeb) return;
    final billingParam = Uri.base.queryParameters['billing'];
    if (billingParam == null || billingParam.isEmpty) return;

    final sessionId = Uri.base.queryParameters['session_id'] ?? '';
    clearBillingQueryParams();

    if (billingParam == 'success' && sessionId.isNotEmpty) {
      try {
        final state = await _api.syncStripeCheckoutSession(sessionId: sessionId);
        await _refreshCurrentUser();
        if (mounted) {
          final tierLabel = (state['tier'] ?? _currentTier).toString().toUpperCase();
          final statusLabel = (state['subscription_status'] ?? '').toString().toLowerCase();
          final msg = statusLabel == 'trialing'
              ? 'Your 30-day free trial for $tierLabel is active!'
              : 'Your $tierLabel subscription is now active!';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Payment received; confirming status shortly ($e)')),
          );
        }
      }
    } else if (billingParam == 'canceled' && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Checkout canceled — no charges were made.')),
      );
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
    final uid = (user['id'] ?? '').toString();
    if (uid.isNotEmpty) {
      await RevenueCatService.instance.logIn(uid);
    }
    await _loadRosterFromSupabase();
  }

  Future<void> _signOut() async {
    await RevenueCatService.instance.logOut();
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

  Future<void> _loadKennelSocialsFromApi() async {
    final uid = (_currentUser?['id'] ?? '').toString();
    if (uid.isEmpty) return;
    try {
      final res = await _api.fetchSocialLinks(scope: 'kennel', targetId: uid);
      final rawLinks = (res['links'] as Map?)?.cast<String, dynamic>();
      final fb = res['fallback_to_kennel_social'] != false;
      if (mounted) {
        setState(() {
          _kennelSocials = SocialLinksModel.fromMap(rawLinks);
          _fallbackToKennelSocials = fb;
        });
      }
    } catch (_) {}
  }

  void _openKennelSocialEditor() {
    final uid = (_currentUser?['id'] ?? 'default').toString();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SocialLinksEditorSheet(
        api: _api,
        scope: 'kennel',
        targetId: uid,
        title: 'Owner & Trainer Social Media Feeds',
        initialLinks: _kennelSocials,
        initialFallback: _fallbackToKennelSocials,
        onSaved: (updated, fb) {
          if (mounted) {
            setState(() {
              _kennelSocials = updated;
              _fallbackToKennelSocials = fb;
            });
          }
        },
      ),
    );
  }

  String get _activeWorkspaceLabel {
    if (_activeKennelId == null) return 'My Show Day';
    for (final k in _kennels) {
      if ((k['id'] ?? '').toString() == _activeKennelId) {
        return (k['name'] ?? 'Kennel').toString();
      }
    }
    return 'My Show Day';
  }

  Future<void> _loadKennelsFromApi() async {
    try {
      final list = await _api.fetchKennels();
      if (mounted) {
        setState(() => _kennels = list);
      }
    } catch (_) {}
  }

  void _openWorkspaceSwitcher() {
    final userName = (_currentUser?['full_name'] ?? 'Account').toString();
    final userEmail = (_currentUser?['email'] ?? '').toString();

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xFF1E3A8A),
                    child: Text(
                      userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(userName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        if (userEmail.isNotEmpty)
                          Text(userEmail, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(height: 24),
              const Text(
                'SWITCH WORKSPACE',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.blueGrey, letterSpacing: 0.6),
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                tileColor: _activeKennelId == null ? const Color(0xFFEFF6FF) : null,
                leading: const Icon(Icons.today, color: Color(0xFF1E3A8A)),
                title: const Text('My Show Day (All My Dogs)', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Dogs you own, train, or handle across all kennels', style: TextStyle(fontSize: 12)),
                trailing: _activeKennelId == null ? const Icon(Icons.check_circle, color: Color(0xFF1E3A8A)) : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  setState(() => _activeKennelId = null);
                  await _loadRosterFromSupabase();
                },
              ),
              ..._kennels.map((k) {
                final kId = (k['id'] ?? '').toString();
                final kName = (k['name'] ?? 'Kennel').toString();
                final role = (k['role'] ?? 'member').toString().toUpperCase();
                final allDogs = k['all_dogs_access'] == true;
                final isSelected = _activeKennelId == kId;
                return ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  tileColor: isSelected ? const Color(0xFFEFF6FF) : null,
                  leading: Icon(
                    role == 'OWNER' ? Icons.house_siding : Icons.badge_outlined,
                    color: role == 'OWNER' ? const Color(0xFFB45309) : const Color(0xFF065F46),
                  ),
                  title: Text(kName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '$role • ${allDogs ? "All kennel dogs" : "Assigned dogs only"}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: isSelected ? const Icon(Icons.check_circle, color: Color(0xFF1E3A8A)) : null,
                  onTap: () async {
                    Navigator.pop(ctx);
                    setState(() => _activeKennelId = kId);
                    await _loadRosterFromSupabase();
                  },
                );
              }),
              const Divider(height: 24),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: const Icon(Icons.lock_reset_rounded, color: Color(0xFF1E3A8A)),
                title: const Text('Change Password', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Update your account password', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  showChangePasswordDialog(context, api: _api);
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _signOut();
                },
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Sign Out / Switch User'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadRosterFromSupabase() async {
    setState(() => _loadingRoster = true);
    _loadKennelsFromApi();
    _loadKennelSocialsFromApi();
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
            badge = isMajor ? 'WB \u2022 $pts-Pt MAJOR' : 'WB \u2022 $pts Pt(s)';
          } else if (outcome == 'Q') {
            badge = score > 0 ? 'Q \u2022 ${score.toStringAsFixed(1)}' : 'Q \u2022 Qualifying Leg';
          }

          return ShowHistoryItem(
            id: (j['id'] ?? '').toString(),
            sport: sport,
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
          _apiStatus = 'Synced with Supabase \u2022 ${_dogs.length} Dog(s)';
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
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingRoadmap = false);
    }
  }

  void _openSubscriptionSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SubscriptionSheet(
        api: _api,
        currentTier: _currentTier,
        currentDogCount: _dogs.length,
        onRefreshUser: _refreshCurrentUser,
        onSelectTier: (newTier) async {
          final messenger = ScaffoldMessenger.of(context);
          final prefs = await SharedPreferences.getInstance();
          final res = await _api.updateSubscriptionTier(newTier);
          final updatedUser = res['user'] is JsonObj
              ? res['user'] as JsonObj
              : await _api.fetchCurrentUser();
          await prefs.setString('tq_user_json', jsonEncode(updatedUser));
          if (mounted) {
            setState(() => _currentUser = updatedUser);
          }
          messenger.showSnackBar(
            SnackBar(content: Text('Subscription updated to ${newTier.toUpperCase()}!')),
          );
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
      _openSubscriptionSheet();
      return;
    }

    showModalBottomSheet<void>(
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
    showModalBottomSheet<void>(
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
      _openAddNewDataSheet();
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

  void _openAddNewDataSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AddNewDataSheet(
        api: _api,
        dogs: _dogs,
        currentTier: _currentTier,
        onOpenRegistryImport: _openRegistryImporter,
        onImportConfirmed: (payload, targetDogId) async {
          final messenger = ScaffoldMessenger.of(context);
          String? savedDogId = targetDogId;

          if (savedDogId == null || savedDogId.isEmpty) {
            if (_dogs.length >= _maxDogs) {
              _openSubscriptionSheet();
              return;
            }
            final regName = (payload['registered_name'] ?? '').toString().trim();
            final callName = (payload['call_name'] ?? '').toString().trim().isNotEmpty
                ? (payload['call_name'] ?? '').toString().trim()
                : (regName.isNotEmpty ? regName.split(RegExp(r'\s+')).last : 'New Dog');
            final dob = (payload['date_of_birth'] ?? '').toString().trim();

            final created = await _api.createDog(<String, dynamic>{
              'call_name': callName,
              'registered_name': regName.isNotEmpty ? regName : callName,
              'breed': (payload['breed'] ?? '').toString().trim().isNotEmpty
                  ? (payload['breed'] ?? '').toString().trim()
                  : 'All-American Dog',
              'sex': (payload['sex'] ?? 'F').toString().trim(),
              if (dob.isNotEmpty) 'date_of_birth': dob,
              'akc_number': (payload['akc_number'] ?? '').toString().trim(),
              'microchip_number': (payload['microchip_number'] ?? '').toString().trim(),
              'sire_name': (payload['sire_name'] ?? '').toString().trim(),
              'dam_name': (payload['dam_name'] ?? '').toString().trim(),
              'breeder_name': (payload['breeder_name'] ?? '').toString().trim(),
              'active_sport': 'conformation',
              'target_code': 'CH',
              'target_name': 'Champion',
              'required_count': 15,
              'source_system': payload['source_system'] ?? 'manual',
              'source_reference': payload['source_reference'] ?? '',
              'imported_at': payload['imported_at'],
            });
            savedDogId = (created['id'] ?? '').toString();
          } else {
            final idx = _dogs.indexWhere((d) => d.id == savedDogId);
            final baseMap = idx >= 0 ? _dogs[idx].toJson() : <String, dynamic>{};
            final merged = <String, dynamic>{...baseMap};
            payload.forEach((k, v) {
              if (v is String && v.trim().isNotEmpty) {
                merged[k] = v.trim();
              }
            });
            await _api.updateDog(savedDogId, merged);
          }

          if (savedDogId.isNotEmpty) {
            try {
              await _api.updateDogExtras(savedDogId, <String, dynamic>{
                if ((payload['color'] ?? '').toString().trim().isNotEmpty) 'color': payload['color'],
                if (payload['extra_registries'] is List) 'extra_registries': payload['extra_registries'],
                if (payload['owners'] is List) 'owners': payload['owners'],
                if (payload['heat_notes'] is List) 'heat_notes': payload['heat_notes'],
              });
            } catch (_) {}

            final rawHealthList = (payload['health_entries'] as List?) ?? const [];
            int savedHealthCount = 0;
            for (final rawH in rawHealthList) {
              if (rawH is Map) {
                final hTitle = (rawH['title'] ?? '').toString().trim();
                final hResult = (rawH['result_value'] ?? rawH['result_or_status'] ?? '').toString().trim();
                final hReg = (rawH['registry_number'] ?? rawH['cert_number'] ?? '').toString().trim();
                if (hTitle.isEmpty && hResult.isEmpty && hReg.isEmpty) continue;
                final hDate = (rawH['recorded_date'] ?? rawH['administered_date'] ?? '').toString().trim();
                final hDue = (rawH['expires_date'] ?? rawH['next_due_date'] ?? '').toString().trim();
                final hProv = (rawH['provider_name'] ?? '').toString().trim();
                final hItemNote = (rawH['notes'] ?? '').toString().trim();
                final docNote = (payload['progesterone_notes'] ?? payload['notes'] ?? '').toString().trim();
                final srcSys = (payload['source_system'] ?? 'ocr_upload').toString().trim();
                final srcRef = (payload['source_reference'] ?? '').toString().trim();
                final impAt = (payload['imported_at'] ?? DateTime.now().toUtc().toIso8601String()).toString().trim();
                final noteParts = <String>[
                  if (hProv.isNotEmpty) 'Evaluator / Clinic: $hProv',
                  if (hItemNote.isNotEmpty) hItemNote,
                  if (docNote.isNotEmpty && docNote != hItemNote) docNote,
                ];

                await _api.createHealthRecord(<String, dynamic>{
                  'dog_id': savedDogId,
                  'record_type': (rawH['category'] ?? rawH['record_type'] ?? 'ofa_clearance').toString(),
                  'title': hTitle.isNotEmpty ? hTitle : 'Health / Clearance Exam',
                  'result_or_status': hResult,
                  'cert_number': hReg,
                  'administered_date': hDate,
                  'next_due_date': hDue,
                  'notes': noteParts.join('\n'),
                  'source_system': srcSys,
                  'source_reference': srcRef,
                  'imported_at': impAt,
                });
                savedHealthCount++;
              }
            }

            final rawTitleList = (payload['title_entries'] as List?) ?? const [];
            int savedTitleCount = 0;
            for (final rawT in rawTitleList) {
              if (rawT is Map) {
                final evName = (rawT['event_name'] ?? '').toString().trim();
                final clsName = (rawT['class_name'] ?? '').toString().trim();
                final rawPts = (rawT['points_or_legs'] ?? '').toString().trim();
                if (evName.isEmpty && clsName.isEmpty && rawPts.isEmpty) continue;
                final sport = (rawT['sport'] ?? 'conformation').toString().trim();
                final parsedPts = int.tryParse(rawPts) ?? (sport == 'conformation' ? 0 : 1);
                final parsedScore = double.tryParse(rawPts) ?? 0.0;
                final evDate = (rawT['event_date'] ?? '').toString().trim();
                await _api.createShowLog(<String, dynamic>{
                  'dog_id': savedDogId,
                  'event_name': evName.isNotEmpty ? evName : 'AKC Event',
                  if (evDate.isNotEmpty) 'event_date': evDate,
                  'sport': sport,
                  'class_name': clsName.isNotEmpty ? clsName : 'Regular Class',
                  'outcome': sport == 'conformation' ? 'winners' : 'q',
                  'score': parsedScore,
                  'points_earned': parsedPts,
                  'is_major': sport == 'conformation' && parsedPts >= 3,
                  'judge_name': (rawT['judge_name'] ?? '').toString().trim().isNotEmpty
                      ? (rawT['judge_name'] ?? '').toString().trim()
                      : 'AKC Judge',
                  'notes': (payload['notes'] ?? '').toString().trim(),
                });
                savedTitleCount++;
              }
            }

            await _loadRosterFromSupabase();
            // Refresh & focus Health tab after saving
            if (savedHealthCount > 0 && mounted) {
              setState(() {
                _healthFocusDogId = savedDogId;
                _healthRefreshCounter++;
                if (savedTitleCount == 0) _tabIndex = 3;
              });
            }
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Saved profile data'
                  '${savedTitleCount > 0 ? " • $savedTitleCount event(s)" : ""}'
                  '${savedHealthCount > 0 ? " • $savedHealthCount health record(s)" : ""}!',
                ),
              ),
            );
            return;
          }

          await _loadRosterFromSupabase();
          messenger.showSnackBar(
            const SnackBar(content: Text('Saved new data & logged changes!')),
          );
        },
      ),
    );
  }

  void _openRegistryImporter() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => RegistryImporterSheet(
        api: _api,
        existingDogs: _dogs,
        onImportConfirmed: (payload, targetDogId) async {
          final messenger = ScaffoldMessenger.of(context);
          final healthItems = (payload['health_records'] as List<dynamic>?) ?? [];
          final sourceSys = (payload['source_system'] ?? 'akc_org').toString();
          final sourceRef = (payload['source_reference'] ?? '').toString();
          final importedAt = (payload['imported_at'] ?? DateTime.now().toUtc().toIso8601String()).toString();

          JsonObj finalPayload = JsonObj.from(payload);
          String? resolvedDogId = targetDogId;

          if (resolvedDogId != null && resolvedDogId.isNotEmpty) {
            final existingIdx = _dogs.indexWhere((d) => d.id == resolvedDogId);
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
              final mergedUpdate = <String, dynamic>{
                ...existingDog.toJson(),
                ...finalPayload,
              };
              await _api.updateDog(resolvedDogId, mergedUpdate);
            }
          } else {
            final regName = (finalPayload['registered_name'] ?? '').toString();
            final callName = (finalPayload['call_name'] ?? '').toString().isNotEmpty
                ? finalPayload['call_name'].toString()
                : (regName.isNotEmpty ? regName.split(' ').last : 'Imported Dog');
            final created = await _api.createDog({
              'call_name': callName,
              'registered_name': regName.isNotEmpty ? regName : callName,
              'akc_number': (finalPayload['akc_number'] ?? '').toString(),
              'microchip_number': (finalPayload['microchip_number'] ?? finalPayload['microchip'] ?? '').toString(),
              'breed': (finalPayload['breed'] ?? 'All-American Dog').toString(),
              'sex': (finalPayload['sex'] ?? 'F').toString(),
              'sire_name': (finalPayload['sire_name'] ?? '').toString(),
              'dam_name': (finalPayload['dam_name'] ?? '').toString(),
              'ofa_url': (finalPayload['ofa_url'] ?? '').toString(),
              'source_system': sourceSys,
              'source_reference': sourceRef,
              'imported_at': importedAt,
            });
            resolvedDogId = created['id']?.toString();
          }

                    if (resolvedDogId != null && resolvedDogId.isNotEmpty && healthItems.isNotEmpty) {
            for (final rawItem in healthItems) {
              if (rawItem is! Map) continue;
              final item = Map<String, dynamic>.from(rawItem);
              final rawCat = (item['record_type'] ?? item['category'] ?? 'ofa_clearance').toString().trim().toLowerCase();
              final recordType = switch (rawCat) {
                'ofa_clearance' || 'ofa' || 'chic' => 'ofa_clearance',
                'dna_panel' || 'dna' || 'genetic' => 'dna_panel',
                'vaccine' || 'vaccines' || 'titer' => 'vaccine',
                _ => 'vet_exam',
              };
              final title = (item['title'] ?? 'Health Record').toString().trim();
              final resultVal = (item['result_or_status'] ?? item['result_value'] ?? '').toString().trim();
              final certNum = (item['cert_number'] ?? item['registry_number'] ?? payload['chic_number'] ?? '').toString().trim();
              final adminDate = (item['administered_date'] ?? item['recorded_date'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString().trim();
              final dueDate = (item['next_due_date'] ?? item['expires_date'] ?? '').toString().trim();
              final provider = (item['provider_name'] ?? '').toString().trim();
              final extraNote = (item['notes'] ?? '').toString().trim();
              final parts = <String>[
                if (extraNote.isNotEmpty) extraNote,
                if (provider.isNotEmpty) 'Provider: $provider',
                'Imported from $sourceSys ($sourceRef) at $importedAt',
              ];

              await _api.createHealthRecord({
                'dog_id': resolvedDogId,
                'record_type': recordType,
                'title': title.isEmpty ? 'Health Record' : title,
                'result_or_status': resultVal,
                'cert_number': certNum,
                'administered_date': adminDate,
                'next_due_date': dueDate,
                'notes': parts.join('\n'),
                'source_system': sourceSys,
                'source_reference': sourceRef,
                'imported_at': importedAt,
              });
            }
            if (mounted) {
              setState(() {
                _healthFocusDogId = resolvedDogId;
                _healthRefreshCounter++;
              });
            }
          }
          
          await _loadRosterFromSupabase();
          messenger.showSnackBar(
            SnackBar(content: Text('Imported & saved with provenance from $sourceSys!')),
          );
        },
      ),
    );
  }

  void _openHeatTrackerSheet([DogProfile? initialDog]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => HeatTrackerSheet(
        api: _api,
        dogs: _dogs,
        initialDog: initialDog,
      ),
    );
  }

  void _openCenterActionMenu() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CenterActionMenu(
        currentTier: _currentTier,
        onQuickLog: _openQuickLogSheet,
        onScanOcr: _openAddNewDataSheet,
        onAddDog: _openAddDogSheet,
        onOpenSubscription: _openSubscriptionSheet,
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
        : (_currentUser?['full_name'] as String? ?? 'K9 Atlas');

    return Scaffold(
      appBar: AppBar(
        title: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  'assets/icons/thumbnail/k9_atlas.png',
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(kennelTitle, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
            Text(_apiStatus, style: const TextStyle(fontSize: 11, color: Colors.teal)),
          ],
        ),
              ),
            ],
          ),
        actions: [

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
            onAddDog: _openAddNewDataSheet,
            onScanOcr: _openAddNewDataSheet,
            onOpenSubscription: _openSubscriptionSheet,
            onOpenAccountMenu: _openWorkspaceSwitcher,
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
                    onPressed: _openAddNewDataSheet,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Data or First Dog to View Path to Title'),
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
            refreshCounter: _healthRefreshCounter,
            focusDogId: _healthFocusDogId,
            onOpenHeatTracker: (dogDyn) {
              DogProfile? matched;
              if (dogDyn is DogProfile) {
                matched = dogDyn;
              } else if (dogDyn is Map) {
                final id = (dogDyn['id'] ?? '').toString();
                for (final d in _dogs) {
                  if (d.id == id) {
                    matched = d;
                    break;
                  }
                }
              }
              _openHeatTrackerSheet(matched);
            },
          ),
          KennelView(
            activeKennelId: _activeKennelId,
            activeKennelName: _activeWorkspaceLabel,
            api: _api,
            currentUser: _currentUser!,
            currentTier: _currentTier,
            dogs: _dogs,
            kennelSocials: _kennelSocials,
            onEditKennelSocials: _openKennelSocialEditor,
            onOpenSubscription: _openSubscriptionSheet,
            onQuickAddDog: _openAddDogSheet,
            onUserUpdated: (updatedUser) async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('tq_user_json', jsonEncode(updatedUser));
              if (mounted) {
                setState(() => _currentUser = updatedUser);
              }
            },
            onSignOut: _signOut,
          ),
          SocialMediaView(
            key: ValueKey('social_${_currentUser?['id'] ?? 'anon'}_$_activeKennelId'),
            api: _api,
            dogs: _dogs,
            kennelName: kennelTitle,
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: FloatingActionButton(
          onPressed: _openCenterActionMenu,
          tooltip: 'Ringside Quick Actions & Add New Data',
          child: const Icon(Icons.add, size: 30),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) {
          K9Haptics.tap();
          setState(() => _tabIndex = i);
        },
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
          NavigationDestination(
            icon: Icon(Icons.share_outlined, color: Color(0xFF1E3A8A)),
            selectedIcon: Icon(Icons.share, color: Color(0xFF1E3A8A)),
            label: 'Social',
          ),
        ],
      ),
    );
  }
}