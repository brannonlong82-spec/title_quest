import 'features/kennel/kennel_view.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/api_client.dart';
import 'features/auth/auth_screen.dart';
import 'features/path_title/path_to_title_view.dart';

void main() {
  runApp(const TitleQuestApp());
}

class DogProfile {
  final String id;
  final String callName;
  final String registeredName;
  final String breed;
  final String sex;
  final String activeSport;
  final String targetCode;
  final String targetName;
  final String socialHandle;
  int earned;
  int requiredCount;
  int majorsEarned;
  int showsEntered;
  List<String> judges;

  DogProfile({
    required this.id,
    required this.callName,
    required this.registeredName,
    required this.breed,
    required this.sex,
    required this.activeSport,
    required this.targetCode,
    required this.targetName,
    required this.socialHandle,
    required this.earned,
    required this.requiredCount,
    this.majorsEarned = 0,
    required this.showsEntered,
    required this.judges,
  });
}

class TitleQuestApp extends StatefulWidget {
  const TitleQuestApp({super.key});

  @override
  State<TitleQuestApp> createState() => _TitleQuestAppState();
}

class _TitleQuestAppState extends State<TitleQuestApp> {
  final _api = TitleQuestApi();
  bool _checkingSession = true;
  Map<String, dynamic>? _currentUser;

  bool _outdoorMode = false;
  int _tabIndex = 0;
  int _selectedDogIdx = 0;

  Map<String, dynamic>? _activeRoadmap;
  bool _loadingRoadmap = false;
  String _apiStatus = 'Connecting to Go API...';

  final List<DogProfile> _dogs = [
    DogProfile(
      id: '11111111-1111-1111-1111-111111111111',
      callName: 'Pippa',
      registeredName: "Starlight's Dancing Queen RN",
      breed: 'Australian Shepherd',
      sex: 'F',
      activeSport: 'conformation',
      targetCode: 'GCH',
      targetName: 'Grand Champion',
      socialHandle: '@PippaTheAussie',
      earned: 11,
      requiredCount: 15,
      majorsEarned: 1,
      showsEntered: 24,
      judges: ['J. Smith', 'M. Davis'],
    ),
    DogProfile(
      id: '22222222-2222-2222-2222-222222222222',
      callName: 'Bowie',
      registeredName: "Starlight's Space Oddity NA",
      breed: 'Australian Shepherd',
      sex: 'M',
      activeSport: 'agility',
      targetCode: 'MACH',
      targetName: 'Master Agility Champion',
      socialHandle: '@BowieRunsAgility',
      earned: 2,
      requiredCount: 3,
      showsEntered: 7,
      judges: ['K. Reynolds'],
    ),
    DogProfile(
      id: '33333333-3333-3333-3333-333333333333',
      callName: 'Simba',
      registeredName: "Starlight's Pride Rock RA",
      breed: 'Golden Retriever',
      sex: 'M',
      activeSport: 'rally',
      targetCode: 'RACH',
      targetName: 'Rally Champion',
      socialHandle: '@StarlightKennels',
      earned: 2,
      requiredCount: 3,
      showsEntered: 5,
      judges: ['L. Vance'],
    ),
    DogProfile(
      id: '44444444-4444-4444-4444-444444444444',
      callName: 'Stormie',
      registeredName: "Starlight's Electric Skies",
      breed: 'Border Collie',
      sex: 'F',
      activeSport: 'obedience',
      targetCode: 'UD',
      targetName: 'Utility Dog',
      socialHandle: '@StarlightKennels',
      earned: 1,
      requiredCount: 3,
      showsEntered: 3,
      judges: ['R. Miller'],
    ),
  ];

