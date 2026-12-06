import 'package:flutter/material.dart';

class TrialsSearchToolbar extends StatelessWidget {
  final bool isWide;
  final String eventScope;
  final int selectedFilterDogIdx;
  final List<dynamic> dogs;
  final TextEditingController originCtrl;
  final bool gpsActive;
  final bool locating;
  final String selectedState;
  final int maxMiles;
  final bool loading;
  final VoidCallback onSelectNeededAll;
  final VoidCallback onSelectAllEvents;
  final ValueChanged<int> onSelectDogIdx;
  final VoidCallback onOriginChanged;
  final VoidCallback onUseGpsLocation;
  final ValueChanged<String> onStateChanged;
  final ValueChanged<int> onMaxMilesChanged;
  final VoidCallback onSearch;

  static const List<String> usStates = [
    'ALL',
    'AL', 'AK', 'AZ', 'AR', 'CA', 'CO', 'CT', 'DE', 'FL', 'GA',
    'HI', 'ID', 'IL', 'IN', 'IA', 'KS', 'KY', 'LA', 'ME', 'MD',
    'MA', 'MI', 'MN', 'MS', 'MO', 'MT', 'NE', 'NV', 'NH', 'NJ',
    'NM', 'NY', 'NC', 'ND', 'OH', 'OK', 'OR', 'PA', 'RI', 'SC',
    'SD', 'TN', 'TX', 'UT', 'VT', 'VA', 'WA', 'WV', 'WI', 'WY',
  ];

  static const Map<int, String> distanceOptions = {
    0: 'Any Distance',
    25: '25 mi',
    50: '50 mi',
    100: '100 mi',
    250: '250 mi',
    500: '500 mi',
  };

  const TrialsSearchToolbar({
    super.key,
    required this.isWide,
    required this.eventScope,
    required this.selectedFilterDogIdx,
    required this.dogs,
    required this.originCtrl,
    required this.gpsActive,
    required this.locating,
    required this.selectedState,
    required this.maxMiles,
    required this.loading,
    required this.onSelectNeededAll,
    required this.onSelectAllEvents,
    required this.onSelectDogIdx,
    required this.onOriginChanged,
    required this.onUseGpsLocation,
    required this.onStateChanged,
    required this.onMaxMilesChanged,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    final locationField = TextField(
      controller: originCtrl,
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      onChanged: (_) => onOriginChanged(),
      onSubmitted: (_) => onSearch(),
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
            onPressed: locating ? null : onUseGpsLocation,
            icon: locating
                ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(gpsActive ? Icons.check_circle : Icons.my_location, size: 14),
            label: Text(
              locating ? 'Locating...' : (gpsActive ? 'GPS Active' : 'Use My Location'),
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
          value: selectedState,
          isDense: true,
          isExpanded: true,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
          items: usStates
              .map((st) => DropdownMenuItem(
                    value: st,
                    child: Text(st == 'ALL' ? 'All States' : st),
                  ))
              .toList(),
          onChanged: (val) {
            if (val != null) onStateChanged(val);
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
          value: maxMiles,
          isDense: true,
          isExpanded: true,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
          items: distanceOptions.entries
              .map((e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value),
                  ))
              .toList(),
          onChanged: (val) {
            if (val != null) onMaxMilesChanged(val);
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
        onPressed: loading ? null : onSearch,
        icon: loading
            ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.search, size: 18),
        label: Text(loading ? 'Searching' : 'Search', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.track_changes, size: 15),
                  label: const Text('Needed for Goals', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  selected: eventScope == 'needed' && selectedFilterDogIdx == -1,
                  onSelected: (_) => onSelectNeededAll(),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.public, size: 15),
                  label: const Text('All Events', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  selected: eventScope == 'all',
                  onSelected: (_) => onSelectAllEvents(),
                ),
                if (dogs.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Container(width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                  const SizedBox(width: 10),
                  ...List.generate(dogs.length, (i) {
                    final d = dogs[i];
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '${d.callName} • ${d.targetCode}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        selected: eventScope == 'needed' && selectedFilterDogIdx == i,
                        onSelected: (_) => onSelectDogIdx(i),
                      ),
                    );
                  }),
                  const SizedBox(width: 16),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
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
}