import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/live_route_map.dart';
import '../widgets/mobus_avatar.dart';
import '../widgets/mobus_bottom_nav.dart';
import '../widgets/mobus_modals.dart';
import 'legal_compliance_screen.dart';

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  static const Color _sheetBg = Color(0xFF111318);
  static const Color _cardBg = Color(0xFF181A20);

  int _tab = 0; // 0 = Viagem, 1 = Paragens
  int? _selectedTripId;
  bool _sheetExpanded = false;
  bool _offlineMode = false;
  bool _delay10Active = false;
  bool _localSweepConfirmed = false;

  StreamSubscription<Position>? _gpsSub;
  Position? _lastPos;
  DateTime? _lastGpsUploadAt;
  bool _broadcastingGps = false;
  bool _gpsPermissionDenied = false;

  int _offlineCount = 0;
  bool _syncingQueue = false;
  bool _savingFuel = false;

  final TextEditingController _fuelCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refreshOfflineCount();
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _fuelCtrl.dispose();
    super.dispose();
  }

  String _formatClock(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  void _showToast(String text, {Color? bg}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: bg ?? const Color(0xFF27272A),
        content: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> _sendQuickMessage(
    String routeCode,
    String text, {
    int? tripId,
    int? schoolId,
  }) async {
    try {
      await context.read<MobusFirebaseService>().sendRouteMessage(
            routeCode: routeCode,
            text: text,
            fromDriver: true,
            tripId: tripId,
            schoolId: schoolId,
          );
      _showToast('Walkie-Talkie enviado: "$text"', bg: MobusColors.bgDark);
    } catch (e) {
      _showToast('Erro ao enviar mensagem: $e', bg: MobusColors.red);
    }
  }

  Future<void> _refreshOfflineCount() async {
    final queue = await context.read<MobusFirebaseService>().getOfflineQueue();
    if (mounted) setState(() => _offlineCount = queue.length);
  }

  Future<void> _syncOfflineQueue() async {
    if (_offlineMode) {
      setState(() => _offlineMode = false);
    }
    setState(() => _syncingQueue = true);
    try {
      final synced =
          await context.read<MobusFirebaseService>().flushOfflineQueue();
      await _refreshOfflineCount();
      _showToast(
        synced > 0
            ? '$synced registo(s) sincronizado(s) com o Firebase.'
            : 'Sem novos registos para sincronizar.',
        bg: synced > 0 ? MobusColors.ok : null,
      );
    } catch (e) {
      _showToast('Erro ao sincronizar fila offline: $e', bg: MobusColors.red);
    } finally {
      if (mounted) setState(() => _syncingQueue = false);
    }
  }

  LocationSettings _buildLocationSettings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 20,
        intervalDuration: const Duration(seconds: 6),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'MôBus Motorista — GPS Ativo',
          notificationText:
              'A transmitir a localização do autocarro escolar em tempo real.',
          enableWakeLock: true,
        ),
      );
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 20,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 20,
    );
  }

  Future<void> _startGps(int tripId) async {
    final service = context.read<MobusFirebaseService>();
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (!mounted) return;
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      setState(() {
        _gpsPermissionDenied = true;
        _broadcastingGps = false;
      });
      return;
    }

    await _gpsSub?.cancel();
    setState(() {
      _gpsPermissionDenied = false;
      _broadcastingGps = true;
    });

    _gpsSub = Geolocator.getPositionStream(
      locationSettings: _buildLocationSettings(),
    ).listen(
      (pos) {
        if (!mounted) return;
        setState(() => _lastPos = pos);
        if (!_offlineMode) {
          service.publishTripLocation(tripId, pos.latitude, pos.longitude).then(
            (_) {
              if (mounted) {
                setState(() => _lastGpsUploadAt = DateTime.now());
              }
            },
          ).catchError((_) {});
        }
      },
      onError: (_) {
        if (mounted) {
          setState(() => _broadcastingGps = false);
          _showToast('Falha no sinal GPS. Tente novamente.',
              bg: MobusColors.red);
        }
      },
    );
  }

  Future<void> _stopGps() async {
    await _gpsSub?.cancel();
    _gpsSub = null;
    if (mounted) setState(() => _broadcastingGps = false);
  }

  Future<void> _handlePrimaryTripAction(
      TripModel trip, String driverName) async {
    final service = context.read<MobusFirebaseService>();

    if (trip.state == 'completed') {
      final confirmedSweep = trip.emptyBusSweepVerified || _localSweepConfirmed;
      if (!confirmedSweep) {
        _showToast(
          'Confirme primeiro a inspeção anti-esquecimento acima.',
          bg: MobusColors.red,
        );
        return;
      }
      await service.updateTripState(
        trip.id,
        'in_progress',
        routeCode: trip.routeCode,
        emptyBusSweepVerified: true,
      );
      if (mounted) {
        setState(() {
          _delay10Active = false;
          _localSweepConfirmed = false;
        });
      }
      await _startGps(trip.id);
      _showToast('Nova viagem iniciada — encarregados notificados.',
          bg: MobusColors.ok);
      return;
    }

    if (trip.state == 'scheduled' || trip.state == 'driver_checked_in') {
      try {
        if (trip.state == 'scheduled') {
          await service.updateTripState(
            trip.id,
            'driver_checked_in',
            routeCode: trip.routeCode,
          );
        }
        await service.updateTripState(
          trip.id,
          'in_progress',
          routeCode: trip.routeCode,
        );
        await _startGps(trip.id);
        _showToast(
          'Viagem iniciada por $driverName — encarregados notificados.',
          bg: MobusColors.ok,
        );
      } catch (e) {
        _showToast('Erro ao iniciar viagem: $e', bg: MobusColors.red);
      }
      return;
    }

    // Active trip -> Conclude with empty-bus sweep gate
    final sweepReady = trip.emptyBusSweepVerified || _localSweepConfirmed;
    if (!sweepReady) {
      final didSweep = await _showEmptyBusSweepDialog(trip);
      if (didSweep != true || !mounted) return;
      await service.verifyEmptyBusSweep(trip.id);
      if (mounted) setState(() => _localSweepConfirmed = true);
    }

    try {
      await service.updateTripState(
        trip.id,
        'completed',
        routeCode: trip.routeCode,
        emptyBusSweepVerified: true,
      );
      await _stopGps();
      _showToast('Vistoria confirmada e viagem concluída.', bg: MobusColors.ok);
    } catch (e) {
      _showToast('$e', bg: MobusColors.red);
    }
  }

  Future<bool?> _showEmptyBusSweepDialog(TripModel trip) {
    bool checkedSeats = false;
    bool checkedRear = false;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: MobusColors.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: MobusColors.borderDark),
          ),
          title: Row(
            children: [
              const Icon(Icons.verified_user_rounded, color: MobusColors.ok),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Vistoria Anti-Esquecimento',
                  style: MobusTheme.display(size: 16, color: Colors.white),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Obrigatório antes de concluir a viagem ${trip.tripCode}:',
                style: const TextStyle(fontSize: 12, color: MobusColors.dim),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: MobusColors.ok,
                value: checkedSeats,
                title: const Text(
                  'Verifiquei todos os bancos e filas laterais.',
                  style: TextStyle(fontSize: 13, color: Colors.white),
                ),
                onChanged: (v) =>
                    setDialogState(() => checkedSeats = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: MobusColors.ok,
                value: checkedRear,
                title: const Text(
                  'Confirmo que a fila do fundo está completamente vazia.',
                  style: TextStyle(fontSize: 13, color: Colors.white),
                ),
                onChanged: (v) =>
                    setDialogState(() => checkedRear = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: MobusColors.ok,
                minimumSize: const Size(140, 42),
              ),
              onPressed: (checkedSeats && checkedRear)
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('Confirmar Vazio'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDelayDialog(TripModel trip) async {
    String reason = 'trânsito intenso';
    final noteCtrl = TextEditingController();
    const reasons = [
      'trânsito intenso',
      'desvio de obra',
      'chuva / alagamento',
      'avaria mecânica',
      'outro motivo',
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: MobusColors.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: MobusColors.borderDark),
          ),
          title: Text(
            'Desvio / Trânsito · ${trip.routeCode}',
            style: MobusTheme.display(size: 16, color: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: reason,
                  dropdownColor: MobusColors.surfaceDark,
                  decoration: const InputDecoration(
                    labelText: 'Motivo do atraso',
                  ),
                  items: reasons
                      .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => reason = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Nota breve (opcional)',
                    hintText: 'Ex: desvio pela avenida paralela...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: MobusColors.warn,
                minimumSize: const Size(150, 42),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Notificar Pais'),
            ),
          ],
        ),
      ),
    );

    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok != true || !mounted) return;

    try {
      await context.read<MobusFirebaseService>().reportTripDelay(
            trip.id,
            reason,
            note,
            routeCode: trip.routeCode,
            latitude: _lastPos?.latitude,
            longitude: _lastPos?.longitude,
          );
      _showToast('Alerta de atraso ($reason) enviado aos encarregados.',
          bg: MobusColors.warn);
    } catch (e) {
      _showToast('Erro ao reportar atraso: $e', bg: MobusColors.red);
    }
  }

  Future<void> _toggleBoarding(StudentModel st, TripModel? trip) async {
    final service = context.read<MobusFirebaseService>();
    final alreadyOnBoard = st.currentJourneyState == 'boarded';
    final nextEvent = alreadyOnBoard ? 'expected' : 'boarded';

    if (_offlineMode) {
      await service.queueOfflineAttendance(
        studentId: st.id,
        studentName: st.fullName,
        eventType: nextEvent,
        tripId: trip?.id,
        latitude: _lastPos?.latitude,
        longitude: _lastPos?.longitude,
      );
      await _refreshOfflineCount();
      _showToast('Modo offline: presença guardada na fila local.',
          bg: MobusColors.warn);
      return;
    }

    try {
      await service.markQuickAttendance(
        student: st,
        eventType: nextEvent,
        tripId: trip?.id,
        latitude: _lastPos?.latitude,
        longitude: _lastPos?.longitude,
      );
      _showToast(
        nextEvent == 'boarded'
            ? '${st.fullName.split(' ').first} registado(a) a bordo.'
            : 'Estado de ${st.fullName.split(' ').first} atualizado.',
        bg: MobusColors.ok,
      );
    } catch (_) {
      await _refreshOfflineCount();
      _showToast('Sem rede: presença guardada na fila offline.',
          bg: MobusColors.warn);
    }
  }

  Future<void> _showPinDialog(
      StudentModel student, TripModel? trip, String phase) async {
    final service = context.read<MobusFirebaseService>();
    final lockUntil = service.getPinLockExpiry(student.id);
    if (lockUntil != null) {
      final secs = lockUntil.difference(DateTime.now()).inSeconds.clamp(1, 300);
      _showToast(
        'Aluno bloqueado por segurança. Tente novamente em ${secs}s.',
        bg: MobusColors.red,
      );
      return;
    }

    final ctrl = TextEditingController();
    bool validating = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor: MobusColors.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: MobusColors.borderDark),
          ),
          title: Row(
            children: [
              const Icon(Icons.verified_user_rounded,
                  color: MobusColors.ok, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  phase == 'boarding'
                      ? 'Validar Embarque · ${student.fullName}'
                      : 'Validar PIN · ${student.fullName}',
                  style: MobusTheme.display(size: 15, color: Colors.white),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tentativas restantes: ${service.remainingPinAttempts(student.id)}/${MobusFirebaseService.maxPinAttempts}',
                style: const TextStyle(fontSize: 12, color: MobusColors.dim),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                enabled: !validating,
                keyboardType: TextInputType.number,
                maxLength: 4,
                autofocus: true,
                textAlign: TextAlign.center,
                onChanged: (_) => setDialog(() {}),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 10,
                  color: Colors.white,
                ),
                decoration: const InputDecoration(
                  labelText: 'PIN de 4 dígitos',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: validating ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: MobusColors.ok,
                minimumSize: const Size(124, 42),
              ),
              onPressed: (validating || ctrl.text.trim().length != 4)
                  ? null
                  : () async {
                      setDialog(() => validating = true);
                      try {
                        final ok = await service.validateHandoverPin(
                          student: student,
                          enteredPin: ctrl.text,
                          phase: phase,
                          tripId: trip?.id,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        final okLabel = phase == 'boarding'
                            ? 'Embarque confirmado'
                            : 'Entrega confirmada';
                        _showToast(
                          ok
                              ? 'PIN válido! $okLabel e encarregado notificado.'
                              : 'PIN inválido. Restam ${service.remainingPinAttempts(student.id)} tentativa(s).',
                          bg: ok ? MobusColors.ok : MobusColors.red,
                        );
                      } catch (e) {
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        _showToast('$e', bg: MobusColors.red);
                      }
                    },
              child: validating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text('Validar'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _callGuardian(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.isEmpty) return;
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _whatsAppGuardian(String phone, String studentName) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    final msg = Uri.encodeComponent(
        'Olá! Mensagem do motorista MôBus referente ao transporte de $studentName.');
    final uri = Uri.parse('https://wa.me/$digits?text=$msg');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _navigateToStop(RouteStopModel stop) async {
    final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${stop.latitude},${stop.longitude}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<MobusFirebaseService>();
    final profile = service.profile;
    final driverName = profile?.fullName ?? 'Motorista MôBus';

    return StreamBuilder<List<RouteModel>>(
      stream: service.routesStream(),
      builder: (context, routesSnap) {
        final routes = routesSnap.data ?? [];
        return StreamBuilder<List<TripModel>>(
          stream: service.tripsStream(),
          builder: (context, tripsSnap) {
            final allTrips = tripsSnap.data ?? [];
            final myDriverId = profile?.driverId;
            final assignedTrips =
                (myDriverId != null && !(profile?.isStaff ?? false))
                    ? allTrips.where((t) => t.driverId == myDriverId).toList()
                    : allTrips;
            final trips = assignedTrips.isNotEmpty ? assignedTrips : allTrips;

            final trip = trips.isEmpty
                ? null
                : trips.firstWhere(
                    (t) => t.id == _selectedTripId,
                    orElse: () => trips.first,
                  );

            final matchedRoute = trip == null
                ? null
                : routes.where((r) =>
                    r.code.trim().toUpperCase() ==
                    trip.routeCode.trim().toUpperCase());
            final activeRoute =
                (matchedRoute != null && matchedRoute.isNotEmpty)
                    ? matchedRoute.first
                    : (routes.isNotEmpty ? routes.first : null);

            return StreamBuilder<List<StudentModel>>(
              stream: service.allStudentsStream(),
              builder: (context, studentsSnap) {
                final allStudents = studentsSnap.data ?? [];
                final manifest = trip == null
                    ? allStudents
                    : allStudents
                        .where((s) =>
                            s.routeCode.toUpperCase() ==
                            trip.routeCode.toUpperCase())
                        .toList();

                return StreamBuilder<List<VehicleModel>>(
                  stream: service.vehiclesStream(),
                  builder: (context, vehiclesSnap) {
                    final vehicles = vehiclesSnap.data ?? [];
                    final activeVehicle = trip?.vehicleId != null
                        ? vehicles
                            .where((v) => v.id == trip!.vehicleId)
                            .firstOrNull
                        : (trip != null
                            ? vehicles
                                .where((v) =>
                                    (v.routeCode ?? '').toUpperCase() ==
                                    trip.routeCode.toUpperCase())
                                .firstOrNull
                            : vehicles.firstOrNull);

                    return Column(
                      children: [
                        Expanded(
                          child: _tab == 0
                              ? _buildCockpitTab(
                                  driverName: driverName,
                                  trips: trips,
                                  trip: trip,
                                  routes: routes,
                                  activeRoute: activeRoute,
                                  manifest: manifest,
                                )
                              : _buildStopsTab(
                                  trip: trip,
                                  activeRoute: activeRoute,
                                  manifest: manifest,
                                  vehicle: activeVehicle,
                                ),
                        ),
                        MobusBottomNav(
                          currentIndex: _tab,
                          onTap: (i) {
                            if (i == 2) {
                              showMobusAttendanceSheet(
                                context: context,
                                students: manifest,
                                routeCode: trip?.routeCode ??
                                    activeRoute?.code ??
                                    'ROTA',
                                routeName: trip?.routeName ??
                                    activeRoute?.name ??
                                    'Rota atribuída',
                              );
                            } else if (i == 3) {
                              setState(() => _offlineMode = !_offlineMode);
                              _showToast(
                                _offlineMode
                                    ? 'Modo Offline ativo — fila local ativada.'
                                    : 'Rede restabelecida — sincronização ativa.',
                                bg: _offlineMode
                                    ? MobusColors.warn
                                    : MobusColors.ok,
                              );
                            } else if (i == 4) {
                              showMobusSosSheet(
                                context: context,
                                service: service,
                                darkMode: true,
                                routeCode: trip?.routeCode,
                                tripId: trip?.id,
                                roleLabel: 'Motorista',
                              );
                            } else {
                              setState(() => _tab = i);
                            }
                          },
                          items: [
                            const MobusNavItem(
                              icon: Icons.navigation_outlined,
                              activeIcon: Icons.navigation_rounded,
                              label: 'Viagem',
                            ),
                            const MobusNavItem(
                              icon: Icons.map_outlined,
                              activeIcon: Icons.map_rounded,
                              label: 'Paragens',
                            ),
                            const MobusNavItem(
                              icon: Icons.assignment_outlined,
                              activeIcon: Icons.assignment_rounded,
                              label: 'Pauta',
                            ),
                            MobusNavItem(
                              icon: _offlineMode
                                  ? Icons.wifi_off_rounded
                                  : Icons.wifi_rounded,
                              label: _offlineMode ? 'Offline' : 'Rede',
                              accentColor: _offlineMode ? MobusColors.warn : null,
                              alwaysHighlight: _offlineMode,
                            ),
                            const MobusNavItem(
                              icon: Icons.shield_outlined,
                              activeIcon: Icons.shield_rounded,
                              label: 'SOS',
                              accentColor: MobusColors.red,
                              alwaysHighlight: true,
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildCockpitTab({
    required String driverName,
    required List<TripModel> trips,
    required TripModel? trip,
    required List<RouteModel> routes,
    required RouteModel? activeRoute,
    required List<StudentModel> manifest,
  }) {
    final screenH = MediaQuery.of(context).size.height;
    final sheetHeight = (_sheetExpanded ? screenH * 0.62 : screenH * 0.42)
        .clamp(290.0, screenH * 0.72);
    final stops = activeRoute?.stops ?? const <RouteStopModel>[];
    final nextStop = stops.isNotEmpty ? stops.first : null;
    final routeCode = trip?.routeCode ?? activeRoute?.code ?? 'ATRIBUÍDA';
    final routeTitle = trip != null
        ? '${trip.routeCode} · ${trip.routeName}'
        : activeRoute != null
            ? '${activeRoute.code} · ${activeRoute.name}'
            : 'Sem rota atribuída à viagem';
    final isRunning = trip != null && trip.isActiveTrip;
    final isCompleted = trip?.state == 'completed';
    final sweepDone = (trip?.emptyBusSweepVerified ?? false) || _localSweepConfirmed;
    final boardedCount = manifest
        .where((s) =>
            s.currentJourneyState == 'boarded' ||
            s.currentJourneyState == 'in_transit')
        .length;
    final etaMinutes = _delay10Active ? 14 : (isRunning ? 6 : 12);

    return ColoredBox(
      color: MobusColors.bgDark,
      child: Stack(
        children: [
          // 1. Full-Screen Waze-Style Dark Route Map
          Positioned.fill(
            child: LiveRouteMap(
              routes: routes,
              trips: trips,
              focusRouteCode: trip?.routeCode ?? activeRoute?.code,
              filterBusesToRoute: true,
              darkMode: true,
              fullScreen: true,
              recenterBottomOffset: sheetHeight + 12,
            ),
          ),

          // 2. Floating Top Bar: Route Pill + Pauta + Carbon Next-Stop HUD + Banners
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: MobusColors.bgDark.withValues(alpha: 0.90),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: MobusColors.red,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                routeTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => showMobusAttendanceSheet(
                        context: context,
                        students: manifest,
                        routeCode: routeCode,
                        routeName: trip?.routeName ??
                            activeRoute?.name ??
                            'Rota atribuída',
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: MobusColors.red,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 8),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.assignment_rounded,
                                size: 12, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'Pauta',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Floating Carbon Next-Stop HUD
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: MobusColors.bgDark.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black45,
                        blurRadius: 14,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: MobusColors.red.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: MobusColors.red.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Icon(
                          Icons.navigation_rounded,
                          color: MobusColors.red,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: MobusColors.red,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'PRÓXIMA PARAGEM · $routeCode',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: MobusColors.dim,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              nextStop?.name ??
                                  trip?.routeName ??
                                  'Destino Escolar',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MobusTheme.display(
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'CHEGADA',
                            style: TextStyle(
                              color: MobusColors.dim,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '~$etaMinutes min',
                            style: const TextStyle(
                              color: MobusColors.red,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      if (nextStop != null) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _navigateToStop(nextStop),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: const Icon(
                              Icons.directions_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Floating Offline Mode Banner
                if (_offlineMode) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: MobusColors.warn.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.wifi_off_rounded,
                            size: 14, color: MobusColors.bgDark),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'Modo Offline Ativo — fila local',
                            style: TextStyle(
                              color: MobusColors.bgDark,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: _syncOfflineQueue,
                          child: const Text(
                            'Reconectar',
                            style: TextStyle(
                              color: MobusColors.bgDark,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Floating GPS Denied Banner
                if (_gpsPermissionDenied) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: MobusColors.red.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 14, color: Colors.white),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'Permissão GPS recusada. Ative para transmitir a rota.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (trip != null)
                          InkWell(
                            onTap: () => _startGps(trip.id),
                            child: const Text(
                              'Tentar',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 3. Expandable Driver Dark-Mode Bottom Sheet
          Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              height: sheetHeight,
              decoration: BoxDecoration(
                color: _sheetBg,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black87,
                    blurRadius: 30,
                    offset: Offset(0, -10),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Drag Handle
                  InkWell(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(26)),
                    onTap: () =>
                        setState(() => _sheetExpanded = !_sheetExpanded),
                    child: SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: const Color(0xFF52525B),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _sheetExpanded
                                  ? 'TOQUE PARA RECOLHER'
                                  : 'LISTA DE ALUNOS E WALKIE-TALKIE',
                              style: const TextStyle(
                                color: MobusColors.dim,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Scrollable Cockpit Body
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                      children: [
                        // Telemetry & Offline Queue Strip
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: _cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.10),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  _telemetryDot(
                                    color: _gpsPermissionDenied
                                        ? MobusColors.red
                                        : _broadcastingGps
                                            ? const Color(0xFF34D399)
                                            : const Color(0xFF71717A),
                                    label: 'GPS:',
                                    value: _gpsPermissionDenied
                                        ? 'Sem perm.'
                                        : _broadcastingGps
                                            ? 'Ligado'
                                            : 'Desligado',
                                  ),
                                  const Spacer(),
                                  _telemetryDot(
                                    color: _offlineMode
                                        ? const Color(0xFFFBBF24)
                                        : const Color(0xFF34D399),
                                    label: 'Rede:',
                                    value: _offlineMode ? 'Offline' : 'Online',
                                    valueColor: _offlineMode
                                        ? const Color(0xFFFCD34D)
                                        : const Color(0xFF34D399),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  Text(
                                    'Em fila: $_offlineCount ${_offlineCount == 1 ? 'ponto' : 'pontos'}',
                                    style: const TextStyle(
                                      color: MobusColors.dim,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (_offlineCount > 0) ...[
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: _syncingQueue
                                          ? null
                                          : _syncOfflineQueue,
                                      child: Text(
                                        _syncingQueue
                                            ? 'A enviar...'
                                            : 'Sincronizar',
                                        style: const TextStyle(
                                          color: MobusColors.warn,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const Spacer(),
                                  Text(
                                    _lastGpsUploadAt != null
                                        ? 'Envio: ${_formatClock(_lastGpsUploadAt!)}'
                                        : 'Sem envios',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Multi-trip Selector Pills
                        if (trips.length > 1) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 30,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: trips.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 6),
                              itemBuilder: (_, i) {
                                final t = trips[i];
                                final selected = t.id == trip?.id;
                                final leg =
                                    t.legType == 'afternoon' ? 'Tarde' : 'Manhã';
                                return InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => setState(() {
                                    _selectedTripId = t.id;
                                    _localSweepConfirmed = false;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? MobusColors.red
                                          : _cardBg,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: selected
                                            ? MobusColors.red
                                            : Colors.white
                                                .withValues(alpha: 0.14),
                                      ),
                                    ),
                                    child: Text(
                                      '${t.routeCode} · $leg',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],

                        const SizedBox(height: 10),

                        // Empty-Bus Sweep Banner when trip is active/completed
                        if (trip != null && (isRunning || isCompleted)) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              final ok = await _showEmptyBusSweepDialog(trip);
                              if (ok != true || !mounted) return;
                              await context
                                  .read<MobusFirebaseService>()
                                  .verifyEmptyBusSweep(trip.id);
                              if (mounted) {
                                setState(() => _localSweepConfirmed = true);
                              }
                              _showToast(
                                'Verificação anti-esquecimento concluída: 0 alunos no autocarro.',
                                bg: MobusColors.ok,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: sweepDone
                                    ? MobusColors.ok.withValues(alpha: 0.16)
                                    : MobusColors.red.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: sweepDone
                                      ? MobusColors.ok.withValues(alpha: 0.45)
                                      : MobusColors.red.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          sweepDone
                                              ? 'VERIFICAÇÃO CONCLUÍDA'
                                              : 'INSPEÇÃO OBRIGATÓRIA DE SEGURANÇA',
                                          style: TextStyle(
                                            color: sweepDone
                                                ? const Color(0xFF6EE7B7)
                                                : Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          sweepDone
                                              ? 'Fila do fundo verificada · Autocarro vazio'
                                              : 'Toque após confirmar a fila do fundo vazia',
                                          style: TextStyle(
                                            color: sweepDone
                                                ? const Color(0xFFA7F3D0)
                                                : Colors.white70,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: sweepDone
                                          ? MobusColors.ok
                                          : MobusColors.red,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      sweepDone
                                          ? Icons.check_rounded
                                          : Icons.verified_user_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],

                        // Primary Thumb-Zone Drive Controls
                        if (trip == null)
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: _cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.10)),
                            ),
                            child: const Text(
                              'Nenhuma viagem atribuída ao seu perfil neste momento.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: MobusColors.dim, fontSize: 12),
                            ),
                          )
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isCompleted
                                        ? Colors.white
                                        : isRunning
                                            ? const Color(0xFF27272A)
                                            : MobusColors.ok,
                                    foregroundColor: isCompleted
                                        ? MobusColors.bgDark
                                        : Colors.white,
                                    minimumSize: const Size.fromHeight(48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      side: isRunning
                                          ? BorderSide(
                                              color: Colors.white
                                                  .withValues(alpha: 0.15))
                                          : BorderSide.none,
                                    ),
                                  ),
                                  onPressed: () => _handlePrimaryTripAction(
                                    trip,
                                    driverName,
                                  ),
                                  icon: Icon(
                                    isCompleted
                                        ? Icons.replay_rounded
                                        : isRunning
                                            ? Icons.check_circle_rounded
                                            : Icons.play_arrow_rounded,
                                    size: 19,
                                  ),
                                  label: Text(
                                    isCompleted
                                        ? (sweepDone
                                            ? 'Recomeçar rota'
                                            : 'Confirme acima')
                                        : isRunning
                                            ? 'Concluir Rota'
                                            : 'Iniciar Viagem',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  setState(
                                      () => _delay10Active = !_delay10Active);
                                  if (_delay10Active) {
                                    _sendQuickMessage(
                                      routeCode,
                                      'Trânsito congestionado na via (+10 min de atraso).',
                                      tripId: trip.id,
                                      schoolId: trip.schoolId,
                                    );
                                    context
                                        .read<MobusFirebaseService>()
                                        .reportTripDelay(
                                          trip.id,
                                          'trânsito intenso',
                                          'Atraso rápido de +10 min comunicado.',
                                          routeCode: trip.routeCode,
                                          latitude: _lastPos?.latitude,
                                          longitude: _lastPos?.longitude,
                                        )
                                        .catchError((_) {});
                                    _showToast(
                                      'Atraso de 10 min comunicado aos encarregados.',
                                      bg: MobusColors.red,
                                    );
                                  } else {
                                    _showToast('Atraso removido.');
                                  }
                                },
                                child: Container(
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: _delay10Active
                                        ? MobusColors.red
                                        : const Color(0xFF27272A),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: _delay10Active
                                          ? MobusColors.red
                                          : Colors.white
                                              .withValues(alpha: 0.12),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.schedule_rounded,
                                          size: 14, color: Colors.white),
                                      const SizedBox(width: 4),
                                      Text(
                                        _delay10Active
                                            ? '+10m Ativo'
                                            : '+10m Atraso',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => _showDelayDialog(trip),
                                  child: Container(
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: trip.isDelayed
                                          ? MobusColors.warn
                                              .withValues(alpha: 0.18)
                                          : MobusColors.bgDark,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFFFBBF24)
                                            .withValues(alpha: 0.40),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.warning_amber_rounded,
                                            size: 14,
                                            color: Color(0xFFFCD34D)),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            trip.isDelayed &&
                                                    trip.delayReason != null
                                                ? 'Desvio (${trip.delayReason})'
                                                : 'Desvio / Trânsito',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFFFCD34D),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _broadcastingGps
                                    ? _stopGps()
                                    : _startGps(trip.id),
                                child: Container(
                                  height: 38,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: _broadcastingGps
                                        ? MobusColors.ok.withValues(alpha: 0.18)
                                        : MobusColors.bgDark,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: _broadcastingGps
                                          ? MobusColors.ok
                                              .withValues(alpha: 0.50)
                                          : Colors.white
                                              .withValues(alpha: 0.14),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _broadcastingGps
                                            ? Icons.gps_fixed_rounded
                                            : Icons.gps_not_fixed_rounded,
                                        size: 14,
                                        color: _broadcastingGps
                                            ? const Color(0xFF6EE7B7)
                                            : MobusColors.dim,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _broadcastingGps ? 'GPS ON' : 'GPS',
                                        style: TextStyle(
                                          color: _broadcastingGps
                                              ? const Color(0xFF6EE7B7)
                                              : Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 10),

                        // Waze-Style 1-Tap Hazard Reporting (Live Firestore)
                        StreamBuilder<List<RoadHazardModel>>(
                          stream: context
                              .read<MobusFirebaseService>()
                              .roadHazardsStream(routeCode),
                          builder: (context, hazSnap) {
                            final activeHazards = hazSnap.data ?? const [];
                            final currentHazard = activeHazards.isNotEmpty
                                ? activeHazards.first
                                : null;
                            return Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _cardBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.10),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.warning_amber_rounded,
                                          size: 12, color: Color(0xFFFBBF24)),
                                      const SizedBox(width: 5),
                                      const Expanded(
                                        child: Text(
                                          'REPORTAR NA VIA (ESTILO WAZE)',
                                          style: TextStyle(
                                            color: MobusColors.dim,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ),
                                      if (currentHazard != null)
                                        InkWell(
                                          onTap: () async {
                                            try {
                                              await context
                                                  .read<MobusFirebaseService>()
                                                  .clearRoadHazard(
                                                      currentHazard.id);
                                              _showToast(
                                                  'Alerta de via removido em tempo real.');
                                            } catch (e) {
                                              _showToast(
                                                  'Erro ao limpar alerta: $e',
                                                  bg: MobusColors.red);
                                            }
                                          },
                                          child: const Text(
                                            'Limpar',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 7),
                                  Row(
                                    children: [
                                      _hazardButton(
                                        label: 'Engarrafamento',
                                        icon: Icons.traffic_rounded,
                                        routeCode: routeCode,
                                        tripId: trip?.id,
                                        schoolId: trip?.schoolId,
                                        activeHazard: currentHazard,
                                      ),
                                      const SizedBox(width: 6),
                                      _hazardButton(
                                        label: 'Chuva Forte',
                                        icon: Icons.thunderstorm_rounded,
                                        routeCode: routeCode,
                                        tripId: trip?.id,
                                        schoolId: trip?.schoolId,
                                        activeHazard: currentHazard,
                                      ),
                                      const SizedBox(width: 6),
                                      _hazardButton(
                                        label: 'Obras na Via',
                                        icon: Icons.construction_rounded,
                                        routeCode: routeCode,
                                        tripId: trip?.id,
                                        schoolId: trip?.schoolId,
                                        activeHazard: currentHazard,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),

                        const SizedBox(height: 10),

                        // Driver 1-Tap Walkie-Talkie Bar (Live Firestore)
                        StreamBuilder<List<RouteMessageModel>>(
                          stream: context
                              .read<MobusFirebaseService>()
                              .routeMessagesStream(routeCode),
                          builder: (context, msgSnap) {
                            final liveMessages = (msgSnap.data ?? const [])
                                .map(
                                  (m) => MobusQuickMessage(
                                    id: '${m.id}',
                                    fromDriver: m.fromDriver,
                                    senderName: m.senderName,
                                    text: m.text,
                                    time: m.timeLabel,
                                  ),
                                )
                                .toList();
                            return Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _cardBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.10),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.radio_rounded,
                                          size: 12, color: MobusColors.red),
                                      const SizedBox(width: 5),
                                      const Expanded(
                                        child: Text(
                                          'WALKIE-TALKIE RÁPIDO',
                                          style: TextStyle(
                                            color: MobusColors.dim,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () => showMobusWalkieTalkieSheet(
                                          context: context,
                                          darkMode: true,
                                          isDriver: true,
                                          partnerLabel:
                                              'Encarregados · $routeCode',
                                          messages: liveMessages,
                                          onSend: (msg) => _sendQuickMessage(
                                            routeCode,
                                            msg,
                                            tripId: trip?.id,
                                            schoolId: trip?.schoolId,
                                          ),
                                        ),
                                        child: Text(
                                          'Histórico (${liveMessages.length})',
                                          style: const TextStyle(
                                            color: MobusColors.red,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 7),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: const [
                                      'Já cheguei à paragem.',
                                      'Aguardando 2 minutos.',
                                      'Trânsito intenso (+5 min).',
                                    ].map((msg) {
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () => _sendQuickMessage(
                                          routeCode,
                                          msg,
                                          tripId: trip?.id,
                                          schoolId: trip?.schoolId,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: MobusColors.bgDark,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: Colors.white
                                                  .withValues(alpha: 0.14),
                                            ),
                                          ),
                                          child: Text(
                                            msg,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),

                        const SizedBox(height: 10),

                        // Inline Student Boarding & PIN Checklist
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.10),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'PASSAGEIROS ($boardedCount a bordo / ${manifest.length})',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                  const Text(
                                    'Toque para registar',
                                    style: TextStyle(
                                      color: MobusColors.dim,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (manifest.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 14),
                                  child: Text(
                                    'Sem alunos atribuídos a esta rota.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: MobusColors.dim,
                                      fontSize: 12,
                                    ),
                                  ),
                                )
                              else
                                ...List.generate(manifest.length, (i) {
                                  final st = manifest[i];
                                  final onBoard =
                                      st.currentJourneyState == 'boarded' ||
                                          st.currentJourneyState == 'in_transit';
                                  final handedOver =
                                      st.currentJourneyState == 'handed_over';
                                  final absent =
                                      st.currentJourneyState == 'absent';

                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 9),
                                    decoration: BoxDecoration(
                                      border: i < manifest.length - 1
                                          ? Border(
                                              bottom: BorderSide(
                                                color: Colors.white
                                                    .withValues(alpha: 0.08),
                                              ),
                                            )
                                          : null,
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            MobusAvatar(
                                              photoUrl: st.photoUrl,
                                              name: st.fullName,
                                              size: 32,
                                              backgroundColor: const Color(0xFF27272A),
                                              foregroundColor: Colors.white,
                                              borderColor: Colors.white.withValues(alpha: 0.16),
                                            ),
                                            const SizedBox(width: 9),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          st.fullName,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                      ),
                                                      if (absent) ...[
                                                        const SizedBox(
                                                            width: 6),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 5,
                                                            vertical: 1,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: MobusColors
                                                                .red
                                                                .withValues(
                                                                    alpha:
                                                                        0.20),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        4),
                                                            border: Border.all(
                                                              color: MobusColors
                                                                  .red
                                                                  .withValues(
                                                                      alpha:
                                                                          0.40),
                                                            ),
                                                          ),
                                                          child: const Text(
                                                            'Ausente',
                                                            style: TextStyle(
                                                              color: Color(
                                                                  0xFFFF6B78),
                                                              fontSize: 9,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  const SizedBox(height: 1),
                                                  Text(
                                                    st.stopName.isNotEmpty
                                                        ? st.stopName
                                                        : 'Paragem Oficial',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: MobusColors.dim,
                                                      fontSize: 10,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            if (st.guardianPhone.isNotEmpty) ...[
                                              InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                onTap: () => _callGuardian(
                                                    st.guardianPhone),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.all(6),
                                                  decoration: BoxDecoration(
                                                    color: MobusColors.ok
                                                        .withValues(
                                                            alpha: 0.14),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: const Icon(
                                                    Icons.phone_rounded,
                                                    size: 13,
                                                    color: Color(0xFF4ADE80),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                onTap: () => _whatsAppGuardian(
                                                  st.guardianPhone,
                                                  st.fullName,
                                                ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.all(6),
                                                  decoration: BoxDecoration(
                                                    color: MobusColors.ok
                                                        .withValues(
                                                            alpha: 0.14),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: const Icon(
                                                    Icons.chat_rounded,
                                                    size: 13,
                                                    color: Color(0xFF4ADE80),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              onTap: (absent || handedOver)
                                                  ? null
                                                  : () => _toggleBoarding(
                                                      st, trip),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: onBoard
                                                      ? MobusColors.ok
                                                      : const Color(0xFF27272A),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  border: onBoard
                                                      ? null
                                                      : Border.all(
                                                          color: Colors.white
                                                              .withValues(
                                                                  alpha: 0.15),
                                                        ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      onBoard
                                                          ? 'A bordo'
                                                          : 'Entrou',
                                                      style: TextStyle(
                                                        color: (absent ||
                                                                handedOver)
                                                            ? MobusColors.dim
                                                            : Colors.white,
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                    if (onBoard) ...[
                                                      const SizedBox(width: 3),
                                                      const Icon(
                                                        Icons.check_rounded,
                                                        size: 12,
                                                        color: Colors.white,
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              onTap: (absent || handedOver)
                                                  ? null
                                                  : () => _showPinDialog(
                                                        st,
                                                        trip,
                                                        onBoard
                                                            ? 'dropoff'
                                                            : 'boarding',
                                                      ),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: handedOver
                                                      ? MobusColors.ok
                                                      : Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  border: handedOver
                                                      ? null
                                                      : Border.all(
                                                          color: Colors.white
                                                              .withValues(
                                                                  alpha: 0.22),
                                                        ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      handedOver
                                                          ? 'Entregue'
                                                          : 'Validar PIN',
                                                      style: TextStyle(
                                                        color: absent
                                                            ? Colors.white30
                                                            : Colors.white,
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                    if (handedOver) ...[
                                                      const SizedBox(width: 3),
                                                      const Icon(
                                                        Icons.check_rounded,
                                                        size: 12,
                                                        color: Colors.white,
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStopsTab({
    required TripModel? trip,
    required RouteModel? activeRoute,
    required List<StudentModel> manifest,
    required VehicleModel? vehicle,
  }) {
    final stops = activeRoute?.stops ?? const <RouteStopModel>[];
    final routeCode = trip?.routeCode ?? activeRoute?.code ?? 'Rota Atribuída';
    final busLabel =
        vehicle != null ? '#${vehicle.fleetNumber}' : 'Viatura Oficial';

    return ColoredBox(
      color: MobusColors.bgDark,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Paragens · $routeCode',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MobusTheme.display(size: 18, color: Colors.white),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => showMobusVehicleDocsSheet(
                  context: context,
                  vehicle: vehicle,
                ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: _cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.description_rounded,
                          size: 14, color: MobusColors.red),
                      SizedBox(width: 5),
                      Text(
                        'Documentos',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (stops.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: MobusColors.surfaceDark,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: const Text(
                'Nenhuma paragem configurada para a sua viagem atribuída.',
                style: TextStyle(color: MobusColors.dim, fontSize: 12),
              ),
            )
          else
            ...List.generate(stops.length, (i) {
              final st = stops[i];
              final stopStudents = manifest.where((s) {
                if (s.stopIndex != null && s.stopIndex == i) return true;
                return s.stopName.trim().toLowerCase() ==
                    st.name.trim().toLowerCase();
              }).length;
              final subtitle = i == 0
                  ? 'Partida Inicial · ${st.scheduledTime}'
                  : i == stops.length - 1
                      ? 'Destino Escolar · ${st.scheduledTime}'
                      : 'Paragem intermédia · ${st.scheduledTime}';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MobusColors.surfaceDark,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: MobusColors.red,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            st.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              color: MobusColors.dim,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Text(
                        '$stopStudents alunos',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Navegar',
                      onPressed: () => _navigateToStop(st),
                      icon: const Icon(
                        Icons.directions_rounded,
                        size: 18,
                        color: MobusColors.dim,
                      ),
                    ),
                  ],
                ),
              );
            }),
          const SizedBox(height: 10),

          // Fuel Quick-Log Card (Posto Pumangol)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MobusColors.surfaceDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.local_gas_station_rounded,
                        size: 16, color: MobusColors.red),
                    SizedBox(width: 6),
                    Text(
                      'Registo de Abastecimento (Luanda)',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Autocarro $busLabel · Posto Pumangol',
                  style: const TextStyle(color: MobusColors.dim, fontSize: 11),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _fuelCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Litros (ex: 45L)',
                          hintStyle: const TextStyle(
                            color: Color(0xFF71717A),
                            fontSize: 12,
                          ),
                          filled: true,
                          fillColor: MobusColors.bgDark,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 11),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.15),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.15),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: MobusColors.red,
                        minimumSize: const Size(88, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: _savingFuel
                          ? null
                          : () async {
                              final raw = _fuelCtrl.text
                                  .trim()
                                  .replaceAll(RegExp(r'[^0-9.,]'), '')
                                  .replaceAll(',', '.');
                              final liters = double.tryParse(raw);
                              if (liters == null || liters <= 0 || liters > 500) {
                                _showToast(
                                  'Indique os litros abastecidos (ex: 45).',
                                  bg: MobusColors.warn,
                                );
                                return;
                              }
                              setState(() => _savingFuel = true);
                              try {
                                await context
                                    .read<MobusFirebaseService>()
                                    .logFuel(
                                      routeCode: routeCode,
                                      liters: liters,
                                      station: 'Posto Pumangol',
                                      vehicleId: vehicle?.id,
                                      fleetNumber: vehicle?.fleetNumber,
                                      schoolId: trip?.schoolId ??
                                          vehicle?.assignedSchoolId,
                                    );
                                _fuelCtrl.clear();
                                _showToast(
                                  'Abastecimento de ${liters.toStringAsFixed(0)}L guardado no Firebase ($busLabel).',
                                  bg: MobusColors.ok,
                                );
                              } catch (e) {
                                _showToast(
                                  'Erro ao guardar abastecimento: $e',
                                  bg: MobusColors.red,
                                );
                              } finally {
                                if (mounted) {
                                  setState(() => _savingFuel = false);
                                }
                              }
                            },
                      child: Text(
                        _savingFuel ? 'A guardar...' : 'Guardar',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                StreamBuilder<List<FuelLogModel>>(
                  stream: context.read<MobusFirebaseService>().fuelLogsStream(),
                  builder: (context, fuelSnap) {
                    final logs = (fuelSnap.data ?? const []).take(3).toList();
                    if (logs.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Divider(color: MobusColors.borderDark, height: 1),
                          const SizedBox(height: 8),
                          const Text(
                            'ÚLTIMOS ABASTECIMENTOS',
                            style: TextStyle(
                              color: MobusColors.dim,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ...logs.map(
                            (l) => Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${l.liters.toStringAsFixed(0)}L · ${l.station ?? 'Posto'}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    l.routeCode,
                                    style: const TextStyle(
                                      color: MobusColors.dim,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Legal & Account Link
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const LegalComplianceScreen(),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: MobusColors.surfaceDark,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.privacy_tip_outlined,
                      size: 18, color: MobusColors.dim),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Privacidade, Termos & Conta',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: MobusColors.dim),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _telemetryDot({
    required Color color,
    required String label,
    required String value,
    Color valueColor = const Color(0xFFF4F4F5),
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: MobusColors.dim, fontSize: 10),
        ),
        const SizedBox(width: 4),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _hazardButton({
    required String label,
    required IconData icon,
    required String routeCode,
    required int? tripId,
    required int? schoolId,
    required RoadHazardModel? activeHazard,
  }) {
    final active = activeHazard != null && activeHazard.label == label;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final svc = context.read<MobusFirebaseService>();
          try {
            if (active) {
              await svc.clearRoadHazard(activeHazard.id);
              _showToast('Alerta removido.');
            } else {
              await svc.reportRoadHazard(
                routeCode: routeCode,
                label: label,
                tripId: tripId,
                schoolId: schoolId,
                latitude: _lastPos?.latitude,
                longitude: _lastPos?.longitude,
              );
              await _sendQuickMessage(
                routeCode,
                'Alerta na via: $label na rota $routeCode.',
                tripId: tripId,
                schoolId: schoolId,
              );
              _showToast('Alerta Waze publicado ao vivo: $label',
                  bg: MobusColors.warn);
            }
          } catch (e) {
            _showToast('Erro ao atualizar alerta: $e', bg: MobusColors.red);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: active ? MobusColors.red : MobusColors.bgDark,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? MobusColors.red
                  : Colors.white.withValues(alpha: 0.10),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
