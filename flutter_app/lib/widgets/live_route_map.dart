import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../models/mobus_models.dart';
import '../theme/mobus_theme.dart';

/// Dark map color filter matching `.mobuss-map-dark` from `src/index.css`.
const ColorFilter _darkMapColorFilter = ColorFilter.matrix(<double>[
  -0.78, 0, 0, 0, 210,
  0, -0.78, 0, 0, 214,
  0, 0, -0.72, 0, 224,
  0, 0, 0, 1, 0,
]);

class _PathSplitResult {
  final List<LatLng> passed;
  final List<LatLng> upcoming;
  final double bearingRad;

  const _PathSplitResult({
    required this.passed,
    required this.upcoming,
    required this.bearingRad,
  });
}

class LiveRouteMap extends StatefulWidget {
  final List<RouteModel> routes;
  final List<TripModel> trips;
  final String? focusRouteCode;
  final String? highlightStopName;
  final bool filterBusesToRoute;
  final bool darkMode;
  final bool fullScreen;
  final double height;
  final double recenterBottomOffset;
  final bool showRecenterButton;
  final int recenterSignal;

  const LiveRouteMap({
    super.key,
    required this.routes,
    required this.trips,
    this.focusRouteCode,
    this.highlightStopName,
    this.filterBusesToRoute = false,
    this.darkMode = false,
    this.fullScreen = false,
    this.height = 260,
    this.recenterBottomOffset = 10,
    this.showRecenterButton = true,
    this.recenterSignal = 0,
  });

  @override
  State<LiveRouteMap> createState() => _LiveRouteMapState();
}

class _LiveRouteMapState extends State<LiveRouteMap> {
  final MapController _mapController = MapController();
  final Distance _distance = const Distance();
  late final String _recenterHeroTag = 'recenter_${identityHashCode(this)}';

  LatLng _lastCenter = const LatLng(-8.8383, 13.2344);

  @override
  void didUpdateWidget(covariant LiveRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recenterSignal != oldWidget.recenterSignal) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapController.move(_lastCenter, 13.5);
        } catch (_) {
          // Ignore if map controller isn't attached yet
        }
      });
    }
  }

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

  double _bearingRadians(LatLng from, LatLng to) {
    final dLng = (to.longitude - from.longitude) * (math.pi / 180.0);
    final lat1 = from.latitude * (math.pi / 180.0);
    final lat2 = to.latitude * (math.pi / 180.0);
    final y = math.sin(dLng) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    return math.atan2(y, x);
  }

  /// Splits a route polyline into already-passed (faded solid red) and upcoming
  /// (bright solid red) segments by projecting the bus onto the closest segment.
  _PathSplitResult _splitRouteAtBus(List<LatLng> path, LatLng? busPos) {
    if (path.length < 2) {
      return _PathSplitResult(passed: const [], upcoming: path, bearingRad: 0);
    }
    if (busPos == null) {
      return _PathSplitResult(
        passed: const [],
        upcoming: path,
        bearingRad: _bearingRadians(path[0], path[1]),
      );
    }

    int bestSeg = 0;
    double bestT = 0;
    double bestDist = double.infinity;
    LatLng bestPoint = path.first;

    for (int i = 0; i < path.length - 1; i++) {
      final a = path[i];
      final b = path[i + 1];
      final dx = b.longitude - a.longitude;
      final dy = b.latitude - a.latitude;
      final lenSq = dx * dx + dy * dy;
      final t = lenSq == 0
          ? 0.0
          : (((busPos.longitude - a.longitude) * dx +
                      (busPos.latitude - a.latitude) * dy) /
                  lenSq)
              .clamp(0.0, 1.0);
      final proj = LatLng(a.latitude + dy * t, a.longitude + dx * t);
      final d = _distance.as(LengthUnit.Meter, busPos, proj);
      if (d < bestDist) {
        bestDist = d;
        bestSeg = i;
        bestT = t;
        bestPoint = proj;
      }
    }

    final passed = <LatLng>[...path.sublist(0, bestSeg + 1), bestPoint];
    final upcoming = <LatLng>[bestPoint, ...path.sublist(bestSeg + 1)];
    final fromPt = path[bestSeg];
    final toPt =
        bestSeg + 1 < path.length ? path[bestSeg + 1] : path[bestSeg];
    final bearing = bestT >= 0.999 && bestSeg + 2 < path.length
        ? _bearingRadians(path[bestSeg + 1], path[bestSeg + 2])
        : _bearingRadians(fromPt, toPt);

    return _PathSplitResult(
      passed: passed,
      upcoming: upcoming,
      bearingRad: bearing,
    );
  }

  @override
  Widget build(BuildContext context) {
    final focus = widget.focusRouteCode?.trim().toUpperCase();
    final activeRoutes = focus == null
        ? widget.routes
        : widget.routes
            .where((r) => r.code.trim().toUpperCase() == focus)
            .toList();

    final displayRoutes =
        activeRoutes.isNotEmpty ? activeRoutes : widget.routes;
    final displayTrips = widget.filterBusesToRoute && focus != null
        ? widget.trips
            .where((t) => t.routeCode.trim().toUpperCase() == focus)
            .toList()
        : widget.trips;

    final defaultCenter = _computeCenter(displayRoutes, displayTrips);
    _lastCenter = defaultCenter;
    final highlightLower = widget.highlightStopName?.trim().toLowerCase();

    final polylines = <Polyline>[];
    final routeBearings = <String, double>{};

    for (final r in displayRoutes) {
      if (r.path.length < 2) continue;
      final rCode = r.code.trim().toUpperCase();
      final matchingTrip = displayTrips
          .where((t) =>
              t.routeCode.trim().toUpperCase() == rCode && t.position != null)
          .firstOrNull;
      final split = _splitRouteAtBus(r.path, matchingTrip?.position);
      routeBearings[rCode] = split.bearingRad;

      if (split.passed.length >= 2) {
        polylines.add(
          Polyline(
            points: split.passed,
            strokeWidth: 4.5,
            color: MobusColors.red.withValues(alpha: 0.28),
          ),
        );
      }
      if (split.upcoming.length >= 2) {
        polylines.add(
          Polyline(
            points: split.upcoming,
            strokeWidth: 4.5,
            color: MobusColors.red.withValues(alpha: 0.92),
          ),
        );
      }
    }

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
            width: isMine ? 34 : 18,
            height: isMine ? 34 : 18,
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
                    width: isMine ? 3 : 2.5,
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

    // Top-down rotating yellow school bus matching the web SVG marker
    final busMarkers = displayTrips.where((t) => t.position != null).map((t) {
      final rCode = t.routeCode.trim().toUpperCase();
      final bearing = routeBearings[rCode] ?? 0.0;
      return Marker(
        point: t.position!,
        width: 54,
        height: 54,
        child: Tooltip(
          message: '${t.routeCode} · ${t.stateLabel}',
          child: Center(
            child: Transform.rotate(
              angle: bearing,
              child: CustomPaint(
                size: const Size(24, 48),
                painter: _TopDownSchoolBusPainter(delayed: t.isDelayed),
              ),
            ),
          ),
        ),
      );
    }).toList();

    final tileLayer = TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'ao.mobus.app',
    );

    final mapWidget = Stack(
      fit: widget.fullScreen ? StackFit.expand : StackFit.loose,
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: defaultCenter,
            initialZoom: 13.0,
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
        if (widget.showRecenterButton)
          Positioned(
            right: 12,
            bottom: widget.recenterBottomOffset,
            child: FloatingActionButton.small(
              heroTag: _recenterHeroTag,
              backgroundColor: MobusColors.bgDark.withValues(alpha: 0.92),
              foregroundColor: Colors.white,
              elevation: 3,
              tooltip: 'Centrar mapa',
              onPressed: () => _mapController.move(defaultCenter, 13.4),
              child: const Icon(Icons.my_location_rounded, size: 18),
            ),
          ),
        if (!widget.fullScreen && focus != null)
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
    );

    if (widget.fullScreen) {
      return mapWidget;
    }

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
        child: mapWidget,
      ),
    );
  }
}

