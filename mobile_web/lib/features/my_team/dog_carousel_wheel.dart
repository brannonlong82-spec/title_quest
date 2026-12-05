import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/dog_profile.dart';

class DogCarouselWheel extends StatefulWidget {
  final List<DogProfile> dogs;
  final int selectedIndex;
  final int maxWheelDogs;
  final ValueChanged<int>? onSelectedIndexChanged;
  final Widget Function(BuildContext context, DogProfile dog, int originalIndex, bool isFocused) cardBuilder;

  const DogCarouselWheel({
    super.key,
    required this.dogs,
    this.selectedIndex = 0,
    this.maxWheelDogs = 5,
    this.onSelectedIndexChanged,
    required this.cardBuilder,
  });

  @override
  State<DogCarouselWheel> createState() => _DogCarouselWheelState();
}

class _DogCarouselWheelState extends State<DogCarouselWheel>
    with SingleTickerProviderStateMixin {
  static final RegExp _titleTokenRegex = RegExp(
    r'\b(GCHG|GCHS|GCH|CH|OTCH|MACH|PACH|RACH|RM|RAE|RE|RA|RN|UDX|UD|CDX|CD|MXB|MXJB|MX|MXJ|AX|AXJ|OA|OAJ|NA|NAJ|SH|MH|JH|SC|FC|DC|SCD|SCE|SCM|SCA|SEN|SEA|SEM|SES|SHDN|SHDA|SHDM|SHDS|TKN|TKI|TKA|TKP|CGCA|CGCU|CGC|THDD|THD|NAAD|NBAD|CA|FCAT|BCAT)\b',
  );

  final TextEditingController _searchCtrl = TextEditingController();
  late final AnimationController _animCtrl;

  String _query = '';
  String _selectedBreed = 'ALL';
  String _selectedSport = 'ALL';
  String _selectedSex = 'ALL';
  String _selectedEarnedTitle = 'ALL';
  String _selectedAgeStage = 'ALL'; // ALL, PUPPY (0-12m), ADULT (1-8y), SENIOR (8y+)

  double _wheelPos = 0.0;
  double _animStart = 0.0;
  double _animEnd = 0.0;
  int _lastNotifiedSlot = -1;

  bool get _hasActiveFilters =>
      _query.trim().isNotEmpty ||
      _selectedBreed != 'ALL' ||
      _selectedSport != 'ALL' ||
      _selectedSex != 'ALL' ||
      _selectedEarnedTitle != 'ALL' ||
      _selectedAgeStage != 'ALL';

  List<String> _extractEarnedTitles(DogProfile dog) {
    final found = <String>{};
    final sources = [dog.registeredName, dog.targetCode, dog.targetName];
    for (final src in sources) {
      for (final m in _titleTokenRegex.allMatches(src.toUpperCase())) {
        final code = m.group(1);
        if (code != null && code.isNotEmpty) {
          found.add(code);
        }
      }
    }
    final sorted = found.toList()..sort();
    return sorted;
  }

  List<String> get _availableEarnedTitles {
    final set = <String>{};
    for (final d in widget.dogs) {
      set.addAll(_extractEarnedTitles(d));
    }
    final list = set.toList()..sort();
    return ['ALL', ...list];
  }

  DateTime? _tryParseDogDob(DogProfile dog) {
    try {
      final dynamic dyn = dog;
      final dynamic raw = dyn.dateOfBirth;
      if (raw == null) return null;
      if (raw is DateTime) return raw;
      final s = raw.toString().trim();
      if (s.isEmpty) return null;
      return DateTime.tryParse(s);
    } catch (_) {
      return null;
    }
  }

  String? _classifyAgeStage(DogProfile dog) {
    final dob = _tryParseDogDob(dog);
    if (dob == null) return null;
    final now = DateTime.now();
    if (dob.isAfter(now)) return 'PUPPY';

    int months = (now.year - dob.year) * 12 + (now.month - dob.month);
    if (now.day < dob.day) months -= 1;
    if (months < 0) months = 0;

    final double years = months / 12.0;
    if (months <= 12) return 'PUPPY';
    if (years < 8.0) return 'ADULT';
    return 'SENIOR';
  }

  String _formatAgeStageLabel(String code) {
    switch (code) {
      case 'PUPPY':
        return 'Puppy (0-12 mo)';
      case 'ADULT':
        return 'Adult (1-8 yrs)';
      case 'SENIOR':
        return 'Senior (8+ yrs)';
      default:
        return 'All Ages';
    }
  }

  List<String> get _availableBreeds {
    final set = <String>{};
    for (final d in widget.dogs) {
      final b = d.breed.trim();
      if (b.isNotEmpty) set.add(b);
    }
    final list = set.toList()..sort();
    return ['ALL', ...list];
  }

  List<String> get _availableSports {
    final set = <String>{};
    for (final d in widget.dogs) {
      final s = d.activeSport.trim().toLowerCase();
      if (s.isNotEmpty) set.add(s);
    }
    final list = set.toList()..sort();
    return ['ALL', ...list];
  }

  String _formatSportLabel(String raw) {
    if (raw == 'ALL') return 'All Sports';
    return raw
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  String _formatSexLabel(String raw) {
    switch (raw.toUpperCase()) {
      case 'F':
        return 'Female';
      case 'M':
        return 'Male';
      default:
        return 'All Sexes';
    }
  }

  List<int> get _filteredOriginalIndices {
    final q = _query.trim().toLowerCase();
    final cap = widget.maxWheelDogs > 0 ? widget.maxWheelDogs : 5;
    final indices = <int>[];
    for (int i = 0; i < widget.dogs.length && indices.length < cap; i++) {
      final d = widget.dogs[i];
      if (_selectedBreed != 'ALL' && d.breed.trim().toLowerCase() != _selectedBreed.toLowerCase()) {
        continue;
      }
      if (_selectedSport != 'ALL' && d.activeSport.trim().toLowerCase() != _selectedSport.toLowerCase()) {
        continue;
      }
      if (_selectedSex != 'ALL' && d.sex.trim().toUpperCase() != _selectedSex.toUpperCase()) {
        continue;
      }
      if (_selectedEarnedTitle != 'ALL') {
        final dogTitles = _extractEarnedTitles(d);
        if (!dogTitles.contains(_selectedEarnedTitle.toUpperCase())) {
          continue;
        }
      }
      if (_selectedAgeStage != 'ALL') {
        final stage = _classifyAgeStage(d);
        if (stage != _selectedAgeStage) {
          continue;
        }
      }
      if (q.isNotEmpty) {
        final titlesText = _extractEarnedTitles(d).join(' ').toLowerCase();
        final matchesText = d.callName.toLowerCase().contains(q) ||
            d.registeredName.toLowerCase().contains(q) ||
            d.breed.toLowerCase().contains(q) ||
            d.targetCode.toLowerCase().contains(q) ||
            d.targetName.toLowerCase().contains(q) ||
            d.activeSport.toLowerCase().contains(q) ||
            titlesText.contains(q);
        if (!matchesText) continue;
      }
      indices.add(i);
    }
    return indices;
  }

  int _wrappedSlot(double pos, int count) {
    if (count <= 0) return 0;
    return ((pos.round() % count) + count) % count;
  }

  @override
  void initState() {
    super.initState();
    final initSlot = widget.dogs.isEmpty
        ? 0
        : widget.selectedIndex.clamp(0, widget.dogs.length - 1);
    _wheelPos = initSlot.toDouble();
    _lastNotifiedSlot = initSlot;

    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_animCtrl.value);
        setState(() {
          _wheelPos = _animStart + (_animEnd - _animStart) * t;
        });
        _notifySlotIfChanged();
      });
  }

  void _notifySlotIfChanged() {
    final filtered = _filteredOriginalIndices;
    if (filtered.isEmpty) return;
    final slot = _wrappedSlot(_wheelPos, filtered.length);
    if (slot != _lastNotifiedSlot) {
      _lastNotifiedSlot = slot;
      HapticFeedback.selectionClick();
      widget.onSelectedIndexChanged?.call(filtered[slot]);
    }
  }

  void _animateToPosition(double targetPos) {
    _animCtrl.stop();
    _animStart = _wheelPos;
    _animEnd = targetPos;
    _animCtrl.forward(from: 0.0);
  }

  void _stepBy(int deltaSteps) {
    final filtered = _filteredOriginalIndices;
    if (filtered.length <= 1) return;
    final baseTarget = _animCtrl.isAnimating ? _animEnd.roundToDouble() : _wheelPos.roundToDouble();
    _animateToPosition(baseTarget + deltaSteps);
  }

  void _spinShortestToSlot(int targetSlot) {
    final filtered = _filteredOriginalIndices;
    final count = filtered.length;
    if (count <= 1) return;
    double diff = (targetSlot - _wheelPos) % count;
    if (diff > count / 2.0) diff -= count;
    if (diff <= -count / 2.0) diff += count;
    _animateToPosition(_wheelPos + diff);
  }

  void _resetAllFilters() {
    _searchCtrl.clear();
    _query = '';
    _selectedBreed = 'ALL';
    _selectedSport = 'ALL';
    _selectedSex = 'ALL';
    _selectedEarnedTitle = 'ALL';
    _selectedAgeStage = 'ALL';
  }

  void _openSelectorAndFilterSheet(BuildContext context, List<int> filtered, int activeSlot) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final localFiltered = _filteredOriginalIndices;
            final breeds = _availableBreeds;
            final sports = _availableSports;
            final earnedTitles = _availableEarnedTitles;

            void refreshBoth(VoidCallback fn) {
              _animCtrl.stop();
              fn();
              setState(() {
                _wheelPos = 0.0;
                _lastNotifiedSlot = 0;
              });
              setSheetState(() {});
              final next = _filteredOriginalIndices;
              if (next.isNotEmpty) {
                widget.onSelectedIndexChanged?.call(next.first);
              }
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  MediaQuery.of(ctx).viewInsets.bottom + 18,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Select Dog, Search & Filter',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        if (_hasActiveFilters)
                          TextButton(
                            onPressed: () {
                              refreshBoth(_resetAllFilters);
                            },
                            child: const Text('Reset All'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Search bar inside the menu
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (val) {
                        refreshBoth(() => _query = val);
                      },
                      decoration: InputDecoration(
                        hintText: 'Search name, breed, sport, title, or age...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  refreshBoth(() => _query = '');
                                },
                              )
                            : null,
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Filter section: Breed, Sport Goal, Sex, Earned Title, Age Range
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Filters',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF475569)),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: breeds.contains(_selectedBreed) ? _selectedBreed : 'ALL',
                                  decoration: const InputDecoration(
                                    labelText: 'Breed',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(),
                                  ),
                                  items: breeds
                                      .map((b) => DropdownMenuItem(
                                            value: b,
                                            child: Text(
                                              b == 'ALL' ? 'All Breeds' : b,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) refreshBoth(() => _selectedBreed = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: sports.contains(_selectedSport) ? _selectedSport : 'ALL',
                                  decoration: const InputDecoration(
                                    labelText: 'Sport Goal',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(),
                                  ),
                                  items: sports
                                      .map((s) => DropdownMenuItem(
                                            value: s,
                                            child: Text(
                                              _formatSportLabel(s),
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) refreshBoth(() => _selectedSport = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 104,
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: _selectedSex,
                                  decoration: const InputDecoration(
                                    labelText: 'Sex',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                    border: OutlineInputBorder(),
                                  ),
                                  items: const [
                                    DropdownMenuItem(value: 'ALL', child: Text('All', style: TextStyle(fontSize: 12))),
                                    DropdownMenuItem(value: 'F', child: Text('Female', style: TextStyle(fontSize: 12))),
                                    DropdownMenuItem(value: 'M', child: Text('Male', style: TextStyle(fontSize: 12))),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) refreshBoth(() => _selectedSex = v);
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: earnedTitles.contains(_selectedEarnedTitle) ? _selectedEarnedTitle : 'ALL',
                                  decoration: const InputDecoration(
                                    labelText: 'Earned Title',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(),
                                  ),
                                  items: earnedTitles
                                      .map((t) => DropdownMenuItem(
                                            value: t,
                                            child: Text(
                                              t == 'ALL' ? 'All Earned Titles' : t,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) refreshBoth(() => _selectedEarnedTitle = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: _selectedAgeStage,
                                  decoration: const InputDecoration(
                                    labelText: 'Dog Age Stage',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(),
                                  ),
                                  items: const [
                                    DropdownMenuItem(value: 'ALL', child: Text('All Ages', style: TextStyle(fontSize: 12))),
                                    DropdownMenuItem(value: 'PUPPY', child: Text('Puppy (0-12 mo)', style: TextStyle(fontSize: 12))),
                                    DropdownMenuItem(value: 'ADULT', child: Text('Adult (1-8 yrs)', style: TextStyle(fontSize: 12))),
                                    DropdownMenuItem(value: 'SENIOR', child: Text('Senior (8+ yrs)', style: TextStyle(fontSize: 12))),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) refreshBoth(() => _selectedAgeStage = v);
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Matching dogs list
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: localFiltered.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                'No dogs match the current search or filters.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.blueGrey, fontSize: 12.5),
                              ),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: localFiltered.length,
                              itemBuilder: (_, s) {
                                final dog = widget.dogs[localFiltered[s]];
                                final isCurrent = s == activeSlot;
                                final titles = _extractEarnedTitles(dog);
                                final ageStage = _classifyAgeStage(dog);
                                final parts = <String>[
                                  dog.breed,
                                  _formatSportLabel(dog.activeSport),
                                  _formatSexLabel(dog.sex),
                                  if (ageStage != null) _formatAgeStageLabel(ageStage),
                                  if (titles.isNotEmpty) 'Titles: ${titles.join(", ")}',
                                ];
                                return ListTile(
                                  dense: true,
                                  selected: isCurrent,
                                  leading: Icon(
                                    isCurrent ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                                    size: 18,
                                    color: const Color(0xFF1E3A8A),
                                  ),
                                  title: Text(
                                    '${dog.callName} (${dog.targetCode})',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: Text(
                                    parts.join(' \u2022 '),
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  onTap: () {
                                    Navigator.of(sheetCtx).pop();
                                    _spinShortestToSlot(s);
                                    widget.onSelectedIndexChanged?.call(localFiltered[s]);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Widget _buildSideSpinButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    required double size,
  }) {
    final enabled = onPressed != null;
    return Material(
      color: enabled ? const Color(0xFF1E3A8A) : const Color(0xFFE2E8F0),
      shape: CircleBorder(
        side: BorderSide(
          color: enabled ? const Color(0xFFD97706) : Colors.transparent,
          width: 2.0,
        ),
      ),
      elevation: enabled ? 5 : 0,
      shadowColor: Colors.black38,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: size * 0.58,
              color: enabled ? Colors.white : const Color(0xFF94A3B8),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredOriginalIndices;
    final count = filtered.length;
    final activeSlot = _wrappedSlot(_wheelPos, count);

    final selectorLabel = count == 0
        ? 'No matching dogs'
        : '${widget.dogs[filtered[activeSlot]].callName} (${widget.dogs[filtered[activeSlot]].targetCode}) \u2022 ${activeSlot + 1}/$count';

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final isCompact = maxW < 520;
        final double cardW = isCompact ? 216.0 : 255.0;
        final double cardH = cardW * (3.5 / 2.5);
        final double stageH = cardH + 42.0;
        final double sideBtnSize = isCompact ? 44.0 : 52.0;
        final double sidePad = isCompact ? 6.0 : 16.0;
        final double maxSafeRadiusX = ((maxW / 2.0) - sideBtnSize - sidePad - (cardW * 0.28)).clamp(82.0, 310.0);
        final double radiusX = math.min(maxW * (isCompact ? 0.27 : 0.31), maxSafeRadiusX).clamp(82.0, 310.0);
        final double radiusY = isCompact ? 16.0 : 22.0;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isCompact ? maxW - 32 : 300,
                  ),
                  child: IntrinsicWidth(
                    child: Material(
                      color: Theme.of(context).colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: _hasActiveFilters ? const Color(0xFF1E3A8A) : const Color(0xFFCBD5E1),
                          width: _hasActiveFilters ? 1.5 : 1.0,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openSelectorAndFilterSheet(context, filtered, activeSlot),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _hasActiveFilters ? Icons.filter_list : Icons.pets,
                                size: 16,
                                color: const Color(0xFF1E3A8A),
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  selectorLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.arrow_drop_down, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                child: Column(
                  children: [
                    const Icon(Icons.pets, size: 32, color: Colors.blueGrey),
                    const SizedBox(height: 6),
                    const Text('No dogs match current filters', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _resetAllFilters();
                          _wheelPos = 0.0;
                        });
                      },
                      child: const Text('Reset Filters'),
                    ),
                  ],
                ),
              )
            else ...[
              Listener(
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent && count > 1) {
                    final delta = event.scrollDelta.dx.abs() > event.scrollDelta.dy.abs()
                        ? event.scrollDelta.dx
                        : event.scrollDelta.dy;
                    if (delta.abs() > 4) {
                      _stepBy(delta > 0 ? 1 : -1);
                    }
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => _animCtrl.stop(),
                  onHorizontalDragUpdate: (details) {
                    if (count <= 1) return;
                    setState(() {
                      _wheelPos -= details.delta.dx / 170.0;
                    });
                    _notifySlotIfChanged();
                  },
                  onHorizontalDragEnd: (details) {
                    if (count <= 1) return;
                    final vx = details.velocity.pixelsPerSecond.dx;
                    final flingCards = (-vx / 750.0).clamp(-2.0, 2.0);
                    _animateToPosition((_wheelPos + flingCards).roundToDouble());
                  },
                  child: SizedBox(
                    width: maxW,
                    height: stageH,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _WheelOrbitPainter(
                              radiusX: radiusX * 1.05,
                              radiusY: radiusY + 14.0,
                              itemCount: count,
                              wheelPos: _wheelPos,
                            ),
                          ),
                        ),
                        ..._buildSortedWheelCards(
                          context: context,
                          filtered: filtered,
                          activeSlot: activeSlot,
                          stageW: maxW,
                          stageH: stageH,
                          cardW: cardW,
                          cardH: cardH,
                          radiusX: radiusX,
                          radiusY: radiusY,
                        ),
                        Positioned(
                          left: sidePad,
                          top: (stageH - sideBtnSize) / 2.0,
                          child: _buildSideSpinButton(
                            icon: Icons.chevron_left_rounded,
                            tooltip: 'Spin Wheel Left',
                            onPressed: count <= 1 ? null : () => _stepBy(-1),
                            size: sideBtnSize,
                          ),
                        ),
                        Positioned(
                          right: sidePad,
                          top: (stageH - sideBtnSize) / 2.0,
                          child: _buildSideSpinButton(
                            icon: Icons.chevron_right_rounded,
                            tooltip: 'Spin Wheel Right',
                            onPressed: count <= 1 ? null : () => _stepBy(1),
                            size: sideBtnSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(count, (slot) {
                        final d = widget.dogs[filtered[slot]];
                        final selected = slot == activeSlot;
                        final initial = d.callName.isNotEmpty ? d.callName[0].toUpperCase() : '?';
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => _spinShortestToSlot(slot),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: EdgeInsets.symmetric(horizontal: selected ? 10 : 5, vertical: 4),
                              decoration: BoxDecoration(
                                color: selected ? const Color(0xFF1E3A8A) : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: selected ? const Color(0xFFD97706) : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 9.5,
                                    backgroundColor: selected ? const Color(0xFFD97706) : const Color(0xFF64748B),
                                    child: Text(
                                      initial,
                                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  if (selected) ...[
                                    const SizedBox(width: 5),
                                    Text(
                                      '${d.callName} (${slot + 1}/$count)',
                                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _buildSortedWheelCards({
    required BuildContext context,
    required List<int> filtered,
    required int activeSlot,
    required double stageW,
    required double stageH,
    required double cardW,
    required double cardH,
    required double radiusX,
    required double radiusY,
  }) {
    final count = filtered.length;
    final entries = <_WheelEntry>[];

    for (int slot = 0; slot < count; slot++) {
      double delta = 0.0;
      double theta = 0.0;
      if (count > 1) {
        delta = (slot - _wheelPos) % count;
        if (delta > count / 2.0) delta -= count;
        if (delta <= -count / 2.0) delta += count;
        theta = (delta / count) * 2.0 * math.pi;
      }
      final cosT = math.cos(theta);
      if (count > 8 && cosT < -0.55) continue;
      entries.add(_WheelEntry(
        slot: slot,
        origIdx: filtered[slot],
        deltaAbs: delta.abs(),
        sinT: math.sin(theta),
        cosT: cosT,
      ));
    }

    entries.sort((a, b) => a.cosT.compareTo(b.cosT));
    final centerX = stageW / 2.0;
    final centerY = stageH / 2.0 - 2.0;

    return entries.map((e) {
      final depth01 = ((e.cosT + 1.0) / 2.0).clamp(0.0, 1.0);
      final x = count == 1 ? 0.0 : e.sinT * radiusX;
      final y = count == 1 ? 0.0 : (e.cosT * radiusY) - 4.0;
      final double focusFactor = count == 1 ? 1.0 : (1.0 - e.deltaAbs).clamp(0.0, 1.0);
      final double scale = 0.50 + (0.50 * Curves.easeOutCubic.transform(focusFactor));
      final double opacity = count == 1 ? 1.0 : (0.60 + (0.40 * depth01)).clamp(0.60, 1.0);
      final isFocused = e.slot == activeSlot && e.deltaAbs < 0.45;

      return Positioned(
        key: ValueKey('wheel_dog_${e.origIdx}'),
        left: centerX + x - (cardW / 2.0),
        top: centerY + y - (cardH / 2.0),
        width: cardW,
        height: cardH,
        child: Transform.scale(
          scale: scale,
          alignment: Alignment.center,
          child: Opacity(
            opacity: opacity,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: isFocused ? null : () => _spinShortestToSlot(e.slot),
              child: IgnorePointer(
                ignoring: !isFocused,
                child: widget.cardBuilder(context, widget.dogs[e.origIdx], e.origIdx, isFocused),
              ),
            ),
          ),
        ),
      );
    }).toList();
  }
}

class _WheelEntry {
  final int slot;
  final int origIdx;
  final double deltaAbs;
  final double sinT;
  final double cosT;

  const _WheelEntry({
    required this.slot,
    required this.origIdx,
    required this.deltaAbs,
    required this.sinT,
    required this.cosT,
  });
}

class _WheelOrbitPainter extends CustomPainter {
  final double radiusX;
  final double radiusY;
  final int itemCount;
  final double wheelPos;

  const _WheelOrbitPainter({
    required this.radiusX,
    required this.radiusY,
    required this.itemCount,
    required this.wheelPos,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (itemCount <= 1) return;
    final cx = size.width / 2.0;
    final cy = size.height - 24.0;
    final rect = Rect.fromCenter(center: Offset(cx, cy), width: radiusX * 2.0, height: radiusY * 1.45);
    final fillPaint = Paint()
      ..shader = RadialGradient(
        colors: [const Color(0xFF1E3A8A).withValues(alpha: 0.07), const Color(0xFF1E3A8A).withValues(alpha: 0.0)],
      ).createShader(rect);
    canvas.drawOval(rect, fillPaint);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.38);
    canvas.drawOval(rect, ringPaint);

    final frontArcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = const Color(0xFFD97706).withValues(alpha: 0.55);
    canvas.drawArc(rect, 0.15 * math.pi, 0.70 * math.pi, false, frontArcPaint);
  }

  @override
  bool shouldRepaint(covariant _WheelOrbitPainter oldDelegate) {
    return oldDelegate.wheelPos != wheelPos ||
        oldDelegate.itemCount != itemCount ||
        oldDelegate.radiusX != radiusX;
  }
}