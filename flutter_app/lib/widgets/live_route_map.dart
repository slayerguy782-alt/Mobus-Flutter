import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/mobus_models.dart';
import '../theme/mobus_theme.dart';

/// Dark map color filter matching `.mobuss-map-dark` from `src/index.css`.
const ColorFilter _darkMapColorFilter = ColorFilter.matrix(<double>[
  -0.78, 0, 0, 0, 210,
  0, -0.78, 0, 0, 214,
  0, 0, -0.72, 0, 224,
  0, 0, 0, 1, 0,
]);

class LiveRouteMap extends StatefulWidget {
  final List<RouteModel> routes;
  final List<TripModel> trips;
  final String? focusRouteCode;
  final String? highlightStopName;
  final bool filterBusesToRoute;
  final bool darkMode;
  final double height;

  const LiveRouteMap({
    super.key,
    required this.routes,
    required this.trips,
    this.focusRouteCode,
    this.highlightStopName,
    this.filterBusesToRoute = false,
    this.darkMode = false,
    this.height = 260,
  });

  @override
  State<LiveRouteMap> createState() => _LiveRouteMapState();
}

class _LiveRouteMapState extends State<LiveRouteMap> {
  final MapController _mapController = MapController();
  late final String _recenterHeroTag = 'recenter_${identityHashCode(this)}';

  LatLng _computeCenter(
      List<RouteModel> displayRoutes, List<TripModel> displayTrips) {
    final liveBus = displayTrips.where((t) => t.position != null).toList();
    if (widget.filterBusesToRoute && liveBus.isNotEmpty) {
      return liveBus.first.position!;
    }
    if (displayRoutes.isNotEmpty && displayRoutes.first.path.isNotEmpty) {
      final path = displayRoutes.first.path;
      return path[path.length ~/ 2];
    }
    return const LatLng(-8.8383, 13.2344);
  }

  @override
  Widget build(BuildContext context) {
    final focus = widget.focusRouteCode?.trim().toUpperCase();
    final activeRoutes = focus == null
        ? widget.routes
        : widget.routes
            .where((r) => r.code.trim().toUpperCase() == focus)
            .toList();

    final displayRoutes = activeRoutes.isNotEmpty ? activeRoutes : widget.routes;
    final displayTrips = widget.filterBusesToRoute && focus != null
        ? widget.trips
            .where((t) => t.routeCode.trim().toUpperCase() == focus)
            .toList()
        : widget.trips;

    final defaultCenter = _computeCenter(displayRoutes, displayTrips);
    final highlightLower = widget.highlightStopName?.trim().toLowerCase();

    final polylines = displayRoutes
        .where((r) => r.path.length >= 2)
        .map(
          (r) => Polyline(
            points: r.path,
            strokeWidth: 4.5,
            color: MobusColors.red,
          ),
        )
        .toList();

    final stopMarkers = <Marker>[];
    for (final r in displayRoutes) {
      for (final stop in r.stops) {
        final isMine = highlightLower != null &&
            highlightLower.isNotEmpty &&
            (stop.name.toLowerCase() == highlightLower ||
                stop.name.toLowerCase().contains(highlightLower));
        stopMarkers.add(
          Marker(
            point: stop.point,
            width: isMine ? 34 : 20,
            height: isMine ? 34 : 20,
            child: Tooltip(
              message: isMine
                  ? 'Paragem do aluno: ${stop.name} (${stop.scheduledTime})'
                  : '${stop.name} (${stop.scheduledTime})',
              child: Container(
                decoration: BoxDecoration(
                  color: isMine ? MobusColors.ok : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isMine ? Colors.white : MobusColors.red,
                    width: 3,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: isMine
                    ? const Icon(Icons.person_pin_circle_rounded,
                        color: Colors.white, size: 18)
                    : null,
              ),
            ),
          ),
        );
      }
    }

    // Matches `.tg-bus` from src/index.css (MôBus Red circle with crisp white border)
    final busMarkers = displayTrips.where((t) => t.position != null).map((t) {
      final busColor = t.isDelayed ? MobusColors.warn : MobusColors.red;
      return Marker(
        point: t.position!,
        width: 42,
        height: 42,
        child: Tooltip(
          message: '${t.routeCode} · ${t.stateLabel}',
          child: Container(
            decoration: BoxDecoration(
              color: busColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.directions_bus_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      );
    }).toList();

    final tileLayer = TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'ao.mobus.app',
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color:
                widget.darkMode ? MobusColors.borderDark : MobusColors.line,
          ),
        ),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: defaultCenter,
                initialZoom: 12.8,
              ),
              children: [
                widget.darkMode
                    ? ColorFiltered(
                        colorFilter: _darkMapColorFilter,
                        child: tileLayer,
                      )
                    : tileLayer,
                if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
                MarkerLayer(markers: [...stopMarkers, ...busMarkers]),
              ],
            ),
            Positioned(
              right: 10,
              bottom: 10,
              child: FloatingActionButton.small(
                heroTag: _recenterHeroTag,
                backgroundColor: MobusColors.bgDark.withValues(alpha: 0.92),
                foregroundColor: Colors.white,
                elevation: 3,
                tooltip: 'Centrar mapa',
                onPressed: () {
                  _mapController.move(defaultCenter, 13.2);
                },
                child: const Icon(Icons.my_location_rounded, size: 18),
              ),
            ),
            if (focus != null)
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: MobusColors.bgDark.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: MobusColors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        focus,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