/// Top-down yellow school bus icon pointing UP (bearing 0 rad = North).
class _TopDownSchoolBusPainter extends CustomPainter {
  final bool delayed;

  const _TopDownSchoolBusPainter({required this.delayed});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground drop shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2.5, 4.0, w - 3.0, h - 3.5),
        const Radius.circular(6),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    // Side mirrors
    final mirrorPaint = Paint()..color = const Color(0xFFD97706);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, h * 0.17, 3.0, 5.0),
        const Radius.circular(1.2),
      ),
      mirrorPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w - 3.0, h * 0.17, 3.0, 5.0),
        const Radius.circular(1.2),
      ),
      mirrorPaint,
    );

    // Main yellow chassis
    final bodyRect = Rect.fromLTWH(2.0, 1.5, w - 4.0, h - 3.0);
    final bodyRRect = RRect.fromRectAndRadius(
      bodyRect,
      const Radius.circular(5.5),
    );
    canvas.drawRRect(
      bodyRRect,
      Paint()..color = delayed ? const Color(0xFFF59E0B) : const Color(0xFFFACC15),
    );
    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFB45309),
    );

    // Front windshield (top edge = forward)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4.2, 5.0, w - 8.4, 7.5),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFF1F2937),
    );

    // Rear window
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(5.0, h - 8.0, w - 10.0, 3.6),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFF374151),
    );

    // Roof hatch panel
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4.6, 15.0, w - 9.2, h - 25.5),
        const Radius.circular(2.6),
      ),
      Paint()..color = const Color(0xFFFEF08A),
    );

    // Red forward direction arrow on roof
    final cx = w / 2;
    final cy = h * 0.56;
    final arrow = Path()
      ..moveTo(cx, cy - 6.0)
      ..lineTo(cx + 4.4, cy + 4.0)
      ..lineTo(cx, cy + 1.5)
      ..lineTo(cx - 4.4, cy + 4.0)
      ..close();
    canvas.drawPath(arrow, Paint()..color = MobusColors.red);
  }

  @override
  bool shouldRepaint(covariant _TopDownSchoolBusPainter oldDelegate) =>
      oldDelegate.delayed != delayed;
}
