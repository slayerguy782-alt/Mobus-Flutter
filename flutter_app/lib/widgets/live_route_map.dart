import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/mobus_models.dart';
import '../theme/mobus_theme.dart';

class LiveRouteMap extends StatefulWidget {
  final List<RouteModel> routes;
  final List<TripModel> trips;
  final String? focusRouteCode;
  final String? highlightStopName;
  final bool filterBusesToRoute;
  final double height;

  const LiveRouteMap({
    super.key,
    required this.routes,
    required this.trips,
    this.focusRouteCode,
    this.highlightStopName,
    this.filterBusesToRoute = false,
    this.height = 260,
  });

  @override
  State<LiveRouteMap> createState() => _LiveRouteMapState();
}

class _LiveRouteMapState extends State<LiveRouteMap> {
  final MapController _mapController = MapController();
  late final String _recenterHeroTag = 'recenter_${identityHashCode(this)}';

  LatLng _computeCenter(List<RouteModel> displayRoutes, List<TripModel> displayTrips) {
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
            width: isMine ? 34 : 24,
            height: isMine ? 34 : 24,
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
                  boxShadow: isMine
                      ? const [
                          BoxShadow(
                            color: Colors.black38,
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ]
                      : null,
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

    final busMarkers = displayTrips.where((t) => t.position != null).map((t) {
      final badgeColor = t.isDelayed
          ? MobusColors.warn
          : t.isGpsLive
              ? MobusColors.ok
              : MobusColors.bgDark;
      return Marker(
        point: t.position!,
        width: 48,
        height: 48,
        child: Tooltip(
          message: '${t.routeCode} · ${t.stateLabel}',
          child: Container(
            decoration: BoxDecoration(
              color: MobusColors.bgDark,
              shape: BoxShape.circle,
              border: Border.all(color: badgeColor, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.directions_bus_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      );
    }).toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: defaultCenter,
                initialZoom: 12.8,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'ao.mobus.app',
                ),
                if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
                MarkerLayer(markers: [...stopMarkers, ...busMarkers]),
              ],
            ),
            Positioned(
              right: 10,
              bottom: 10,
              child: FloatingActionButton.small(
                heroTag: _recenterHeroTag,
                backgroundColor: MobusColors.bgDark.withValues(alpha: 0.9),
                foregroundColor: Colors.white,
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
                    color: MobusColors.bgDark.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    focus,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
