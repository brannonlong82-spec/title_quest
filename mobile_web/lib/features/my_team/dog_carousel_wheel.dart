import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/dog_profile.dart';

class DogCarouselWheel extends StatefulWidget {
  final List<DogProfile> dogs;
  final int selectedIndex;
  final ValueChanged<int>? onSelectedIndexChanged;
  final Widget Function(BuildContext context, DogProfile dog, int originalIndex, bool isFocused) cardBuilder;
  final double cardHeight;

  const DogCarouselWheel({
    super.key,
    required this.dogs,
    this.selectedIndex = 0,
    this.onSelectedIndexChanged,
    required this.cardBuilder,
    this.cardHeight = 148,
  });

  @override
  State<DogCarouselWheel> createState() => _DogCarouselWheelState();
}

class _DogCarouselWheelState extends State<DogCarouselWheel> {
  late PageController _pageCtrl;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  double _currentPage = 0.0;
  double _activeFraction = 0.46;

  List<int> get _filteredOriginalIndices {
    final q = _query.trim().toLowerCase();
    final indices = <int>[];
    for (int i = 0; i < widget.dogs.length; i++) {
      final d = widget.dogs[i];
      if (q.isEmpty) {
        indices.add(i);
        continue;
      }
      final callName = d.callName.toLowerCase();
      final regName = d.registeredName.toLowerCase();
      final breed = d.breed.toLowerCase();
      final code = d.targetCode.toLowerCase();
      final sport = d.activeSport.toLowerCase();
      if (callName.contains(q) ||
          regName.contains(q) ||
          breed.contains(q) ||
          code.contains(q) ||
          sport.contains(q)) {
        indices.add(i);
      }
    }
    return indices;
  }