  final Map<String, List<ShowHistoryItem>> _historyByDogId = {
    '11111111-1111-1111-1111-111111111111': [
      ShowHistoryItem(
        eventName: 'Greater St. Louis Kennel Club',
        dateLabel: 'Nov 14, 2026',
        className: 'Open Bitch',
        resultBadge: 'WB / BOW • 4-Pt Major',
        judgeName: 'M. Davis',
        isMajorOrQ: true,
      ),
      ShowHistoryItem(
        eventName: 'Midwest Herding Specialty',
        dateLabel: 'Oct 22, 2026',
        className: 'Open Bitch',
        resultBadge: 'Winners Bitch • 2 Pts',
        judgeName: 'J. Smith',
        isMajorOrQ: false,
      ),
    ],
    '22222222-2222-2222-2222-222222222222': [
      ShowHistoryItem(
        eventName: 'Show-Me Agility Club',
        dateLabel: 'Nov 18, 2026',
        className: 'Open Standard 20"',
        resultBadge: 'Q • 1st Place (100)',
        judgeName: 'K. Reynolds',
        isMajorOrQ: true,
      ),
    ],
  };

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
        _currentUser = jsonDecode(savedUserJson) as Map<String, dynamic>;
      }
      try {
        final freshUser = await _api.fetchCurrentUser();
        _currentUser = freshUser;
        await prefs.setString('tq_user_json', jsonEncode(freshUser));
      } catch (_) {
        // Keep cached user if offline, or clear if unauthorized
      }
    }

    if (mounted) {
      setState(() => _checkingSession = false);
      if (_currentUser != null) {
        _loadRoadmapForSelectedDog();
      }
    }
  }

  Future<void> _handleAuthenticated(String token, Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tq_auth_token', token);
    await prefs.setString('tq_user_json', jsonEncode(user));
    _api.authToken = token;

    setState(() {
      _currentUser = user;
    });
    _loadRoadmapForSelectedDog();
  }

  Future<void> _signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('tq_auth_token');
    await prefs.remove('tq_user_json');
    _api.authToken = null;
    setState(() {
      _currentUser = null;
      _tabIndex = 0;
    });
  }

  Future<void> _loadRoadmapForSelectedDog() async {
    setState(() => _loadingRoadmap = true);
    try {
      final dog = _dogs[_selectedDogIdx];
      final data = await _api.fetchRoadmap(dog.targetCode);
      setState(() {
        _activeRoadmap = data;
        _apiStatus = 'Go API Connected • ${_currentUser?['email'] ?? ''}';
      });
    } catch (_) {
      setState(() {
        _apiStatus = 'Offline Mode (Local Cache)';
      });
    } finally {
      if (mounted) setState(() => _loadingRoadmap = false);
    }
  }

  void _openQuickLogSheet([int? dogIndex]) {
    int currentDogIdx = dogIndex ?? _selectedDogIdx;
    final eventCtrl = TextEditingController(text: 'Heartland Kennel Club');
    final judgeCtrl = TextEditingController();
    int dogsDefeated = 11;
    int livePoints = 3;
    bool liveMajor = true;
    String perfOutcome = 'q';

    Future<void> recalcPoints(StateSetter setSheetState) async {
      final dog = _dogs[currentDogIdx];
      if (dog.activeSport != 'conformation') return;
      try {
        final division = (_currentUser?['akc_division'] as String?)?.isNotEmpty == true
            ? _currentUser!['akc_division'] as String
            : 'Division 4 (Midwest)';
        final res = await _api.calculatePoints(
          division: division,
          breed: dog.breed,
          sex: dog.sex,
          dogsDefeated: dogsDefeated,
        );
        setSheetState(() {
          livePoints = res['points_earned'] ?? 0;
          liveMajor = res['is_major'] ?? false;
        });
      } catch (_) {
        setSheetState(() {
          livePoints = dogsDefeated >= 11 ? 3 : (dogsDefeated >= 2 ? 1 : 0);
          liveMajor = livePoints >= 3;
        });
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final dog = _dogs[currentDogIdx];
          final isConf = dog.activeSport == 'conformation';

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '15-Second Ringside Quick-Log',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                    Chip(label: Text(dog.activeSport.toUpperCase())),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _dogs.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) => ChoiceChip(
                      label: Text(_dogs[idx].callName),
                      selected: idx == currentDogIdx,
                      onSelected: (_) {
                        setSheetState(() => currentDogIdx = idx);
                        recalcPoints(setSheetState);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: eventCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Show / Trial Name',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                if (isConf) ...[
                  Row(
                    children: [
                      const Text('Dogs Defeated: ', style: TextStyle(fontWeight: FontWeight.w600)),
                      IconButton(
                        onPressed: () {
                          setSheetState(() => dogsDefeated = (dogsDefeated - 1).clamp(0, 100));
                          recalcPoints(setSheetState);
                        },
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text('$dogsDefeated', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      IconButton(
                        onPressed: () {
                          setSheetState(() => dogsDefeated++);
                          recalcPoints(setSheetState);
                        },
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                      const Spacer(),
                      Chip(
                        backgroundColor: liveMajor ? Colors.amber.shade200 : Colors.blue.shade100,
                        label: Text(
                          liveMajor ? '$livePoints-Pt MAJOR' : '$livePoints Pt(s)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'q', label: Text('Q (Qualifying)')),
                      ButtonSegment(value: 'nq', label: Text('NQ')),
                      ButtonSegment(value: 'absent', label: Text('Absent')),
                    ],
                    selected: {perfOutcome},
                    onSelectionChanged: (s) => setSheetState(() => perfOutcome = s.first),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: judgeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Judge Name (e.g., R. Vance)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Save Result'),
                    onPressed: () async {
                      final judge = judgeCtrl.text.trim().isEmpty ? 'R. Vance' : judgeCtrl.text.trim();
                      Navigator.pop(ctx);

                      try {
                        await _api.submitRingsideLog(
                          dogId: dog.id,
                          eventName: eventCtrl.text,
                          sport: dog.activeSport,
                          className: isConf ? 'Open Bitch' : 'Regular Class',
                          outcome: isConf ? 'winners' : perfOutcome,
                          dogsDefeated: isConf ? dogsDefeated : 0,
                          judgeName: judge,
                        );
                      } catch (_) {}

                      setState(() {
                        dog.showsEntered++;
                        String badge = 'Show Entry';
                        bool highlight = false;
                        if (isConf) {
                          dog.earned += livePoints;
                          if (liveMajor) {
                            dog.majorsEarned++;
                            badge = 'WB • $livePoints-Pt MAJOR';
                            highlight = true;
                          } else {
                            badge = 'WB • $livePoints Pt(s)';
                          }
                        } else if (perfOutcome == 'q') {
                          dog.earned++;
                          badge = 'Q • Qualifying Leg';
                          highlight = true;
                        } else {
                          badge = perfOutcome.toUpperCase();
                        }

                        if (!dog.judges.contains(judge)) {
                          dog.judges.add(judge);
                        }

                        _historyByDogId.putIfAbsent(dog.id, () => []);
                        _historyByDogId[dog.id]!.insert(
                          0,
                          ShowHistoryItem(
                            eventName: eventCtrl.text,
                            dateLabel: 'Today • Ringside Log',
                            className: isConf ? 'Open Bitch' : 'Regular Class',
                            resultBadge: badge,
                            judgeName: judge,
                            isMajorOrQ: highlight,
                          ),
                        );
                      });

                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Saved! ${dog.callName}: ${dog.earned}/${dog.requiredCount} ${isConf ? "pts" : "Qs"} (${dog.showsEntered} shows)',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1E3A8A),
        surface: _outdoorMode ? Colors.white : const Color(0xFFF8FAFC),
      ),
      cardTheme: CardThemeData(
        elevation: _outdoorMode ? 0 : 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: _outdoorMode ? Colors.black : const Color(0xFFE2E8F0),
            width: _outdoorMode ? 2.0 : 1.0,
          ),
        ),
      ),
    );

    if (_checkingSession) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    if (_currentUser == null) {
      return MaterialApp(
        title: 'Title Quest — Sign In',
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: AuthScreen(
          api: _api,
          onAuthenticated: _handleAuthenticated,
        ),
      );
    }

    final kennelTitle = (_currentUser?['kennel_name'] as String?)?.isNotEmpty == true
        ? _currentUser!['kennel_name'] as String
        : (_currentUser?['full_name'] as String? ?? 'Title Quest');

    return MaterialApp(
      title: 'Title Quest',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(kennelTitle, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
              Text(_apiStatus, style: const TextStyle(fontSize: 11, color: Colors.teal)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Outdoor High-Contrast Mode',
              icon: Icon(_outdoorMode ? Icons.wb_sunny : Icons.wb_sunny_outlined),
              onPressed: () => setState(() => _outdoorMode = !_outdoorMode),
            ),
          ],
        ),
        body: IndexedStack(
          index: _tabIndex,
          children: [
            // TAB 0: MY TEAM
            ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: _dogs.length,
              itemBuilder: (ctx, idx) {
                final d = _dogs[idx];
                final isConf = d.activeSport == 'conformation';
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      setState(() {
                        _selectedDogIdx = idx;
                        _tabIndex = 1;
                      });
                      _loadRoadmapForSelectedDog();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: const Color(0xFF1E3A8A),
                                child: Text(
                                  d.callName[0],
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(d.callName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                        const SizedBox(width: 8),
                                        Text(d.socialHandle, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                                      ],
                                    ),
                                    Text('${d.registeredName} • ${d.breed}', style: const TextStyle(fontSize: 12)),
                                  ],
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => _openQuickLogSheet(idx),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Log'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LinearProgressIndicator(
                            value: (d.earned / d.requiredCount).clamp(0.0, 1.0),
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isConf
                                ? 'Goal: ${d.targetCode} — ${d.earned}/${d.requiredCount} Pts • ${d.majorsEarned}/2 Majors • ${d.showsEntered} Shows'
                                : 'Goal: ${d.targetCode} — ${d.earned}/${d.requiredCount} Legs • ${d.judges.length} Judges • ${d.showsEntered} Trials',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),

            // TAB 1: PATH TO TITLE
            PathToTitleView(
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
            ),

            // TAB 2: TRIALS
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Smart Event Discovery & Show Day Live\n\nGoal-matched trials, unseen judge alerts, and overlapping ring conflict warnings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),

            // TAB 3: KENNEL (Back-Office, Roster, Co-Owners, Expenses, Entry PDFs & Tiers)
            KennelView(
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
              }) {
                setState(() {
                  _dogs.add(
                    DogProfile(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      callName: callName,
                      registeredName: registeredName,
                      breed: breed,
                      sex: sex,
                      activeSport: sport,
                      targetCode: targetCode,
                      targetName: targetName,
                      socialHandle: socialHandle,
                      earned: 0,
                      requiredCount: sport == 'conformation' ? 15 : 3,
                      showsEntered: 0,
                      judges: [],
                    ),
                  );
                });
              },
              onSignOut: _signOut,
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _openQuickLogSheet(),
          tooltip: 'Ringside Quick-Log',
          child: const Icon(Icons.add, size: 30),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.pets), label: 'My Team'),
            NavigationDestination(icon: Icon(Icons.emoji_events), label: 'Path to Title'),
            NavigationDestination(icon: Icon(Icons.calendar_month), label: 'Trials'),
            NavigationDestination(icon: Icon(Icons.house_siding), label: 'Kennel'),
          ],
        ),
      ),
    );
  }
}