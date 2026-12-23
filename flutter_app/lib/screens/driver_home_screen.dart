import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/live_route_map.dart';
import 'legal_compliance_screen.dart';

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  int _tab = 0;
  int? _selectedTripId;
  String _manifestFilter = 'all';
  StreamSubscription<Position>? _gpsSub;
  Position? _lastPos;
  bool _broadcastingGps = false;
  int _offlineCount = 0;
  bool _syncingQueue = false;

  @override
  void initState() {
    super.initState();
    _refreshOfflineCount();
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshOfflineCount() async {
    final queue = await context.read<MobusFirebaseService>().getOfflineQueue();
    if (mounted) setState(() => _offlineCount = queue.length);
  }

  Future<void> _syncOfflineQueue() async {
    setState(() => _syncingQueue = true);
    try {
      final synced =
          await context.read<MobusFirebaseService>().flushOfflineQueue();
      await _refreshOfflineCount();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            synced > 0
                ? '$synced registo(s) sincronizado(s) com o Firebase.'
                : 'Sem novos registos para sincronizar.',
          ),
        ),
      );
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

  Future<void> _toggleGps(int tripId) async {
    final service = context.read<MobusFirebaseService>();
    if (_broadcastingGps) {
      await _gpsSub?.cancel();
      _gpsSub = null;
      if (mounted) setState(() => _broadcastingGps = false);
      return;
    }

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (!mounted) return;
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Permissão de localização GPS necessária para transmitir.'),
        ),
      );
      return;
    }

    setState(() => _broadcastingGps = true);
    _gpsSub = Geolocator.getPositionStream(
      locationSettings: _buildLocationSettings(),
    ).listen(
      (pos) {
        if (mounted) setState(() => _lastPos = pos);
        service.publishTripLocation(tripId, pos.latitude, pos.longitude);
      },
      onError: (_) {
        if (mounted) {
          setState(() => _broadcastingGps = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Falha no sinal GPS. Tente novamente.'),
            ),
          );
        }
      },
    );
  }

  ({String state, String label, IconData icon})? _nextGuidedStep(
      TripModel trip) {
    switch (trip.state) {
      case 'scheduled':
        return (
          state: 'driver_checked_in',
          label: 'Confirmar Check-in',
          icon: Icons.how_to_reg_rounded,
        );
      case 'driver_checked_in':
        return (
          state: 'in_progress',
          label: 'Iniciar Viagem',
          icon: Icons.play_arrow_rounded,
        );
      case 'in_progress':
        return (
          state: 'boarding',
          label: 'Iniciar Embarque',
          icon: Icons.groups_rounded,
        );
      case 'at_stop':
      case 'boarding':
        return (
          state: 'at_school',
          label: 'Chegada à Escola',
          icon: Icons.school_rounded,
        );
      case 'at_school':
        return (
          state: 'return_in_progress',
          label: 'Iniciar Regresso',
          icon: Icons.u_turn_left_rounded,
        );
      case 'return_in_progress':
        return (
          state: 'handover_pending',
          label: 'Iniciar Entrega (PIN)',
          icon: Icons.key_rounded,
        );
      case 'handover_pending':
      case 'delayed':
        return (
          state: 'completed',
          label: 'Concluir Viagem',
          icon: Icons.check_circle_rounded,
        );
      default:
        return null;
    }
  }

  Future<void> _transitionTrip(TripModel trip, String nextState) async {
    final service = context.read<MobusFirebaseService>();
    if (nextState == 'completed' && !trip.emptyBusSweepVerified) {
      final doSweep = await _showEmptyBusSweepDialog(trip);
      if (doSweep != true || !mounted) return;
      await service.verifyEmptyBusSweep(trip.id);
      if (!mounted) return;
      await service.updateTripState(
        trip.id,
        'completed',
        routeCode: trip.routeCode,
        emptyBusSweepVerified: true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vistoria confirmada e viagem concluída.'),
        ),
      );
      return;
    }

    try {
      await service.updateTripState(
        trip.id,
        nextState,
        routeCode: trip.routeCode,
        emptyBusSweepVerified: trip.emptyBusSweepVerified,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Estado atualizado: $nextState')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<bool?> _showEmptyBusSweepDialog(TripModel trip) {
    bool checkedSeats = false;
    bool checkedRear = false;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: MobusColors.ok),
              SizedBox(width: 8),
              Expanded(child: Text('Vistoria Anti-Esquecimento')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Obrigatório antes de concluir a viagem ${trip.tripCode}:',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: checkedSeats,
                title: const Text(
                  'Verifiquei todos os bancos e filas laterais.',
                  style: TextStyle(fontSize: 13),
                ),
                onChanged: (v) =>
                    setDialogState(() => checkedSeats = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: checkedRear,
                title: const Text(
                  'Confirmo que o autocarro está completamente vazio.',
                  style: TextStyle(fontSize: 13),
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
    final reasons = [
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
          title: Text('Reportar Atraso · ${trip.routeCode}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: reason,
                  decoration: const InputDecoration(
                    labelText: 'Motivo do atraso',
                    border: OutlineInputBorder(),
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
                    border: OutlineInputBorder(),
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
              style: ElevatedButton.styleFrom(backgroundColor: MobusColors.warn),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Notificar Encarregados'),
            ),
          ],
        ),
      ),
    );

    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok != true || !mounted) return;

    await context.read<MobusFirebaseService>().reportTripDelay(
          trip.id,
          reason,
          note,
          routeCode: trip.routeCode,
          latitude: _lastPos?.latitude,
          longitude: _lastPos?.longitude,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Alerta de atraso ($reason) enviado aos encarregados.'),
      ),
    );
  }

  Future<void> _showSosDialog(TripModel? trip) async {
    String category = 'general_sos';
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.sos_rounded, color: MobusColors.red),
              SizedBox(width: 8),
              Expanded(child: Text('Emergência SOS')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'A localização GPS atual será enviada junto com este alerta para a Central MôBus.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de Ocorrência',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'general_sos',
                      child: Text('Emergência SOS Urgente'),
                    ),
                    DropdownMenuItem(
                      value: 'breakdown',
                      child: Text('Avaria Mecânica'),
                    ),
                    DropdownMenuItem(
                      value: 'medical',
                      child: Text('Emergência Médica'),
                    ),
                    DropdownMenuItem(
                      value: 'traffic_delay',
                      child: Text('Engarrafamento Grave'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => category = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Local / Descrição',
                    border: OutlineInputBorder(),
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
              style: ElevatedButton.styleFrom(backgroundColor: MobusColors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enviar SOS'),
            ),
          ],
        ),
      ),
    );

    final desc = descCtrl.text.trim();
    descCtrl.dispose();
    if (ok != true || !mounted) return;

    await context.read<MobusFirebaseService>().createIncident(
          category: category,
          severity:
              (category == 'general_sos' || category == 'medical')
                  ? 'critical'
                  : 'high',
          description: desc.isEmpty
              ? 'Emergência SOS acionada pelo motorista.'
              : desc,
          routeCode: trip?.routeCode,
          tripId: trip?.id,
          latitude: _lastPos?.latitude,
          longitude: _lastPos?.longitude,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('SOS enviado à Central MôBus.')),
    );
  }

  Future<void> _showPinDialog(
      StudentModel student, TripModel? trip, String phase) async {
    final service = context.read<MobusFirebaseService>();
    final lockUntil = service.getPinLockExpiry(student.id);
    if (lockUntil != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aluno bloqueado temporariamente após 5 tentativas inválidas.',
          ),
        ),
      );
      return;
    }

    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(phase == 'boarding'
            ? 'Validar Embarque · ${student.fullName}'
            : 'Validar Entrega · ${student.fullName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tentativas restantes: ${service.remainingPinAttempts(student.id)}/${MobusFirebaseService.maxPinAttempts}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              maxLength: 4,
              autofocus: true,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                letterSpacing: 8,
              ),
              decoration: const InputDecoration(
                labelText: 'PIN de 4 dígitos',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (ctrl.text.trim().length != 4) return;
              try {
                final ok = await service.validateHandoverPin(
                  student: student,
                  enteredPin: ctrl.text,
                  phase: phase,
                  tripId: trip?.id,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ok
                        ? 'PIN válido! Presença registada e encarregado notificado.'
                        : 'PIN inválido. Restam ${service.remainingPinAttempts(student.id)} tentativa(s).'),
                  ),
                );
              } catch (e) {
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$e')),
                );
              }
            },
            child: const Text('Validar'),
          ),
        ],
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

    return StreamBuilder<List<RouteModel>>(
      stream: service.routesStream(),
      builder: (context, routesSnap) {
        final routes = routesSnap.data ?? [];
        return StreamBuilder<List<TripModel>>(
          stream: service.tripsStream(),
          builder: (context, tripsSnap) {
            final allTrips = tripsSnap.data ?? [];
            final myDriverId = profile?.driverId;
            final assignedTrips = (myDriverId != null && !(profile?.isStaff ?? false))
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
                final students = studentsSnap.data ?? [];
                final manifest = trip == null
                    ? students
                    : students
                        .where((s) =>
                            s.routeCode.toUpperCase() ==
                            trip.routeCode.toUpperCase())
                        .toList();

                final pages = [
                  _buildTripTab(
                    trips: trips,
                    trip: trip,
                    routes: routes,
                    activeRoute: activeRoute,
                    manifestCount: manifest.length,
                  ),
                  _buildManifestTab(manifest: manifest, trip: trip),
                  _buildIncidentsTab(trip: trip),
                ];

                return Column(
                  children: [
                    if (_offlineCount > 0)
                      Container(
                        width: double.infinity,
                        color: MobusColors.warn.withValues(alpha: 0.2),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        child: Row(
                          children: [
                            const Icon(Icons.cloud_off_rounded,
                                size: 18, color: MobusColors.warn),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$_offlineCount registo(s) em fila offline.',
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                            TextButton(
                              onPressed:
                                  _syncingQueue ? null : _syncOfflineQueue,
                              child: Text(_syncingQueue
                                  ? 'A enviar...'
                                  : 'Sincronizar'),
                            ),
                          ],
                        ),
                      ),
                    Expanded(child: pages[_tab]),
                    NavigationBar(
                      selectedIndex: _tab,
                      height: 64,
                      onDestinationSelected: (i) => setState(() => _tab = i),
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.directions_bus_outlined),
                          selectedIcon: Icon(Icons.directions_bus_rounded),
                          label: 'Viagem',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.fact_check_outlined),
                          selectedIcon: Icon(Icons.fact_check_rounded),
                          label: 'Manifesto',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.warning_amber_outlined),
                          selectedIcon: Icon(Icons.warning_amber_rounded),
                          label: 'Ocorrências',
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
  }

  Widget _buildTripTab({
    required List<TripModel> trips,
    required TripModel? trip,
    required List<RouteModel> routes,
    required RouteModel? activeRoute,
    required int manifestCount,
  }) {
    if (trip == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Nenhuma viagem atribuída ao seu perfil neste momento.'),
        ),
      );
    }

    final guided = _nextGuidedStep(trip);
    final nextStop =
        activeRoute != null && activeRoute.stops.isNotEmpty
            ? activeRoute.stops.first
            : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (trips.length > 1) ...[
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: trips.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final t = trips[i];
                final leg = t.legType == 'afternoon' ? 'Tarde' : 'Manhã';
                return ChoiceChip(
                  selected: t.id == trip.id,
                  label: Text('${t.routeCode} · $leg'),
                  onSelected: (_) => setState(() => _selectedTripId = t.id),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${trip.routeCode} · ${trip.routeName}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                          Text(
                            '${trip.tripCode} · ${trip.legType == 'afternoon' ? 'Turno Tarde' : 'Turno Manhã'} · $manifestCount alunos',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    Chip(label: Text(trip.stateLabel)),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        _broadcastingGps ? MobusColors.ok : MobusColors.red,
                  ),
                  onPressed: () => _toggleGps(trip.id),
                  icon: Icon(_broadcastingGps
                      ? Icons.gps_fixed_rounded
                      : Icons.gps_not_fixed_rounded),
                  label: Text(_broadcastingGps
                      ? 'GPS Ativo (A Transmitir)'
                      : 'Ativar Transmissão GPS'),
                ),
                if (_lastPos != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Última posição: ${_lastPos!.latitude.toStringAsFixed(5)}, ${_lastPos!.longitude.toStringAsFixed(5)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
                if (guided != null) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: MobusColors.info,
                    ),
                    onPressed: () => _transitionTrip(trip, guided.state),
                    icon: Icon(guided.icon),
                    label: Text(guided.label),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _showDelayDialog(trip),
                      icon: const Icon(Icons.traffic_rounded, size: 18),
                      label: const Text('Atraso / Desvio'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final confirmed = await _showEmptyBusSweepDialog(trip);
                        if (confirmed != true || !mounted) return;
                        await context
                            .read<MobusFirebaseService>()
                            .verifyEmptyBusSweep(trip.id);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content:
                                Text('Vistoria anti-esquecimento registada.'),
                          ),
                        );
                      },
                      icon: Icon(
                        trip.emptyBusSweepVerified
                            ? Icons.verified_rounded
                            : Icons.search_rounded,
                        size: 18,
                      ),
                      label: Text(trip.emptyBusSweepVerified
                          ? 'Vazio ✓'
                          : 'Vistoria Vazia'),
                    ),
                    if (nextStop != null)
                      OutlinedButton.icon(
                        onPressed: () => _navigateToStop(nextStop),
                        icon: const Icon(Icons.navigation_rounded, size: 18),
                        label: const Text('Navegar'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LiveRouteMap(
          routes: routes,
          trips: trips,
          focusRouteCode: trip.routeCode,
          filterBusesToRoute: true,
          height: 240,
        ),
        if (activeRoute != null && activeRoute.stops.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Paragens da Rota',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: activeRoute.stops
                  .map(
                    (stop) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined,
                          color: MobusColors.red),
                      title: Text(stop.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('Horário: ${stop.scheduledTime}'),
                      trailing: IconButton(
                        tooltip: 'Abrir navegação',
                        icon: const Icon(Icons.directions_rounded),
                        onPressed: () => _navigateToStop(stop),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildManifestTab({
    required List<StudentModel> manifest,
    required TripModel? trip,
  }) {
    final boarded =
        manifest.where((s) => s.currentJourneyState == 'boarded').length;
    final handedOver =
        manifest.where((s) => s.currentJourneyState == 'handed_over').length;
    final absent =
        manifest.where((s) => s.currentJourneyState == 'absent').length;

    final filtered = manifest.where((s) {
      if (_manifestFilter == 'pending') {
        return s.currentJourneyState == 'expected' ||
            s.currentJourneyState == 'present' ||
            s.currentJourneyState == 'verification_failed';
      }
      if (_manifestFilter == 'boarded') {
        return s.currentJourneyState == 'boarded';
      }
      if (_manifestFilter == 'absent') {
        return s.currentJourneyState == 'absent';
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            _MiniCount(label: 'Total', count: manifest.length),
            const SizedBox(width: 8),
            _MiniCount(label: 'A bordo', count: boarded, color: MobusColors.info),
            const SizedBox(width: 8),
            _MiniCount(
                label: 'Entregues', count: handedOver, color: MobusColors.ok),
            const SizedBox(width: 8),
            _MiniCount(
                label: 'Ausentes', count: absent, color: MobusColors.warn),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ('all', 'Todos'),
            ('pending', 'Pendentes'),
            ('boarded', 'A bordo'),
            ('absent', 'Ausentes'),
          ]
              .map(
                (entry) => ChoiceChip(
                  label: Text(entry.$2),
                  selected: _manifestFilter == entry.$1,
                  onSelected: (_) =>
                      setState(() => _manifestFilter = entry.$1),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('Nenhum aluno neste filtro.'),
            ),
          )
        else
          ...filtered.map(
            (st) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                st.fullName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              Text(
                                '${st.stopName} · Enc: ${st.guardianName}',
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        Chip(
                          label: Text(
                            st.journeyStateLabel,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              _showPinDialog(st, trip, 'boarding'),
                          icon: const Icon(Icons.login_rounded, size: 16),
                          label: const Text('PIN Embarque'),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(120, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () => _showPinDialog(st, trip, 'dropoff'),
                          icon: const Icon(Icons.key_rounded, size: 16),
                          label: const Text('PIN Entrega'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              await context
                                  .read<MobusFirebaseService>()
                                  .markQuickAttendance(
                                    student: st,
                                    eventType: 'boarded',
                                    tripId: trip?.id,
                                    latitude: _lastPos?.latitude,
                                    longitude: _lastPos?.longitude,
                                  );
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content:
                                      Text('Presença de ${st.fullName} registada.'),
                                ),
                              );
                            } catch (_) {
                              await _refreshOfflineCount();
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Sem rede: presença guardada na fila offline.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: const Text('Presente'),
                        ),
                        if (st.guardianPhone.isNotEmpty) ...[
                          IconButton(
                            tooltip: 'Ligar ao encarregado',
                            icon: const Icon(Icons.phone_rounded,
                                color: MobusColors.ok),
                            onPressed: () => _callGuardian(st.guardianPhone),
                          ),
                          IconButton(
                            tooltip: 'WhatsApp',
                            icon: const Icon(Icons.chat_outlined,
                                color: MobusColors.ok),
                            onPressed: () => _whatsAppGuardian(
                                st.guardianPhone, st.fullName),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildIncidentsTab({required TripModel? trip}) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Reportar Atraso / Desvio',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Notifica automaticamente todos os encarregados da rota com motivo, nota e localização atual.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: MobusColors.warn),
                  onPressed: trip == null ? null : () => _showDelayDialog(trip),
                  icon: const Icon(Icons.traffic_rounded),
                  label: const Text('Abrir Formulário de Atraso'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Emergência SOS · Central MôBus',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Requer confirmação antes de enviar para evitar acionamentos acidentais durante a condução.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style:
                      ElevatedButton.styleFrom(backgroundColor: MobusColors.red),
                  onPressed: () => _showSosDialog(trip),
                  icon: const Icon(Icons.sos_rounded),
                  label: const Text('Acionar Alerta SOS'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacidade, Termos & Conta'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const LegalComplianceScreen(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniCount extends StatelessWidget {
  final String label;
  final int count;
  final Color? color;

  const _MiniCount({
    required this.label,
    required this.count,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
              Text(
                label,
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