  void _onScroll() {
    if (mounted && _pageCtrl.hasClients) {
      final p = _pageCtrl.page;
      if (p != null && p.isFinite && (p - _currentPage).abs() > 0.001) {
        setState(() {
          _currentPage = p;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.dogs.isEmpty
        ? 0
        : widget.selectedIndex.clamp(0, widget.dogs.length - 1);
    _currentPage = initial.toDouble();
    _pageCtrl = PageController(
      initialPage: initial,
      viewportFraction: _activeFraction,
    )..addListener(_onScroll);
  }

  void _syncViewportFraction(double maxWidth, int currentPageIdx) {
    final desired = maxWidth >= 820
        ? 0.44
        : (maxWidth >= 560 ? 0.62 : 0.82);
    if ((_activeFraction - desired).abs() > 0.01) {
      final oldCtrl = _pageCtrl;
      oldCtrl.removeListener(_onScroll);
      WidgetsBinding.instance.addPostFrameCallback((_) => oldCtrl.dispose());
      _activeFraction = desired;
      _pageCtrl = PageController(
        initialPage: currentPageIdx,
        viewportFraction: _activeFraction,
      )..addListener(_onScroll);
    }
  }

  @override
  void didUpdateWidget(covariant DogCarouselWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final filtered = _filteredOriginalIndices;
    if (filtered.isNotEmpty && _pageCtrl.hasClients) {
      final maxPage = filtered.length - 1;
      if (_currentPage > maxPage) {
        _pageCtrl.jumpToPage(maxPage);
      }
    }
  }

  @override
  void dispose() {
    _pageCtrl.removeListener(_onScroll);
    _pageCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _spinToFilteredPosition(int targetFilteredIdx) {
    final filtered = _filteredOriginalIndices;
    if (filtered.isEmpty || !_pageCtrl.hasClients) return;
    final wrapped = (targetFilteredIdx % filtered.length + filtered.length) % filtered.length;
    HapticFeedback.selectionClick();
    _pageCtrl.animateToPage(
      wrapped,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredOriginalIndices;
    final safePage = _currentPage.isFinite ? _currentPage : 0.0;
    final activeFilteredIdx = filtered.isEmpty
        ? 0
        : safePage.round().clamp(0, filtered.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        _syncViewportFraction(constraints.maxWidth, activeFilteredIdx);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Compact Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: SizedBox(
                height: 38,
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(fontSize: 13),
                  onChanged: (val) {
                    setState(() {
                      _query = val;
                      _currentPage = 0;
                    });
                    if (_pageCtrl.hasClients) {
                      _pageCtrl.jumpToPage(0);
                    }
                    final next = _filteredOriginalIndices;
                    if (next.isNotEmpty) {
                      widget.onSelectedIndexChanged?.call(next.first);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Search dog by name, breed, sport, or title (e.g. GCH)...',
                    hintStyle: const TextStyle(fontSize: 12.5),
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {
                                _query = '';
                                _currentPage = 0;
                              });
                              if (_pageCtrl.hasClients) {
                                _pageCtrl.jumpToPage(0);
                              }
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),

            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                child: Column(
                  children: [
                    const Icon(Icons.pets, size: 32, color: Colors.blueGrey),
                    const SizedBox(height: 6),
                    Text(
                      'No dogs match "$_query"',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    TextButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                      child: const Text('Show All Dogs'),
                    ),
                  ],
                ),
              )
            else ...[
              // 2. Multi-Card 3D Carousel Wheel
              SizedBox(
                height: widget.cardHeight,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.trackpad,
                    },
                  ),
                  child: PageView.builder(
                    controller: _pageCtrl,
                    clipBehavior: Clip.none,
                    itemCount: filtered.length,
                    onPageChanged: (filteredPos) {
                      HapticFeedback.lightImpact();
                      widget.onSelectedIndexChanged?.call(filtered[filteredPos]);
                    },
                    itemBuilder: (context, filteredPos) {
                      final origIdx = filtered[filteredPos];
                      final dog = widget.dogs[origIdx];
                      final delta = filteredPos - safePage;
                      final absDelta = delta.abs().clamp(0.0, 2.0);

                      final angleY = (delta * 0.24).clamp(-0.55, 0.55);
                      final scale = (1.0 - (absDelta * 0.10)).clamp(0.84, 1.0);
                      final verticalArcOffset = absDelta * absDelta * 6.0;
                      final opacity = (1.0 - (absDelta * 0.22)).clamp(0.58, 1.0);

                      final matrix = Matrix4.identity()
                        ..setEntry(3, 2, 0.001)
                        ..translateByDouble(0.0, verticalArcOffset, 0.0, 1.0)
                        ..rotateY(angleY)
                        ..scaleByDouble(scale, scale, 1.0, 1.0);

                      final isFocused = filteredPos == activeFilteredIdx;

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Transform(
                            alignment: Alignment.center,
                            transform: matrix,
                            child: Opacity(
                              opacity: opacity,
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: isFocused
                                    ? null
                                    : () => _spinToFilteredPosition(filteredPos),
                                child: widget.cardBuilder(
                                  context,
                                  dog,
                                  origIdx,
                                  isFocused,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(height: 6),

              // 3. Compact Wheel Controls
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Spin Left (Previous Dog)',
                      onPressed: filtered.length <= 1
                          ? null
                          : () => _spinToFilteredPosition(activeFilteredIdx - 1),
                      icon: const Icon(Icons.chevron_left, size: 22),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(filtered.length, (pos) {
                              final d = widget.dogs[filtered[pos]];
                              final selected = pos == activeFilteredIdx;
                              final initial = d.callName.isNotEmpty
                                  ? d.callName[0].toUpperCase()
                                  : '?';
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => _spinToFilteredPosition(pos),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: selected ? 10 : 5,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? const Color(0xFF1E3A8A)
                                          : const Color(0xFFE2E8F0),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: selected
                                            ? const Color(0xFFD97706)
                                            : Colors.transparent,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CircleAvatar(
                                          radius: 9.5,
                                          backgroundColor: selected
                                              ? const Color(0xFFD97706)
                                              : const Color(0xFF64748B),
                                          child: Text(
                                            initial,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (selected) ...[
                                          const SizedBox(width: 5),
                                          Text(
                                            '${d.callName} (${pos + 1}/${filtered.length})',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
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
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Spin Right (Next Dog)',
                      onPressed: filtered.length <= 1
                          ? null
                          : () => _spinToFilteredPosition(activeFilteredIdx + 1),
                      icon: const Icon(Icons.chevron_right, size: 22),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}