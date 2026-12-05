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
  final TextEditingController _searchCtrl = TextEditingController();
  late final AnimationController _animCtrl;

  String _query = '';
  bool _searchExpanded = false;
  double _wheelPos = 0.0;
  double _animStart = 0.0;
  double _animEnd = 0.0;
  int _lastNotifiedSlot = -1;

  List<int> get _filteredOriginalIndices {
    final q = _query.trim().toLowerCase();
    final cap = widget.maxWheelDogs > 0 ? widget.maxWheelDogs : 5;
    final indices = <int>[];
    for (int i = 0; i < widget.dogs.length && indices.length < cap; i++) {
      final d = widget.dogs[i];
      if (q.isEmpty ||
          d.callName.toLowerCase().contains(q) ||
          d.registeredName.toLowerCase().contains(q) ||
          d.breed.toLowerCase().contains(q) ||
          d.targetCode.toLowerCase().contains(q) ||
          d.activeSport.toLowerCase().contains(q)) {
        indices.add(i);
      }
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PopupMenuButton<String>(
                    tooltip: 'Select wheel dog or search',
                    onSelected: (value) {
                      if (value == '__search__') {
                        setState(() => _searchExpanded = true);
                        return;
                      }
                      if (value == '__clear_search__') {
                        _searchCtrl.clear();
                        _animCtrl.stop();
                        setState(() {
                          _query = '';
                          _searchExpanded = false;
                          _wheelPos = 0.0;
                          _lastNotifiedSlot = 0;
                        });
                        return;
                      }
                      final slotIdx = int.tryParse(value);
                      if (slotIdx != null && slotIdx >= 0 && slotIdx < count) {
                        _spinShortestToSlot(slotIdx);
                        widget.onSelectedIndexChanged?.call(filtered[slotIdx]);
                      }
                    },
                    itemBuilder: (ctx) {
                      final items = <PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: '__search__',
                          child: Row(
                            children: [
                              Icon(Icons.search, size: 18, color: Color(0xFF1E3A8A)),
                              SizedBox(width: 8),
                              Text('Search dogs...', style: TextStyle(fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ];
                      if (_query.isNotEmpty) {
                        items.add(
                          const PopupMenuItem<String>(
                            value: '__clear_search__',
                            child: Row(
                              children: [
                                Icon(Icons.filter_alt_off, size: 18, color: Color(0xFFD97706)),
                                SizedBox(width: 8),
                                Text('Clear search'),
                              ],
                            ),
                          ),
                        );
                      }
                      items.add(const PopupMenuDivider());
                      for (int s = 0; s < count; s++) {
                        final dog = widget.dogs[filtered[s]];
                        final isSel = s == activeSlot;
                        items.add(
                          PopupMenuItem<String>(
                            value: '$s',
                            child: Row(
                              children: [
                                Icon(
                                  isSel ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                                  size: 16,
                                  color: isSel ? const Color(0xFF1E3A8A) : const Color(0xFF64748B),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${dog.callName} (${dog.targetCode})',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      return items;
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        filled: true,
                        fillColor: Theme.of(context).colorScheme.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        suffixIcon: const Icon(Icons.arrow_drop_down),
                      ),
                      child: Text(
                        count == 0
                            ? 'No matching dogs in wheel'
                            : '${widget.dogs[filtered[activeSlot]].callName} (${widget.dogs[filtered[activeSlot]].targetCode}) \u2022 ${activeSlot + 1}/$count',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  if (_searchExpanded || _query.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 36,
                      child: TextField(
                        controller: _searchCtrl,
                        autofocus: _searchExpanded,
                        style: const TextStyle(fontSize: 12.5),
                        onChanged: (val) {
                          _animCtrl.stop();
                          setState(() {
                            _query = val;
                            _wheelPos = 0.0;
                            _lastNotifiedSlot = 0;
                          });
                        },
                        decoration: InputDecoration(
                          hintText: 'Filter wheel dogs...',
                          hintStyle: const TextStyle(fontSize: 12),
                          prefixIcon: const Icon(Icons.search, size: 17),
                          suffixIcon: IconButton(
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              _animCtrl.stop();
                              setState(() {
                                _query = '';
                                _searchExpanded = false;
                                _wheelPos = 0.0;
                              });
                            },
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                          filled: true,
                          fillColor: Theme.of(context).colorScheme.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                child: Column(
                  children: [
                    const Icon(Icons.pets, size: 32, color: Colors.blueGrey),
                    const SizedBox(height: 6),
                    Text('No dogs match "$_query"', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    TextButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _query = '';
                          _wheelPos = 0.0;
                        });
                      },
                      child: const Text('Reset Filter'),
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