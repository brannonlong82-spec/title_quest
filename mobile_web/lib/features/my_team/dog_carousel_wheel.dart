import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/dog_profile.dart';

/// Horizontal circular spinning carousel for the My Team dog roster.
/// Supports touch/mouse swipe-to-spin, < and > buttons, mini-avatar orbit taps,
/// and instant search by call name, registered name, breed, or target title.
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
    this.cardHeight = 268,
  });

  @override
  State<DogCarouselWheel> createState() => _DogCarouselWheelState();
}

class _DogCarouselWheelState extends State<DogCarouselWheel> {
  late PageController _pageCtrl;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  double _currentPage = 0.0;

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

  @override
  void initState() {
    super.initState();
    final initial = widget.dogs.isEmpty
        ? 0
        : widget.selectedIndex.clamp(0, widget.dogs.length - 1);
    _currentPage = initial.toDouble();
    _pageCtrl = PageController(
      initialPage: initial,
      viewportFraction: 0.84,
    )..addListener(() {
        if (mounted && _pageCtrl.hasClients) {
          final p = _pageCtrl.page;
          if (p != null && p.isFinite) {
            setState(() {
              _currentPage = p;
            });
          }
        }
      });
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
      duration: const Duration(milliseconds: 360),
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Search Bar for instant dog lookup
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: TextField(
            controller: _searchCtrl,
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
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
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
              isDense: true,
              filled: true,
              fillColor: Theme.of(context).colorScheme.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),

        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            child: Column(
              children: [
                const Icon(Icons.pets, size: 36, color: Colors.blueGrey),
                const SizedBox(height: 8),
                Text(
                  'No dogs match "$_query"',
                  style: const TextStyle(fontWeight: FontWeight.w700),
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
          // 2. 3D Circular Spinning Carousel Wheel (supports touch + mouse drag)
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

                  final angleY = (delta * 0.34).clamp(-0.70, 0.70);
                  final scale = (1.0 - (absDelta * 0.12)).clamp(0.80, 1.0);
                  final verticalArcOffset = absDelta * absDelta * 10.0;
                  final opacity = (1.0 - (absDelta * 0.25)).clamp(0.50, 1.0);

                  final matrix = Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..translateByDouble(0.0, verticalArcOffset, 0.0, 1.0)
                    ..rotateY(angleY)
                    ..scaleByDouble(scale, scale, 1.0, 1.0);

                  final isFocused = filteredPos == activeFilteredIdx;

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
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

          const SizedBox(height: 12),

          // 3. Circular Wheel Navigation Controls: <  [Mini Avatar Orbit Ring]  >
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  tooltip: 'Spin Left (Previous Dog)',
                  onPressed: filtered.length <= 1
                      ? null
                      : () => _spinToFilteredPosition(activeFilteredIdx - 1),
                  icon: const Icon(Icons.chevron_left, size: 26),
                ),
                const SizedBox(width: 8),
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
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(24),
                              onTap: () => _spinToFilteredPosition(pos),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                padding: EdgeInsets.symmetric(
                                  horizontal: selected ? 12 : 6,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? const Color(0xFF1E3A8A)
                                      : const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(20),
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
                                      radius: 11,
                                      backgroundColor: selected
                                          ? const Color(0xFFD97706)
                                          : const Color(0xFF64748B),
                                      child: Text(
                                        initial,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (selected) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        '${d.callName} (${pos + 1}/${filtered.length})',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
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
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Spin Right (Next Dog)',
                  onPressed: filtered.length <= 1
                      ? null
                      : () => _spinToFilteredPosition(activeFilteredIdx + 1),
                  icon: const Icon(Icons.chevron_right, size: 26),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}