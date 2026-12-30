import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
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

/// Parent/Client experience synced with the approved web & simulator design:
/// - Home tab opens on "Os Meus Educandos" (per-child cards with photo upload,
///   3-node timeline, Driver + Red Call, Bus + Green Rastrear).
/// - Pressing "Rastrear" opens the full-bleed live route map with rotating
///   top-down yellow school bus, solid faded-red passed / bright-red upcoming
///   path, top dark-green translucent ETA banner, 4 right-side floating buttons,
///   overlapping circular child photo card, and the simulator-inspired quick
///   summary under "•••" (no Mensalidade shortcut inside Rastrear).
class ParentHomeScreen extends StatefulWidget {
  const ParentHomeScreen({super.key});

  @override
  State<ParentHomeScreen> createState() => _ParentHomeScreenState();
}

class _ParentHomeScreenState extends State<ParentHomeScreen> {
  int _tab = 0; // 0: Educandos, 1: PIN Seguro, 2: Mensalidade, 3: Alertas
  int? _selectedStudentId;
  bool _trackingView = false;
  bool _sheetExpanded = false;
  bool _hideProximityBanner = false;
  bool _ratingSubmitted = false;
  int _tripRating = 0;
  int _recenterSignal = 0;
  int? _uploadingStudentId;
  final Set<String> _ratingTags = {};
  final ImagePicker _imagePicker = ImagePicker();
  InvoiceModel? _latestInvoice;

  final _aoaFormat = NumberFormat('#,##0', 'en_US');
  String _formatAoa(int amount) =>
      '${_aoaFormat.format(amount).replaceAll(',', ' ')} Kz';

  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'MB';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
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

  String? _formatTimeShort(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return null;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Widget _buildPhotoOrInitials({
    required String? photoUrl,
    required String fallbackName,
    required Color bgColor,
    required Color textColor,
    double fontSize = 14,
    IconData? fallbackIcon,
  }) {
    final raw = (photoUrl ?? '').trim();
    if (raw.startsWith('data:image/')) {
      final commaIdx = raw.indexOf(',');
      if (commaIdx != -1 && commaIdx + 1 < raw.length) {
        try {
          final bytes = base64Decode(raw.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _fallbackAvatarContent(
              fallbackName: fallbackName,
              bgColor: bgColor,
              textColor: textColor,
              fontSize: fontSize,
              fallbackIcon: fallbackIcon,
            ),
          );
        } catch (_) {
          // Fall through to initials/icon
        }
      }
    } else if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return Image.network(
        raw,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallbackAvatarContent(
          fallbackName: fallbackName,
          bgColor: bgColor,
          textColor: textColor,
          fontSize: fontSize,
          fallbackIcon: fallbackIcon,
        ),
      );
    }

    return _fallbackAvatarContent(
      fallbackName: fallbackName,
      bgColor: bgColor,
      textColor: textColor,
      fontSize: fontSize,
      fallbackIcon: fallbackIcon,
    );
  }

  Widget _fallbackAvatarContent({
    required String fallbackName,
    required Color bgColor,
    required Color textColor,
    required double fontSize,
    IconData? fallbackIcon,
  }) {
    return Container(
      color: bgColor,
      alignment: Alignment.center,
      child: fallbackIcon != null
          ? Icon(fallbackIcon, color: textColor, size: fontSize + 6)
          : Text(
              _initials(fallbackName),
              style: TextStyle(
                color: textColor,
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
              ),
            ),
    );
  }

