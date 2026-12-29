import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/live_route_map.dart';
import '../widgets/mobus_bottom_nav.dart';
import '../widgets/mobus_modals.dart';
import 'legal_compliance_screen.dart';

/// Full Uber/Yango-style Parent/Client experience matching `NativeMobileApp.tsx`
/// wired to live Firebase Auth & Cloud Firestore streams.
class ParentHomeScreen extends StatefulWidget {
  const ParentHomeScreen({super.key});

  @override
  State<ParentHomeScreen> createState() => _ParentHomeScreenState();
}

class _ParentHomeScreenState extends State<ParentHomeScreen> {
  int _tab = 0; // 0: Acompanhar, 1: PIN Seguro, 2: Mensalidade, 3: Alertas
  int? _selectedStudentId;
  String? _selectedRouteCodeOverride;
  bool _sheetExpanded = false;
  bool _hideProximityBanner = false;
  bool _ratingSubmitted = false;
  int _tripRating = 0;
  final Set<String> _ratingTags = {};
  InvoiceModel? _latestInvoice;

  final _aoaFormat = NumberFormat('#,##0', 'en_US');
  String _formatAoa(int amount) =>
      '${_aoaFormat.format(amount).replaceAll(',', ' ')} Kz';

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
            fromDriver: false,
            tripId: tripId,
            schoolId: schoolId,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: MobusColors.bgDark,
          content: Text('Mensagem enviada ao motorista: "$text"'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: MobusColors.red,
          content: Text('Erro ao enviar mensagem: $e'),
        ),
      );
    }
  }

  String _formatTimestamp(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d/$m · $hh:$mm';
  }

  Future<void> _showAbsenceDialog(StudentModel student) async {
    const presets = [
      'Motivo de saúde / Consulta médica',
      'Viagem familiar / Fora de Luanda',
      'Encarregado levará pessoalmente à escola',
      'Outro motivo justificado',
    ];
    String selected = presets.first;
    final customCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              const Icon(Icons.event_busy_rounded, color: MobusColors.red),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reportar Ausência',
                  style: MobusTheme.display(
                      size: 17, color: MobusColors.paperInk),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Ao reportar a falta com antecedência, o autocarro não fará a paragem de ${student.stopName}, poupando tempo para os restantes alunos.',
                  style:
                      const TextStyle(fontSize: 12, color: Color(0xFF52525B)),
                ),
                const SizedBox(height: 12),
                ...presets.map((reason) {
                  final active = selected == reason;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setDialog(() => selected = reason),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: active ? const Color(0xFFFEF2F2) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active ? MobusColors.red : MobusColors.line,
                          ),
                        ),
                        child: Text(
                          reason,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                active ? FontWeight.w800 : FontWeight.w500,
                            color: MobusColors.paperInk,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                if (selected == 'Outro motivo justificado')
                  TextField(
                    controller: customCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Descreva o motivo',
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
                backgroundColor: MobusColors.bgDark,
                minimumSize: const Size(150, 44),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar Ausência'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final finalReason = selected == 'Outro motivo justificado' &&
              customCtrl.text.trim().isNotEmpty
          ? customCtrl.text.trim()
          : selected;
      await context
          .read<MobusFirebaseService>()
          .markStudentAbsent(student.id, finalReason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ausência registada para ${student.fullName}.'),
        ),
      );
    }
    customCtrl.dispose();
  }

  Future<void> _showProfileSheet(
    MobusFirebaseService service,
    UserProfileModel profile,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: MobusColors.bgDark,
                    child: Text(
                      profile.fullName
                          .trim()
                          .split(RegExp(r'\s+'))
                          .take(2)
                          .map((w) => w.isNotEmpty ? w[0] : '')
                          .join(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.fullName,
                          style: MobusTheme.display(
                              size: 16, color: MobusColors.paperInk),
                        ),
                        Text(
                          '${profile.roleLabel} · ${profile.email}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF71717A),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined,
                    color: MobusColors.red),
                title: const Text('Privacidade & Proteção de Dados',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const LegalComplianceScreen(initialTabIndex: 0),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.gavel_outlined),
                title: const Text('Termos de Utilização',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const LegalComplianceScreen(initialTabIndex: 1),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: MobusColors.red),
                title: const Text('Solicitar Eliminação de Conta',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: MobusColors.red)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const LegalComplianceScreen(initialTabIndex: 2),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _computeJourneyStep(StudentModel? student, TripModel? trip) {
    if (student != null && student.currentJourneyState == 'handed_over') {
      return 4;
    }
    if (trip != null &&
        (trip.state == 'completed' || trip.state == 'at_school')) {
      return 4;
    }
    if (student != null &&
        (student.currentJourneyState == 'boarded' ||
            student.currentJourneyState == 'in_transit')) {
      return 3;
    }
    if (trip != null &&
        (trip.state == 'in_progress' ||
            trip.state == 'at_stop' ||
            trip.state == 'boarding' ||
            trip.state == 'delayed' ||
            trip.state == 'return_in_progress')) {
      return 2;
    }
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();
    final profile = service.profile!;

    return StreamBuilder<List<StudentModel>>(
      stream: service.myStudentsStream(),
      builder: (context, studentSnap) {
        final students = studentSnap.data ?? const [];
        final activeStudent = students.isEmpty
            ? null
            : students.firstWhere(
                (s) => s.id == _selectedStudentId,
                orElse: () => students.first,
              );

        return StreamBuilder<List<RouteModel>>(
          stream: service.routesStream(),
          builder: (context, routeSnap) {
            final routes = routeSnap.data ?? const [];
            final focusRouteCode = _selectedRouteCodeOverride ??
                activeStudent?.routeCode ??
                (routes.isNotEmpty ? routes.first.code : 'ROTA-A');

            return StreamBuilder<List<TripModel>>(
              stream: service.tripsStream(),
              builder: (context, tripSnap) {
                final trips = tripSnap.data ?? const [];
                final matchingTrips = trips
                    .where((t) =>
                        t.routeCode.trim().toUpperCase() ==
                        focusRouteCode.trim().toUpperCase())
                    .toList();
                final activeTrip = matchingTrips.isEmpty
                    ? null
                    : matchingTrips.firstWhere(
                        (t) => t.isActiveTrip,
                        orElse: () => matchingTrips.first,
                      );

                return StreamBuilder<List<DriverModel>>(
                  stream: service.driversStream(),
                  builder: (context, driverSnap) {
                    final drivers = driverSnap.data ?? const [];
                    final activeDriver = (activeTrip?.driverId != null)
                        ? drivers
                            .where((d) => d.id == activeTrip!.driverId)
                            .firstOrNull
                        : drivers.firstOrNull;

                    return StreamBuilder<List<VehicleModel>>(
                      stream: service.vehiclesStream(),
                      builder: (context, vehicleSnap) {
                        final vehicles = vehicleSnap.data ?? const [];
                        final activeVehicle = (activeTrip?.vehicleId != null)
                            ? vehicles
                                .where((v) => v.id == activeTrip!.vehicleId)
                                .firstOrNull
                            : vehicles
                                .where((v) =>
                                    (v.routeCode ?? '').toUpperCase() ==
                                    focusRouteCode.toUpperCase())
                                .firstOrNull;

                        return StreamBuilder<PricingConfigModel>(
                          stream: service.pricingStream(),
                          builder: (context, priceSnap) {
                            final pricing =
                                priceSnap.data ?? const PricingConfigModel();

                            return StreamBuilder<List<InvoiceModel>>(
                              stream: service.invoicesStream(ownOnly: true),
                              builder: (context, invSnap) {
                                final invoices = invSnap.data ?? const [];

                                return StreamBuilder<List<NotificationModel>>(
                                  stream: service.notificationsStream(),
                                  builder: (context, notifSnap) {
                                    final notifications =
                                        notifSnap.data ?? const [];
                                    final unreadCount = notifications
                                        .where((n) => n.isUnread)
                                        .length;

                                    final activeRoute = routes
                                        .where((r) =>
                                            r.code.trim().toUpperCase() ==
                                            focusRouteCode.trim().toUpperCase())
                                        .firstOrNull;
                                    final studentStop = activeStudent != null &&
                                            activeRoute != null
                                        ? activeRoute
                                            .findStop(activeStudent.stopName)
                                        : null;
                                    final distanceM = activeTrip != null &&
                                            studentStop != null
                                        ? activeTrip
                                            .distanceMetersTo(studentStop.point)
                                        : null;
                                    final etaMin = activeTrip != null &&
                                            studentStop != null
                                        ? activeTrip
                                            .etaMinutesTo(studentStop.point)
                                        : null;

                                    final pages = [
                                      _buildTrackMapTab(
                                        service: service,
                                        profile: profile,
                                        students: students,
                                        activeStudent: activeStudent,
                                        routes: routes,
                                        focusRouteCode: focusRouteCode,
                                        trips: trips,
                                        activeTrip: activeTrip,
                                        activeDriver: activeDriver,
                                        activeVehicle: activeVehicle,
                                        distanceM: distanceM,
                                        etaMin: etaMin,
                                      ),
                                      _buildPinTab(
                                        service: service,
                                        students: students,
                                        activeStudent: activeStudent,
                                        activeDriver: activeDriver,
                                      ),
                                      _buildBillingTab(
                                        service: service,
                                        activeStudent: activeStudent,
                                        pricing: pricing,
                                        invoices: invoices,
                                      ),
                                      _buildAlertsTab(
                                        service: service,
                                        notifications: notifications,
                                        unreadCount: unreadCount,
                                      ),
                                    ];

                                    return Column(
                                      children: [
                                        Expanded(child: pages[_tab]),
                                        MobusBottomNav(
                                          currentIndex: _tab,
                                          onTap: (i) {
                                            if (i == 4) {
                                              showMobusSosSheet(
                                                context: context,
                                                service: service,
                                                darkMode: false,
                                                routeCode: focusRouteCode,
                                                tripId: activeTrip?.id,
                                                roleLabel:
                                                    'Encarregado (${profile.fullName})',
                                              );
                                              return;
                                            }
                                            setState(() => _tab = i);
                                          },
                                          items: [
                                            const MobusNavItem(
                                              icon: Icons.map_outlined,
                                              activeIcon: Icons.map_rounded,
                                              label: 'Acompanhar',
                                            ),
                                            const MobusNavItem(
                                              icon: Icons.shield_outlined,
                                              activeIcon: Icons.shield_rounded,
                                              label: 'PIN Seguro',
                                            ),
                                            const MobusNavItem(
                                              icon: Icons.credit_card_outlined,
                                              activeIcon:
                                                  Icons.credit_card_rounded,
                                              label: 'Mensalidade',
                                            ),
                                            MobusNavItem(
                                              icon:
                                                  Icons.notifications_outlined,
                                              activeIcon:
                                                  Icons.notifications_rounded,
                                              label: 'Alertas',
                                              badgeCount: unreadCount,
                                            ),
                                            const MobusNavItem(
                                              icon: Icons.sos_rounded,
                                              activeIcon: Icons.sos_rounded,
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
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  // ==================== TAB 0: FULL-SCREEN MAP + UBER/YANGO SHEET ====================
  Widget _buildTrackMapTab({
    required MobusFirebaseService service,
    required UserProfileModel profile,
    required List<StudentModel> students,
    required StudentModel? activeStudent,
    required List<RouteModel> routes,
    required String focusRouteCode,
    required List<TripModel> trips,
    required TripModel? activeTrip,
    required DriverModel? activeDriver,
    required VehicleModel? activeVehicle,
    required double? distanceM,
    required int? etaMin,
  }) {
    final studentName = activeStudent?.fullName ?? 'Educando MôBus';
    final stopName = activeStudent?.stopName ?? 'Paragem Principal';
    final pin = activeStudent?.handoverPin ?? '----';
    final driverName = activeDriver?.fullName ?? 'Motorista MôBus';
    final driverPhone = activeDriver?.phone ?? '';
    final busLabel = activeVehicle != null
        ? 'Autocarro #${activeVehicle.fleetNumber} · ${activeVehicle.plate}'
        : 'Rota $focusRouteCode';
    final isGpsLive = activeTrip?.isGpsLive == true;
    final isDelayed = activeTrip?.isDelayed == true;
    final isNear = distanceM != null && distanceM <= 500 && isGpsLive;
    final isAbsent = activeStudent?.currentJourneyState == 'absent';
    final isHandedOver = activeStudent?.currentJourneyState == 'handed_over';
    final isBoarded = activeStudent?.currentJourneyState == 'boarded' ||
        activeStudent?.currentJourneyState == 'in_transit';
    final journeyStep = _computeJourneyStep(activeStudent, activeTrip);

    final statusHeadline = isAbsent
        ? 'Ausência justificada'
        : isHandedOver
            ? 'Entregue em segurança'
            : !isGpsLive
                ? 'Localização indisponível'
                : (activeTrip?.state == 'completed' ||
                        activeTrip?.state == 'at_school')
                    ? 'Chegou à escola'
                    : isBoarded
                        ? 'A bordo do autocarro'
                        : etaMin != null
                            ? 'Chega em $etaMin min'
                            : 'Em rota';

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxSheetHeight =
            constraints.maxHeight * (_sheetExpanded ? 0.78 : 0.48);

        return Stack(
          fit: StackFit.expand,
          children: [
            // Full-Screen Live Map edge-to-edge
            LiveRouteMap(
              routes: routes,
              trips: trips,
              focusRouteCode: focusRouteCode,
              highlightStopName: activeStudent?.stopName,
              filterBusesToRoute: true,
              fullScreen: true,
              recenterBottomOffset: maxSheetHeight + 12,
            ),

            // Floating Top Bar: Route Corridor Pills + Kid Switcher + Banners
            Positioned(
              top: 10,
              left: 10,
              right: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: routes.map((r) {
                              final active = r.code.toUpperCase() ==
                                  focusRouteCode.toUpperCase();
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => setState(() {
                                    _selectedRouteCodeOverride = r.code;
                                    _hideProximityBanner = false;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? MobusColors.bgDark
                                          : Colors.white.withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: active
                                            ? Colors.white.withValues(alpha: 0.2)
                                            : MobusColors.line,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black12,
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      r.code,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: active
                                            ? Colors.white
                                            : MobusColors.paperInk,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      if (students.length > 1)
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: MobusColors.line),
                            boxShadow: const [
                              BoxShadow(color: Colors.black12, blurRadius: 6),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: students.take(2).map((s) {
                              final active = s.id == activeStudent?.id;
                              return InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => setState(() {
                                  _selectedStudentId = s.id;
                                  _selectedRouteCodeOverride = null;
                                  _hideProximityBanner = false;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? MobusColors.red
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    s.fullName.split(' ').first,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: active
                                          ? Colors.white
                                          : const Color(0xFF52525B),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  if (!isGpsLive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: MobusColors.bgDark.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.wifi_off_rounded,
                              color: Colors.amberAccent, size: 15),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'LOCALIZAÇÃO INDISPONÍVEL',
                                  style: TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                                Text(
                                  activeTrip?.lastLocationAt != null
                                      ? 'Última atualização: ${_formatTimestamp(activeTrip!.lastLocationAt!)}'
                                      : 'Aguardando início da transmissão GPS pelo motorista.',
                                  style: const TextStyle(
                                    color: Color(0xFFD4D4D8),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (isNear && !_hideProximityBanner) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: MobusColors.bgDark.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: MobusColors.red.withValues(alpha: 0.65),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_active_rounded,
                              color: MobusColors.red, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'A ${distanceM.round()}m da paragem · chega em ~${etaMin ?? 1} min',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () =>
                                setState(() => _hideProximityBanner = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                'OK',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (isDelayed) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF451A03).withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.amberAccent.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              color: Colors.amberAccent, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Atraso: ${activeTrip?.delayReason ?? "trânsito na rota"}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  StreamBuilder<List<RoadHazardModel>>(
                    stream: service.roadHazardsStream(focusRouteCode),
                    builder: (context, hazSnap) {
                      final hazards = hazSnap.data ?? const [];
                      if (hazards.isEmpty) return const SizedBox.shrink();
                      final h = hazards.first;
                      return Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: MobusColors.red.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.traffic_rounded,
                                color: Colors.white, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Alerta na via (${h.routeCode}): ${h.label}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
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

            // Floating Partilhar Pill above sheet
            Positioned(
              right: 58,
              bottom: maxSheetHeight + 12,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => showMobusShareTripSheet(
                  context: context,
                  studentName: studentName,
                  routeCode: focusRouteCode,
                  busLabel: busLabel,
                  driverName: driverName,
                  stopName: stopName,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: MobusColors.line),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 10,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.share_rounded,
                          size: 13, color: MobusColors.red),
                      SizedBox(width: 5),
                      Text(
                        'Partilhar',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: MobusColors.paperInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Expandable Uber/Yango White Bottom Sheet
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                height: maxSheetHeight,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(26)),
                  border: const Border(
                    top: BorderSide(color: MobusColors.line),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 28,
                      offset: const Offset(0, -10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Drag handle
                    InkWell(
                      onTap: () =>
                          setState(() => _sheetExpanded = !_sheetExpanded),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: const Color(0xFFD4D4D8),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _sheetExpanded
                                  ? 'TOQUE PARA RECOLHER'
                                  : 'TOQUE PARA EXPANDIR',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: Color(0xFFA1A1AA),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Scrollable content inside bottom sheet
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Pinned peek summary + compact emerald PIN Seguro badge
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: isGpsLive
                                                  ? MobusColors.ok
                                                  : const Color(0xFFA1A1AA),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              '$studentName · $focusRouteCode',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF71717A),
                                                letterSpacing: 0.4,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        statusHeadline,
                                        style: MobusTheme.display(
                                          size: 19,
                                          weight: FontWeight.w900,
                                          color: MobusColors.paperInk,
                                          height: 1.1,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Paragem: $stopName',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF52525B),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => setState(() => _tab = 1),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFECFDF5),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFFA7F3D0),
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        const Text(
                                          'PIN SEGURO',
                                          style: TextStyle(
                                            fontSize: 8,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.6,
                                            color: Color(0xFF047857),
                                          ),
                                        ),
                                        Text(
                                          pin,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF065F46),
                                            letterSpacing: 1.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // 4-Stage Uber Journey Timeline
                            Row(
                              children: const [
                                (1, 'Partida'),
                                (2, 'A caminho'),
                                (3, 'A bordo'),
                                (4, 'Escola'),
                              ].map((st) {
                                final active = journeyStep >= st.$1;
                                final current = journeyStep == st.$1;
                                return Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 2),
                                    child: Column(
                                      children: [
                                        Container(
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: active
                                                ? (journeyStep == 4
                                                    ? MobusColors.ok
                                                    : current
                                                        ? MobusColors.red
                                                        : MobusColors.paperInk)
                                                : const Color(0xFFE4E4E7),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          st.$2,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: active
                                                ? MobusColors.paperInk
                                                : const Color(0xFFA1A1AA),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),

                            // Driver Safety Strip
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAFAFA),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: MobusColors.line),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: MobusColors.bgDark,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Text(
                                      driverName
                                          .trim()
                                          .split(RegExp(r'\s+'))
                                          .take(2)
                                          .map((w) => w.isNotEmpty ? w[0] : '')
                                          .join(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          driverName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: MobusColors.paperInk,
                                          ),
                                        ),
                                        Text(
                                          busLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Color(0xFF71717A),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _circleIconBtn(
                                    icon: Icons.share_rounded,
                                    bg: const Color(0xFFE4E4E7),
                                    fg: MobusColors.paperInk,
                                    onTap: () => showMobusShareTripSheet(
                                      context: context,
                                      studentName: studentName,
                                      routeCode: focusRouteCode,
                                      busLabel: busLabel,
                                      driverName: driverName,
                                      stopName: stopName,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  StreamBuilder<List<RouteMessageModel>>(
                                    stream: service
                                        .routeMessagesStream(focusRouteCode),
                                    builder: (context, msgSnap) {
                                      final liveMsgs = (msgSnap.data ?? const [])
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
                                      return _circleIconBtn(
                                        icon: Icons.chat_bubble_outline_rounded,
                                        bg: const Color(0xFFE4E4E7),
                                        fg: MobusColors.paperInk,
                                        onTap: () => showMobusWalkieTalkieSheet(
                                          context: context,
                                          darkMode: false,
                                          isDriver: false,
                                          partnerLabel:
                                              'Canal com $driverName (Motorista)',
                                          messages: liveMsgs,
                                          onSend: (msg) => _sendQuickMessage(
                                            focusRouteCode,
                                            msg,
                                            tripId: activeTrip?.id,
                                            schoolId: activeStudent?.schoolId,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  _circleIconBtn(
                                    icon: Icons.phone_rounded,
                                    bg: MobusColors.ok,
                                    fg: Colors.white,
                                    onTap: () async {
                                      if (driverPhone.isEmpty) return;
                                      await launchUrl(
                                        Uri.parse('tel:$driverPhone'),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Post-trip Rating card
                            if (isHandedOver ||
                                activeTrip?.state == 'completed') ...[
                              Container(
                                padding: const EdgeInsets.all(14),
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: MobusColors.bgDark,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'AVALIAÇÃO DA VIAGEM',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.8,
                                        color: MobusColors.red,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _ratingSubmitted
                                          ? 'Obrigado pelo seu feedback!'
                                          : 'Como foi a viagem com $driverName?',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (!_ratingSubmitted) ...[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: List.generate(5, (i) {
                                          final star = i + 1;
                                          return IconButton(
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 34,
                                              minHeight: 34,
                                            ),
                                            onPressed: () => setState(
                                                () => _tripRating = star),
                                            icon: Icon(
                                              Icons.star_rounded,
                                              color: star <= _tripRating
                                                  ? Colors.amber
                                                  : const Color(0xFF52525B),
                                            ),
                                          );
                                        }),
                                      ),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: const [
                                          'Pontual',
                                          'Condução Suave',
                                          'Simpatia',
                                          'PIN Ágil',
                                        ].map((tag) {
                                          final picked =
                                              _ratingTags.contains(tag);
                                          return ChoiceChip(
                                            label: Text(tag),
                                            selected: picked,
                                            selectedColor: MobusColors.red,
                                            backgroundColor: Colors.white
                                                .withValues(alpha: 0.1),
                                            labelStyle: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                            ),
                                            onSelected: (v) => setState(() {
                                              if (v) {
                                                _ratingTags.add(tag);
                                              } else {
                                                _ratingTags.remove(tag);
                                              }
                                            }),
                                          );
                                        }).toList(),
                                      ),
                                      const SizedBox(height: 10),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: MobusColors.paperInk,
                                          minimumSize:
                                              const Size.fromHeight(40),
                                        ),
                                        onPressed: _tripRating == 0
                                            ? null
                                            : () {
                                                setState(() =>
                                                    _ratingSubmitted = true);
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'Avaliação $_tripRating/5 registada!',
                                                    ),
                                                  ),
                                                );
                                              },
                                        child: const Text('Enviar Avaliação'),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],

                            // Active absence undo strip
                            if (isAbsent && activeStudent != null) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color:
                                        MobusColors.red.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.event_busy_rounded,
                                        color: MobusColors.red, size: 16),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        'Aluno marcado como ausente hoje',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: MobusColors.red,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => service
                                          .clearStudentAbsence(activeStudent.id),
                                      child: const Text(
                                        'Desfazer',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          color: MobusColors.red,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],

                            // Quick Walkie-Talkie 1-tap bar (Live Firestore)
                            StreamBuilder<List<RouteMessageModel>>(
                              stream:
                                  service.routeMessagesStream(focusRouteCode),
                              builder: (context, msgSnap) {
                                final liveMsgs = (msgSnap.data ?? const [])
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
                                    color: const Color(0xFFFAFAFA),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: MobusColors.line),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.radio_rounded,
                                              size: 13, color: MobusColors.red),
                                          const SizedBox(width: 5),
                                          const Expanded(
                                            child: Text(
                                              'WALKIE-TALKIE RÁPIDO PARA O MOTORISTA',
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 0.6,
                                                color: Color(0xFF71717A),
                                              ),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () =>
                                                showMobusWalkieTalkieSheet(
                                              context: context,
                                              darkMode: false,
                                              isDriver: false,
                                              partnerLabel:
                                                  'Canal com $driverName (Motorista)',
                                              messages: liveMsgs,
                                              onSend: (msg) =>
                                                  _sendQuickMessage(
                                                focusRouteCode,
                                                msg,
                                                tripId: activeTrip?.id,
                                                schoolId:
                                                    activeStudent?.schoolId,
                                              ),
                                            ),
                                            child: Text(
                                              'Histórico (${liveMsgs.length})',
                                              style: const TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: MobusColors.red,
                                                decoration:
                                                    TextDecoration.underline,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: const [
                                          'Já estamos na paragem à espera.',
                                          'A descer do prédio agora.',
                                          'Recebemos a criança, obrigado!',
                                        ]
                                            .map(
                                              (msg) => ActionChip(
                                                backgroundColor: Colors.white,
                                                side: const BorderSide(
                                                    color: MobusColors.line),
                                                labelStyle: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: MobusColors.paperInk,
                                                ),
                                                label: Text(msg),
                                                onPressed: () =>
                                                    _sendQuickMessage(
                                                  focusRouteCode,
                                                  msg,
                                                  tripId: activeTrip?.id,
                                                  schoolId:
                                                      activeStudent?.schoolId,
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            // 2-Column Action Buttons: Reportar Ausência + Mensalidade (MCX)
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: activeStudent == null
                                        ? null
                                        : () =>
                                            _showAbsenceDialog(activeStudent),
                                    icon: const Icon(Icons.event_busy_rounded,
                                        size: 15, color: MobusColors.red),
                                    label: const Text(
                                      'Reportar Ausência',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: MobusColors.bgDark,
                                      minimumSize: const Size.fromHeight(44),
                                    ),
                                    onPressed: () => setState(() => _tab = 2),
                                    icon: const Icon(Icons.credit_card_rounded,
                                        size: 15),
                                    label: const Text(
                                      'Mensalidade (MCX)',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: TextButton.icon(
                                onPressed: () =>
                                    _showProfileSheet(service, profile),
                                icon: const Icon(Icons.person_outline_rounded,
                                    size: 15, color: Color(0xFF71717A)),
                                label: const Text(
                                  'Perfil, Privacidade & Conta',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF71717A),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ==================== TAB 1: SEGURANÇA & PIN SEGURO ====================
  Widget _buildPinTab({
    required MobusFirebaseService service,
    required List<StudentModel> students,
    required StudentModel? activeStudent,
    required DriverModel? activeDriver,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Segurança & Crianças',
          style: MobusTheme.display(size: 20, color: MobusColors.paperInk),
        ),
        const SizedBox(height: 14),
        if (activeStudent == null)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Nenhum educando vinculado à sua conta ainda. Contacte a secretaria da escola ou a Administração MôBus.',
              ),
            ),
          )
        else ...[
          if (students.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: students.map((s) {
                    final sel = s.id == activeStudent.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(s.fullName),
                        selected: sel,
                        selectedColor: MobusColors.red,
                        labelStyle: TextStyle(
                          color: sel ? Colors.white : MobusColors.paperInk,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedStudentId = s.id),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: MobusColors.red.withValues(alpha: 0.30),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.person_rounded,
                                  size: 13, color: MobusColors.red),
                              SizedBox(width: 4),
                              Text(
                                'EDUCANDO ATIVO',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8,
                                  color: MobusColors.red,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            activeStudent.fullName,
                            style: MobusTheme.display(
                                size: 18, color: MobusColors.paperInk),
                          ),
                          Text(
                            '${activeStudent.schoolName} · ${activeStudent.routeCode}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF52525B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: MobusColors.line),
                      ),
                      child: Text(
                        activeStudent.stopName,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: MobusColors.line),
                  ),
                  child: Column(
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.key_rounded,
                              size: 15, color: MobusColors.ok),
                          SizedBox(width: 6),
                          Text(
                            'CÓDIGO DE ENTREGA SEGURA',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: Color(0xFF71717A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        activeStudent.handoverPin ?? '----',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 10,
                          color: MobusColors.paperInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'O motorista só pode entregar a criança na paragem após introduzir este código de 4 dígitos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF71717A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: activeStudent.handoverPin ?? '',
                            ),
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('PIN copiado!')),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 14),
                        label: const Text('Copiar PIN'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MobusColors.bgDark,
                          minimumSize: const Size.fromHeight(44),
                        ),
                        onPressed: () async {
                          await service.rotateStudentPin(activeStudent.id);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Novo PIN de recolha gerado com sucesso!'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Gerar Novo PIN',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MobusColors.line,
                          foregroundColor: MobusColors.paperInk,
                          minimumSize: const Size.fromHeight(44),
                        ),
                        onPressed: () => _showAbsenceDialog(activeStudent),
                        icon: const Icon(Icons.event_busy_rounded, size: 16),
                        label: Text(
                          activeStudent.currentJourneyState == 'absent'
                              ? 'Editar Ausência'
                              : 'Marcar Falta',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.verified_user_rounded,
                        color: MobusColors.ok, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Protocolo de Segurança em Luanda',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Para garantir a máxima proteção do seu educando, o motorista${activeDriver != null ? ' (${activeDriver.fullName})' : ''} não fará a entrega sem a validação prévia do PIN ou autorização expressa pelo encarregado de educação.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF71717A),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==================== TAB 2: MENSALIDADE & MULTICAIXA EXPRESS ====================
  Widget _buildBillingTab({
    required MobusFirebaseService service,
    required StudentModel? activeStudent,
    required PricingConfigModel pricing,
    required List<InvoiceModel> invoices,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Mensalidade & Multicaixa Express',
          style: MobusTheme.display(size: 19, color: MobusColors.paperInk),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: MobusColors.bgDark,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: MobusColors.surfaceDark),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MÊS CORRENTE',
                        style: TextStyle(
                          color: MobusColors.dim,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatAoa(pricing.studentMonthlyFeeAoa),
                        style: MobusTheme.display(
                          size: 28,
                          weight: FontWeight.w900,
                          color: MobusColors.red,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEA580C),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'MCX',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(color: Color(0xFF27272A)),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: activeStudent == null
                    ? null
                    : () async {
                        final inv = await service.createPaymentIntent(
                          student: activeStudent,
                        );
                        if (!mounted) return;
                        if (inv != null) {
                          setState(() => _latestInvoice = inv);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Referência Multicaixa Express gerada!',
                              ),
                            ),
                          );
                        }
                      },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFEA580C), Color(0xFFD97706)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.smartphone_rounded,
                          color: Colors.white, size: 17),
                      SizedBox(width: 8),
                      Text(
                        'Pagar com Multicaixa Express',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Entidade ${pricing.multicaixaEntityCode} · IVA ${pricing.ivaPercent}% incluído na fatura.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: MobusColors.dim, fontSize: 10),
              ),
            ],
          ),
        ),
        if (_latestInvoice != null &&
            _latestInvoice!.paymentReferencePin != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFCD34D)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Referência Gerada · ${_latestInvoice!.invoiceNumber}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  'Entidade: ${_latestInvoice!.paymentEntity ?? pricing.multicaixaEntityCode}   ·   Ref: ${_latestInvoice!.paymentReferencePin}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        const Text(
          'HISTÓRICO DE MENSALIDADES',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: Color(0xFF71717A),
          ),
        ),
        const SizedBox(height: 8),
        if (invoices.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Ainda não existem faturas registadas para a sua conta de encarregado.',
                style: TextStyle(fontSize: 12, color: Color(0xFF71717A)),
              ),
            ),
          )
        else
          ...invoices.map(
            (inv) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${inv.invoiceNumber} · ${inv.studentName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              !inv.isConfirmed &&
                                      inv.paymentReferencePin != null
                                  ? 'Ent. ${inv.paymentEntity ?? pricing.multicaixaEntityCode} · Ref. ${inv.paymentReferencePin}'
                                  : _formatTimestamp(inv.createdAt),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                color: Color(0xFF71717A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _formatAoa(inv.amountAoa),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            inv.isConfirmed ? 'Pago ✓' : 'Pendente',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: inv.isConfirmed
                                  ? MobusColors.ok
                                  : MobusColors.warn,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ==================== TAB 3: NOTIFICAÇÕES DA ROTA ====================
  Widget _buildAlertsTab({
    required MobusFirebaseService service,
    required List<NotificationModel> notifications,
    required int unreadCount,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Notificações da Rota',
              style: MobusTheme.display(size: 19, color: MobusColors.paperInk),
            ),
            if (unreadCount > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: MobusColors.red.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: MobusColors.red.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  '$unreadCount por ler',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: MobusColors.red,
                  ),
                ),
              ),
          ],
        ),
        if (unreadCount > 0) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => service.markAllNotificationsRead(notifications),
              child: const Text('Marcar todas como lidas',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ),
        ] else
          const SizedBox(height: 12),
        if (notifications.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Ainda não existem notificações registadas para os seus educandos.',
                style: TextStyle(fontSize: 12, color: Color(0xFF71717A)),
              ),
            ),
          )
        else
          ...notifications.map((n) {
            final isAlert = n.type == 'sos' || n.type == 'delay';
            final isOk = n.type == 'boarded' || n.type == 'handed_over';
            final bg = isAlert
                ? const Color(0xFFFEF2F2)
                : isOk
                    ? const Color(0xFFECFDF5)
                    : Colors.white;
            final border = isAlert
                ? MobusColors.red.withValues(alpha: 0.3)
                : isOk
                    ? MobusColors.ok.withValues(alpha: 0.3)
                    : MobusColors.line;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: n.isUnread
                    ? () => service.markNotificationRead(n.id)
                    : null,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              if (n.isUnread)
                                Container(
                                  width: 7,
                                  height: 7,
                                  margin: const EdgeInsets.only(right: 6),
                                  decoration: const BoxDecoration(
                                    color: MobusColors.red,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              Text(
                                n.typeLabel.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                  color: Color(0xFF71717A),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            _formatTimestamp(n.createdAt),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: Color(0xFF71717A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        n.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: MobusColors.paperInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        n.body,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF52525B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _circleIconBtn({
    required IconData icon,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: 16, color: fg),
      ),
    );
  }
}