  Future<void> _pickAndUploadStudentPhoto(
    MobusFirebaseService service,
    StudentModel student,
  ) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 160,
        maxHeight: 160,
        imageQuality: 62,
      );
      if (picked == null) return;
      if (!mounted) return;
      setState(() => _uploadingStudentId = student.id);

      Uint8List bytes = await picked.readAsBytes();
      String dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';

      // Safety fallback if the chosen file remained above the 40,000-char rule limit
      if (dataUrl.length > 39500) {
        final smaller = await _imagePicker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 120,
          maxHeight: 120,
          imageQuality: 40,
        );
        if (smaller != null) {
          bytes = await smaller.readAsBytes();
          dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        }
      }

      if (dataUrl.length > 39500) {
        throw ArgumentError(
          'A fotografia selecionada é demasiado pesada. Escolha outra imagem.',
        );
      }

      await service.updateStudentPhoto(student.id, dataUrl);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: MobusColors.bgDark,
          content: Text('Fotografia de ${student.fullName} atualizada!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: MobusColors.red,
          content: Text('Não foi possível atualizar a foto: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _uploadingStudentId = null);
      }
    }
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'\s+'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri.parse('tel:$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Contacto do motorista: $phone')),
      );
    }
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
                          color:
                              active ? const Color(0xFFFEF2F2) : Colors.white,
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
                      _initials(profile.fullName),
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
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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

  TripModel? _tripForRoute(List<TripModel> trips, String routeCode) {
    final target = routeCode.trim().toUpperCase();
    final matching = trips
        .where((t) => t.routeCode.trim().toUpperCase() == target)
        .toList();
    if (matching.isEmpty) return null;
    return matching.firstWhere(
      (t) => t.isActiveTrip,
      orElse: () => matching.first,
    );
  }

  int _computeJourneyStep(StudentModel? student, TripModel? trip) {
    if (student != null &&
        (student.currentJourneyState == 'handed_over' ||
            student.currentJourneyState == 'at_destination' ||
            student.currentJourneyState == 'handover_pending')) {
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
    if (student != null && student.currentJourneyState == 'present') {
      return 2;
    }
    return 1;
  }

  double _timelineBarPct(StudentModel student, TripModel? trip) {
    switch (student.currentJourneyState) {
      case 'handed_over':
        return 1.0;
      case 'at_destination':
      case 'handover_pending':
        return 0.88;
      case 'boarded':
      case 'in_transit':
        return 0.58;
      case 'absent':
        return 0.0;
      case 'present':
        return 0.24;
      default:
        return (trip?.isGpsLive == true) ? 0.34 : 0.16;
    }
  }

  String _resolvedDriverName(StudentModel? student, TripModel? trip) {
    final fromTrip = trip?.driverName?.trim();
    if (fromTrip != null && fromTrip.isNotEmpty) return fromTrip;
    final fromStudent = student?.assignedDriverName?.trim();
    if (fromStudent != null && fromStudent.isNotEmpty) return fromStudent;
    return 'Por atribuir';
  }

  String _resolvedDriverPhone(StudentModel? student, TripModel? trip) {
    final fromTrip = trip?.driverPhone?.trim();
    if (fromTrip != null && fromTrip.isNotEmpty) return fromTrip;
    final fromStudent = student?.assignedDriverPhone?.trim();
    if (fromStudent != null && fromStudent.isNotEmpty) return fromStudent;
    return '';
  }

  String? _resolvedDriverPhoto(StudentModel? student, TripModel? trip) {
    final fromTrip = trip?.driverPhotoUrl?.trim();
    if (fromTrip != null && fromTrip.isNotEmpty) return fromTrip;
    final fromStudent = student?.assignedDriverPhotoUrl?.trim();
    if (fromStudent != null && fromStudent.isNotEmpty) return fromStudent;
    return null;
  }

  int? _resolvedFleetNumber(StudentModel? student, TripModel? trip) {
    return trip?.fleetNumber ?? student?.assignedFleetNumber;
  }

  String _resolvedVehiclePlate(StudentModel? student, TripModel? trip) {
    final fromTrip = trip?.vehiclePlate?.trim();
    if (fromTrip != null && fromTrip.isNotEmpty) return fromTrip;
    final fromStudent = student?.assignedVehiclePlate?.trim();
    if (fromStudent != null && fromStudent.isNotEmpty) return fromStudent;
    return '';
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
            final focusRouteCode = activeStudent?.routeCode ??
                (routes.isNotEmpty ? routes.first.code : 'ROTA-A');

            return StreamBuilder<List<TripModel>>(
              stream: service.tripsStream(),
              builder: (context, tripSnap) {
                final trips = tripSnap.data ?? const [];
                final activeTrip = _tripForRoute(trips, focusRouteCode);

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
                            final notifications = notifSnap.data ?? const [];
                            final unreadCount =
                                notifications.where((n) => n.isUnread).length;

                            final activeRoute = routes
                                .where((r) =>
                                    r.code.trim().toUpperCase() ==
                                    focusRouteCode.trim().toUpperCase())
                                .firstOrNull;
                            final studentStop =
                                activeStudent != null && activeRoute != null
                                    ? activeRoute
                                        .findStop(activeStudent.stopName)
                                    : null;
                            final distanceM =
                                activeTrip != null && studentStop != null
                                    ? activeTrip
                                        .distanceMetersTo(studentStop.point)
                                    : null;
                            final etaMin =
                                activeTrip != null && studentStop != null
                                    ? activeTrip.etaMinutesTo(studentStop.point)
                                    : null;

                            final Widget homePage =
                                (_trackingView && activeStudent != null)
                                    ? _buildTrackMapView(
                                        service: service,
                                        activeStudent: activeStudent,
                                        routes: routes,
                                        focusRouteCode: focusRouteCode,
                                        trips: trips,
                                        activeTrip: activeTrip,
                                        distanceM: distanceM,
                                        etaMin: etaMin,
                                      )
                                    : _buildMyChildrenHome(
                                        service: service,
                                        profile: profile,
                                        students: students,
                                        routes: routes,
                                        trips: trips,
                                      );

                            final pages = [
                              homePage,
                              _buildPinTab(
                                service: service,
                                students: students,
                                activeStudent: activeStudent,
                                activeTrip: activeTrip,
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
                                    setState(() {
                                      if (i == 0 && _tab == 0 && _trackingView) {
                                        _sheetExpanded = false;
                                        _trackingView = false;
                                      }
                                      _tab = i;
                                    });
                                  },
                                  items: [
                                    const MobusNavItem(
                                      icon: Icons.people_alt_outlined,
                                      activeIcon: Icons.people_alt_rounded,
                                      label: 'Educandos',
                                    ),
                                    const MobusNavItem(
                                      icon: Icons.shield_outlined,
                                      activeIcon: Icons.shield_rounded,
                                      label: 'PIN Seguro',
                                    ),
                                    const MobusNavItem(
                                      icon: Icons.credit_card_outlined,
                                      activeIcon: Icons.credit_card_rounded,
                                      label: 'Mensalidade',
                                    ),
                                    MobusNavItem(
                                      icon: Icons.notifications_outlined,
                                      activeIcon: Icons.notifications_rounded,
                                      label: 'Alertas',
                                      badgeCount: unreadCount,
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
  }

  // ==================== HOME: OS MEUS EDUCANDOS ====================
  Widget _buildMyChildrenHome({
    required MobusFirebaseService service,
    required UserProfileModel profile,
    required List<StudentModel> students,
    required List<RouteModel> routes,
    required List<TripModel> trips,
  }) {
    return Container(
      color: MobusColors.bgLight,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Os Meus Educandos',
                      style: MobusTheme.display(
                        size: 20,
                        weight: FontWeight.w900,
                        color: MobusColors.paperInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Acompanhe o percurso, o motorista e o autocarro em tempo real.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF71717A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: MobusColors.line),
                ),
                child: Text(
                  '${students.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: MobusColors.paperInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (students.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: MobusColors.line),
              ),
              child: const Column(
                children: [
                  Icon(Icons.school_outlined,
                      size: 38, color: Color(0xFFA1A1AA)),
                  SizedBox(height: 10),
                  Text(
                    'Nenhum educando vinculado ainda',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: MobusColors.paperInk,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Assim que a escola vincular o seu filho(a) à sua conta, ele aparecerá aqui com foto, motorista, autocarro e rastreio ao vivo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF71717A),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            )
          else
            ...students.map((kid) {
              final trip = _tripForRoute(trips, kid.routeCode);
              final route = routes
                  .where((r) =>
                      r.code.trim().toUpperCase() ==
                      kid.routeCode.trim().toUpperCase())
                  .firstOrNull;
              final isLive = trip?.isGpsLive == true;
              final startedTime = _formatTimeShort(trip?.lastLocationAt);
              final barPct = _timelineBarPct(kid, trip);
              final driverName = _resolvedDriverName(kid, trip);
              final driverPhone = _resolvedDriverPhone(kid, trip);
              final driverPhoto = _resolvedDriverPhoto(kid, trip);
              final fleetNum = _resolvedFleetNumber(kid, trip);
              final plate = _resolvedVehiclePlate(kid, trip);
              final busLabel =
                  fleetNum != null ? 'Autocarro #$fleetNum' : kid.routeCode;
              final isSelected = _selectedStudentId == kid.id;
              final isUploading = _uploadingStudentId == kid.id;
              final stopObj = route?.findStop(kid.stopName);
              final etaMin = (isLive && trip != null && stopObj != null)
                  ? trip.etaMinutesTo(stopObj.point)
                  : null;
              final etaLabel = etaMin != null
                  ? DateFormat('HH:mm').format(
                      DateTime.now().add(Duration(minutes: etaMin)),
                    )
                  : '07:15';

              final statusText = kid.currentJourneyState == 'absent'
                  ? 'Ausente hoje'
                  : kid.currentJourneyState == 'handed_over'
                      ? 'Entregue'
                      : (isLive && startedTime != null)
                          ? 'Rastreio ativo · $startedTime'
                          : kid.journeyStateLabel;
              final statusColor = isLive ||
                      kid.currentJourneyState == 'handed_over' ||
                      kid.currentJourneyState == 'boarded' ||
                      kid.currentJourneyState == 'in_transit'
                  ? MobusColors.ok
                  : kid.currentJourneyState == 'absent'
                      ? MobusColors.warn
                      : const Color(0xFF71717A);

              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected
                          ? MobusColors.red.withValues(alpha: 0.55)
                          : MobusColors.line,
                      width: isSelected ? 1.5 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Row: Child Photo + Name + Status & PIN chip
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 58,
                            height: 58,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: MobusColors.line,
                                      width: 2,
                                    ),
                                  ),
                                  child: ClipOval(
                                    child: _buildPhotoOrInitials(
                                      photoUrl: kid.photoUrl,
                                      fallbackName: kid.fullName,
                                      bgColor: const Color(0xFFFEF2F2),
                                      textColor: MobusColors.red,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: isUploading
                                        ? null
                                        : () => _pickAndUploadStudentPhoto(
                                            service, kid),
                                    child: Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: MobusColors.bgDark,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Colors.white, width: 1.8),
                                      ),
                                      child: isUploading
                                          ? const Padding(
                                              padding: EdgeInsets.all(4),
                                              child: CircularProgressIndicator(
                                                strokeWidth: 1.8,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.camera_alt_rounded,
                                              size: 11,
                                              color: Colors.white,
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  kid.fullName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MobusTheme.display(
                                    size: 15,
                                    weight: FontWeight.w900,
                                    color: MobusColors.paperInk,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${kid.schoolName} · ${kid.routeCode}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF71717A),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                statusText,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: statusColor,
                                ),
                              ),
                              const SizedBox(height: 5),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => setState(() {
                                  _selectedStudentId = kid.id;
                                  _tab = 1;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFA7F3D0),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.key_rounded,
                                        size: 11,
                                        color: MobusColors.ok,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'PIN ${kid.handoverPin ?? '••••'}',
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF065F46),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Middle 3-Node Journey Timeline (P -> Bus -> School)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAFAFA),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: MobusColors.line),
                        ),
                        child: Column(
                          children: [
                            _buildMiniJourneyBar(
                              barPct: barPct,
                              handedOver:
                                  kid.currentJourneyState == 'handed_over',
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    kid.stopName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF52525B),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  child: Text(
                                    startedTime != null
                                        ? '$startedTime → $etaLabel'
                                        : '06:30 → $etaLabel',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: MobusColors.paperInk,
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    kid.schoolName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF52525B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Bottom 2-Column Driver + Red Call | Bus + Green Rastrear
                      Row(
                        children: [
                          // Driver Card
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAFAFA),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: MobusColors.line),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 34,
                                        height: 34,
                                        child: ClipOval(
                                          child: _buildPhotoOrInitials(
                                            photoUrl: driverPhoto,
                                            fallbackName: driverName,
                                            bgColor: MobusColors.bgDark,
                                            textColor: Colors.white,
                                            fontSize: 11,
                                            fallbackIcon: driverName ==
                                                    'Por atribuir'
                                                ? Icons.person_outline_rounded
                                                : null,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'Motorista',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF71717A),
                                              ),
                                            ),
                                            Text(
                                              driverName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w900,
                                                color: MobusColors.paperInk,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                  SizedBox(
                                    height: 38,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: driverPhone.isNotEmpty
                                            ? MobusColors.red
                                            : const Color(0xFFE4E4E7),
                                        foregroundColor: driverPhone.isNotEmpty
                                            ? Colors.white
                                            : const Color(0xFF71717A),
                                        elevation: 0,
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size.fromHeight(38),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: driverPhone.isNotEmpty
                                          ? () => _callPhone(driverPhone)
                                          : null,
                                      icon: const Icon(Icons.phone_rounded,
                                          size: 14),
                                      label: Text(
                                        driverPhone.isNotEmpty
                                            ? 'Ligar'
                                            : 'Sem contacto',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          // Bus + Track Card
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAFAFA),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: MobusColors.line),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFDCFCE7),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: const Icon(
                                          Icons.directions_bus_rounded,
                                          size: 18,
                                          color: Color(0xFF15803D),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'Autocarro',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF71717A),
                                              ),
                                            ),
                                            Text(
                                              busLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w900,
                                                color: MobusColors.paperInk,
                                              ),
                                            ),
                                            if (plate.isNotEmpty)
                                              Text(
                                                plate,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 9,
                                                  color: Color(0xFF71717A),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                  SizedBox(
                                    height: 38,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: MobusColors.ok,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size.fromHeight(38),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () => setState(() {
                                        _selectedStudentId = kid.id;
                                        _hideProximityBanner = false;
                                        _sheetExpanded = false;
                                        _trackingView = true;
                                      }),
                                      icon: const Icon(Icons.navigation_rounded,
                                          size: 14),
                                      label: const Text(
                                        'Rastrear',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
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
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              onPressed: () => _showProfileSheet(service, profile),
              icon: const Icon(
                Icons.person_outline_rounded,
                size: 15,
                color: Color(0xFF71717A),
              ),
              label: const Text(
                'Perfil, Privacidade & Conta',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF71717A),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniJourneyBar({
    required double barPct,
    required bool handedOver,
  }) {
    final firstLeg = (barPct * 2).clamp(0.0, 1.0);
    final secondLeg = ((barPct - 0.5) * 2).clamp(0.0, 1.0);
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            shape: BoxShape.circle,
            border: Border.all(color: MobusColors.red, width: 2),
          ),
          child: const Text(
            'P',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: MobusColors.red,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: firstLeg,
              minHeight: 5,
              backgroundColor: const Color(0xFFE4E4E7),
              valueColor: const AlwaysStoppedAnimation(Color(0xFFFBBF24)),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: const Color(0xFFF4F4F5),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: const Color(0xFFD4D4D8)),
          ),
          child: const Icon(
            Icons.directions_bus_rounded,
            size: 13,
            color: Color(0xFF3F3F46),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: secondLeg,
              minHeight: 5,
              backgroundColor: const Color(0xFFE4E4E7),
              valueColor: const AlwaysStoppedAnimation(MobusColors.ok),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: handedOver
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFF4F4F5),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: handedOver ? MobusColors.ok : const Color(0xFFD4D4D8),
            ),
          ),
          child: Icon(
            handedOver ? Icons.check_circle_rounded : Icons.school_rounded,
            size: 13,
            color: handedOver ? MobusColors.ok : const Color(0xFF3F3F46),
          ),
        ),
      ],
    );
  }

  // ==================== FULL-BLEED RASTREAR VIEW ====================
  Widget _buildTrackMapView({
    required MobusFirebaseService service,
    required StudentModel activeStudent,
    required List<RouteModel> routes,
    required String focusRouteCode,
    required List<TripModel> trips,
    required TripModel? activeTrip,
    required double? distanceM,
    required int? etaMin,
  }) {
    final studentName = activeStudent.fullName;
    final stopName = activeStudent.stopName;
    final pin = activeStudent.handoverPin ?? '----';
    final driverName = _resolvedDriverName(activeStudent, activeTrip);
    final driverPhone = _resolvedDriverPhone(activeStudent, activeTrip);
    final driverPhoto = _resolvedDriverPhoto(activeStudent, activeTrip);
    final fleetNum = _resolvedFleetNumber(activeStudent, activeTrip);
    final plate = _resolvedVehiclePlate(activeStudent, activeTrip);
    final busLabel = fleetNum != null
        ? 'Autocarro #$fleetNum${plate.isNotEmpty ? ' · $plate' : ''}'
        : 'Rota $focusRouteCode${plate.isNotEmpty ? ' · $plate' : ''}';

    final isGpsLive = activeTrip?.isGpsLive == true;
    final isDelayed = activeTrip?.isDelayed == true;
    final isNear = distanceM != null && distanceM <= 500 && isGpsLive;
    final isAbsent = activeStudent.currentJourneyState == 'absent';
    final isHandedOver = activeStudent.currentJourneyState == 'handed_over';
    final isBoarded = activeStudent.currentJourneyState == 'boarded' ||
        activeStudent.currentJourneyState == 'in_transit';
    final journeyStep = _computeJourneyStep(activeStudent, activeTrip);
    final barPct = _timelineBarPct(activeStudent, activeTrip);
    final startedLabel = _formatTimeShort(activeTrip?.lastLocationAt) ?? '06:30';
    final arrivalLabel = etaMin != null
        ? DateFormat('HH:mm').format(
            DateTime.now().add(Duration(minutes: etaMin)),
          )
        : '07:15';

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
        final maxCard2Height =
            (constraints.maxHeight * 0.46).clamp(180.0, 380.0);

        return Stack(
          fit: StackFit.expand,
          children: [
            // Full-bleed map with rotating yellow school bus & red split path
            LiveRouteMap(
              routes: routes,
              trips: trips,
              focusRouteCode: focusRouteCode,
              highlightStopName: activeStudent.stopName,
              filterBusesToRoute: true,
              fullScreen: true,
              showRecenterButton: false,
              recenterSignal: _recenterSignal,
            ),

            // Foreground layout: Top translucent ETA banner + Alerts + Buttons + Bottom Cards
            Column(
              children: [
                // Top dark-green translucent ETA status banner
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF052E16).withValues(alpha: 0.88),
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setState(() {
                          _sheetExpanded = false;
                          _trackingView = false;
                        }),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.directions_bus_rounded,
                          color: Color(0xFF6EE7B7),
                          size: 18,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isGpsLive && etaMin != null
                                  ? 'ETA $etaMin min · $focusRouteCode'
                                  : isGpsLive
                                      ? 'Em rota · $focusRouteCode'
                                      : '$focusRouteCode · A aguardar GPS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  isGpsLive
                                      ? Icons.wifi_rounded
                                      : Icons.wifi_off_rounded,
                                  size: 12,
                                  color: isGpsLive
                                      ? const Color(0xFF6EE7B7)
                                      : Colors.amberAccent,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    '$stopName${_formatTimeShort(activeTrip?.lastLocationAt) != null ? ' · ${_formatTimeShort(activeTrip?.lastLocationAt)}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: const Color(0xFFA7F3D0)
                                          .withValues(alpha: 0.92),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),

                // Alert strips right below top banner
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: Column(
                    children: [
                      if (isNear && !_hideProximityBanner)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: MobusColors.bgDark.withValues(alpha: 0.92),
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
                                onTap: () => setState(
                                    () => _hideProximityBanner = true),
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
                      if (isDelayed)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF451A03)
                                .withValues(alpha: 0.94),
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
                      StreamBuilder<List<RoadHazardModel>>(
                        stream: service.roadHazardsStream(focusRouteCode),
                        builder: (context, hazSnap) {
                          final hazards = hazSnap.data ?? const [];
                          if (hazards.isEmpty) return const SizedBox.shrink();
                          final h = hazards.first;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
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

                const Spacer(),

                // Right-edge 3 floating buttons (Locate, Home, •••)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12, bottom: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _floatingMapActionBtn(
                          icon: Icons.my_location_rounded,
                          tooltip: 'Focar no autocarro',
                          onTap: () => setState(() => _recenterSignal++),
                        ),
                        const SizedBox(height: 8),
                        _floatingMapActionBtn(
                          icon: Icons.home_rounded,
                          tooltip: 'Voltar aos Meus Educandos',
                          onTap: () => setState(() {
                            _sheetExpanded = false;
                            _trackingView = false;
                          }),
                        ),
                        const SizedBox(height: 8),
                        _floatingMapActionBtn(
                          icon: Icons.more_horiz_rounded,
                          tooltip: 'Resumo rápido da viagem',
                          active: _sheetExpanded,
                          onTap: () =>
                              setState(() => _sheetExpanded = !_sheetExpanded),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom overlapping circular child avatar card + Card 2
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Card 1: Overlapping circular child photo + name + tracking started time
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(86, 8, 14, 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: MobusColors.line),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.16),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                InkWell(
                                  onTap: () => setState(
                                      () => _sheetExpanded = !_sheetExpanded),
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Container(
                                      width: 36,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFD4D4D8),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            studentName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: MobusTheme.display(
                                              size: 15.5,
                                              weight: FontWeight.w900,
                                              color: MobusColors.paperInk,
                                            ),
                                          ),
                                          Text(
                                            activeStudent.journeyStateLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: Color(0xFF71717A),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          isGpsLive
                                              ? 'Rastreio iniciado às'
                                              : 'Previsão de saída',
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: MobusColors.ok,
                                          ),
                                        ),
                                        Text(
                                          startedLabel,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w900,
                                            color: MobusColors.paperInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            left: 12,
                            top: -20,
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                border:
                                    Border.all(color: Colors.white, width: 3),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: _buildPhotoOrInitials(
                                  photoUrl: activeStudent.photoUrl,
                                  fallbackName: studentName,
                                  bgColor: const Color(0xFFFEF2F2),
                                  textColor: MobusColors.red,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Card 2: 3-node timeline + expandable simulator-inspired Quick Summary
                      Container(
                        constraints: BoxConstraints(
                          maxHeight: _sheetExpanded ? maxCard2Height : 140,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: MobusColors.line),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildMiniJourneyBar(
                                barPct: barPct,
                                handedOver: isHandedOver,
                              ),
                              const SizedBox(height: 5),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    startedLabel,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: MobusColors.paperInk,
                                    ),
                                  ),
                                  Flexible(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      child: Text(
                                        activeStudent.schoolName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Color(0xFF71717A),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Text(
                                    arrivalLabel,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: MobusColors.paperInk,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              const Divider(height: 1),
                              const SizedBox(height: 7),
                              Row(
                                children: [
                                  const Icon(Icons.location_on_outlined,
                                      size: 14, color: Color(0xFFA1A1AA)),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      '$stopName · ${activeStudent.schoolName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF52525B),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              // Expanded Simulator-Inspired Quick Summary (via •••)
                              if (_sheetExpanded) ...[
                                const SizedBox(height: 12),
                                const Divider(height: 1),
                                const SizedBox(height: 12),

                                // Header: Status dot + Name/Route + Big Headline + PIN Seguro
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
                                                width: 6.5,
                                                height: 6.5,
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
                                                  overflow:
                                                      TextOverflow.ellipsis,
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
                                              size: 18,
                                              weight: FontWeight.w900,
                                              color: MobusColors.paperInk,
                                              height: 1.15,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            !isGpsLive &&
                                                    activeTrip
                                                            ?.lastLocationAt !=
                                                        null
                                                ? 'Paragem: $stopName · Última: ${_formatTimestamp(activeTrip!.lastLocationAt!)}'
                                                : 'Paragem: $stopName',
                                            maxLines: 2,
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
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECFDF5),
                                          borderRadius:
                                              BorderRadius.circular(14),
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
                                                letterSpacing: 0.5,
                                                color: Color(0xFF047857),
                                              ),
                                            ),
                                            Text(
                                              pin,
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 15.5,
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

                                // 4-Stage Progress Bar: Partida · A caminho · A bordo · Escola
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
                                                            : MobusColors
                                                                .paperInk)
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

                                // Driver Safety Strip with Share, Message, and Red Call
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFAFAFA),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: MobusColors.line),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 36,
                                        height: 36,
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: _buildPhotoOrInitials(
                                            photoUrl: driverPhoto,
                                            fallbackName: driverName,
                                            bgColor: MobusColors.bgDark,
                                            textColor: Colors.white,
                                            fontSize: 12,
                                            fallbackIcon: driverName ==
                                                    'Por atribuir'
                                                ? Icons.person_outline_rounded
                                                : null,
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
                                        stream: service.routeMessagesStream(
                                            focusRouteCode),
                                        builder: (context, msgSnap) {
                                          final liveMsgs =
                                              (msgSnap.data ?? const [])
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
                                            icon: Icons
                                                .chat_bubble_outline_rounded,
                                            bg: const Color(0xFFE4E4E7),
                                            fg: MobusColors.paperInk,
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
                                                    activeStudent.schoolId,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(width: 6),
                                      _circleIconBtn(
                                        icon: Icons.phone_rounded,
                                        bg: driverPhone.isNotEmpty
                                            ? MobusColors.red
                                            : const Color(0xFFE4E4E7),
                                        fg: driverPhone.isNotEmpty
                                            ? Colors.white
                                            : const Color(0xFFA1A1AA),
                                        onTap: () => _callPhone(driverPhone),
                                      ),
                                    ],
                                  ),
                                ),

                                // Post-trip Rating Card
                                if (isHandedOver ||
                                    activeTrip?.state == 'completed') ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: MobusColors.bgDark,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                                constraints:
                                                    const BoxConstraints(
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
                                              foregroundColor:
                                                  MobusColors.paperInk,
                                              minimumSize:
                                                  const Size.fromHeight(40),
                                            ),
                                            onPressed: _tripRating == 0
                                                ? null
                                                : () {
                                                    setState(() =>
                                                        _ratingSubmitted =
                                                            true);
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          'Avaliação $_tripRating/5 registada!',
                                                        ),
                                                      ),
                                                    );
                                                  },
                                            child:
                                                const Text('Enviar Avaliação'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],

                                // Active absence undo strip
                                if (isAbsent) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF2F2),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: MobusColors.red
                                            .withValues(alpha: 0.3),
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
                                          onPressed: () =>
                                              service.clearStudentAbsence(
                                                  activeStudent.id),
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

                                // Quick Walkie-Talkie 1-tap presets
                                const SizedBox(height: 12),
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
                                    return Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFAFAFA),
                                        borderRadius: BorderRadius.circular(16),
                                        border:
                                            Border.all(color: MobusColors.line),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              const Icon(Icons.radio_rounded,
                                                  size: 13,
                                                  color: MobusColors.red),
                                              const SizedBox(width: 5),
                                              const Expanded(
                                                child: Text(
                                                  'MENSAGEM RÁPIDA AO MOTORISTA',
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
                                                        activeStudent.schoolId,
                                                  ),
                                                ),
                                                child: Text(
                                                  'Histórico (${liveMsgs.length})',
                                                  style: const TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: MobusColors.red,
                                                    decoration: TextDecoration
                                                        .underline,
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
                                                    backgroundColor:
                                                        Colors.white,
                                                    side: const BorderSide(
                                                        color:
                                                            MobusColors.line),
                                                    labelStyle: const TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          MobusColors.paperInk,
                                                    ),
                                                    label: Text(msg),
                                                    onPressed: () =>
                                                        _sendQuickMessage(
                                                      focusRouteCode,
                                                      msg,
                                                      tripId: activeTrip?.id,
                                                      schoolId: activeStudent
                                                          .schoolId,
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

                                // Full-width Reportar Ausência (Mensalidade stays on its own tab)
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _showAbsenceDialog(activeStudent),
                                  icon: const Icon(
                                    Icons.event_busy_rounded,
                                    size: 16,
                                    color: MobusColors.red,
                                  ),
                                  label: const Text(
                                    'Reportar Ausência',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _floatingMapActionBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? MobusColors.ok : Colors.white,
        shape: CircleBorder(
          side: BorderSide(
            color: active ? const Color(0xFF15803D) : MobusColors.line,
          ),
        ),
        elevation: 4,
        shadowColor: Colors.black26,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              icon,
              size: 19,
              color: active ? Colors.white : const Color(0xFF27272A),
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 1: SEGURANÇA & PIN SEGURO ====================
  Widget _buildPinTab({
    required MobusFirebaseService service,
    required List<StudentModel> students,
    required StudentModel? activeStudent,
    required TripModel? activeTrip,
  }) {
    final driverName = _resolvedDriverName(activeStudent, activeTrip);
    final showDriverName = driverName != 'Por atribuir';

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
                              content: Text(
                                  'Novo PIN de recolha gerado com sucesso!'),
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
                  'Para garantir a máxima proteção do seu educando, o motorista${showDriverName ? ' ($driverName)' : ''} não fará a entrega sem a validação prévia do PIN ou autorização expressa pelo encarregado de educação.',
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
