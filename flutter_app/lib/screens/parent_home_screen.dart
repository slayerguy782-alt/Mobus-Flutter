import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/live_route_map.dart';
import 'legal_compliance_screen.dart';

class ParentHomeScreen extends StatefulWidget {
  const ParentHomeScreen({super.key});

  @override
  State<ParentHomeScreen> createState() => _ParentHomeScreenState();
}

class _ParentHomeScreenState extends State<ParentHomeScreen> {
  int _tab = 0;
  int? _selectedStudentId;
  bool _revealPin = false;
  InvoiceModel? _latestInvoice;
  final _aoaFmt = NumberFormat('#,##0', 'en_US');

  String _formatAoa(num amount) =>
      '${_aoaFmt.format(amount).replaceAll(',', ' ')} Kz';

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '—';
    return DateFormat('HH:mm').format(dt);
  }

  String _formatDateTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    return DateFormat('dd/MM HH:mm').format(dt);
  }

  Future<void> _showSosDialog(StudentModel? activeStudent) async {
    String category = 'general_sos';
    final descCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.sos_rounded, color: MobusColors.red),
              SizedBox(width: 8),
              Expanded(child: Text('Alerta SOS / Suporte Central')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Selecione o tipo de ocorrência. A Central MôBus será notificada imediatamente.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(
                    labelText: 'Categoria',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'general_sos',
                      child: Text('Emergência SOS Urgente'),
                    ),
                    DropdownMenuItem(
                      value: 'medical',
                      child: Text('Emergência Médica'),
                    ),
                    DropdownMenuItem(
                      value: 'traffic_delay',
                      child: Text('Atraso / Paragem'),
                    ),
                    DropdownMenuItem(
                      value: 'safety',
                      child: Text('Segurança / Alteração Urgente'),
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
                    labelText: 'Descrição',
                    hintText: 'Descreva brevemente o que aconteceu...',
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
              child: const Text('Enviar Alerta'),
            ),
          ],
        ),
      ),
    );

    final desc = descCtrl.text.trim();
    descCtrl.dispose();
    if (confirmed != true || !mounted) return;

    try {
      await context.read<MobusFirebaseService>().createIncident(
            category: category,
            severity: (category == 'general_sos' || category == 'medical')
                ? 'critical'
                : 'high',
            description: desc.isEmpty
                ? 'Alerta SOS acionado pela app do Encarregado.'
                : desc,
            routeCode: activeStudent?.routeCode,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alerta SOS enviado à Central MôBus.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao enviar SOS: $e')),
      );
    }
  }

  Future<void> _showAbsenceDialog(StudentModel student) async {
    String selected = 'Motivo de saúde / consulta';
    final customCtrl = TextEditingController();
    final presets = [
      'Motivo de saúde / consulta',
      'Viagem familiar',
      'Encarregado vai levar diretamente',
      'Outro motivo',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Comunicar Ausência · ${student.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RadioGroup<String>(
                  groupValue: selected,
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selected = v);
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: presets
                        .map(
                          (preset) => RadioListTile<String>(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: preset,
                            title: Text(preset,
                                style: const TextStyle(fontSize: 13)),
                          ),
                        )
                        .toList(),
                  ),
                ),
                if (selected == 'Outro motivo') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: customCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Descreva o motivo',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar Ausência'),
            ),
          ],
        ),
      ),
    );

    final finalReason = selected == 'Outro motivo' &&
            customCtrl.text.trim().isNotEmpty
        ? customCtrl.text.trim()
        : selected;
    customCtrl.dispose();
    if (confirmed != true || !mounted) return;

    try {
      await context
          .read<MobusFirebaseService>()
          .markStudentAbsent(student.id, finalReason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ausência de ${student.fullName} comunicada.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao registar ausência: $e')),
      );
    }
  }

  Future<void> _confirmRotatePin(StudentModel student) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gerar Novo PIN de Segurança?'),
        content: Text(
          'O PIN atual de ${student.fullName} deixará de ser válido assim que gerar um novo código.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Gerar Novo PIN'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      final newPin =
          await context.read<MobusFirebaseService>().rotateStudentPin(student.id);
      if (!mounted) return;
      setState(() => _revealPin = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Novo PIN gerado: $newPin')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao rodar PIN: $e')),
      );
    }
  }

  Future<void> _copyText(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _editProfileDialog(UserProfileModel profile) async {
    final nameCtrl = TextEditingController(text: profile.fullName);
    final phoneCtrl = TextEditingController(text: profile.phone);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar Perfil'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nome Completo',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Telefone (+244)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    final name = nameCtrl.text;
    final phone = phoneCtrl.text;
    nameCtrl.dispose();
    phoneCtrl.dispose();
    if (saved != true || !mounted) return;

    try {
      await context
          .read<MobusFirebaseService>()
          .updateMyProfile(fullName: name, phone: phone);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Perfil atualizado com sucesso.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao atualizar perfil: $e')),
      );
    }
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
            final trips = tripsSnap.data ?? [];
            return StreamBuilder<List<StudentModel>>(
              stream: service.myStudentsStream(),
              builder: (context, studentsSnap) {
                final students = studentsSnap.data ?? [];
                final activeStudent = students.isEmpty
                    ? null
                    : students.firstWhere(
                        (s) => s.id == _selectedStudentId,
                        orElse: () => students.first,
                      );

                final matchedRoute = activeStudent == null
                    ? null
                    : routes.where((r) =>
                        r.code.trim().toUpperCase() ==
                        activeStudent.routeCode.trim().toUpperCase());
                final activeRoute =
                    (matchedRoute != null && matchedRoute.isNotEmpty)
                        ? matchedRoute.first
                        : (routes.isNotEmpty ? routes.first : null);

                final matchedTrips = activeStudent == null
                    ? <TripModel>[]
                    : trips
                        .where((t) =>
                            t.routeCode.trim().toUpperCase() ==
                            activeStudent.routeCode.trim().toUpperCase())
                        .toList();
                final activeTrip = matchedTrips.isNotEmpty
                    ? matchedTrips.firstWhere(
                        (t) => t.isActiveTrip,
                        orElse: () => matchedTrips.first,
                      )
                    : null;

                return StreamBuilder<PricingConfigModel>(
                  stream: service.pricingStream(),
                  builder: (context, pricingSnap) {
                    final pricing =
                        pricingSnap.data ?? const PricingConfigModel();

                    return StreamBuilder<List<NotificationModel>>(
                      stream: service.notificationsStream(),
                      builder: (context, notifSnap) {
                        final notifications = notifSnap.data ?? [];
                        final unreadCount =
                            notifications.where((n) => n.isUnread).length;

                        final pages = [
                          _buildMapTab(
                            routes: routes,
                            trips: trips,
                            students: students,
                            activeStudent: activeStudent,
                            activeRoute: activeRoute,
                            activeTrip: activeTrip,
                          ),
                          _buildStudentsTab(
                            students: students,
                            activeStudent: activeStudent,
                            activeRoute: activeRoute,
                          ),
                          _buildPaymentsTab(
                            service: service,
                            activeStudent: activeStudent,
                            pricing: pricing,
                          ),
                          _buildAlertsTab(
                            service: service,
                            notifications: notifications,
                            activeStudent: activeStudent,
                          ),
                          _buildProfileTab(
                            service: service,
                            profile: profile,
                          ),
                        ];

                        return Column(
                          children: [
                            Expanded(child: pages[_tab]),
                            NavigationBar(
                              selectedIndex: _tab,
                              height: 64,
                              labelBehavior:
                                  NavigationDestinationLabelBehavior.alwaysShow,
                              onDestinationSelected: (i) =>
                                  setState(() => _tab = i),
                              destinations: [
                                const NavigationDestination(
                                  icon: Icon(Icons.map_outlined),
                                  selectedIcon: Icon(Icons.map_rounded),
                                  label: 'Mapa',
                                ),
                                const NavigationDestination(
                                  icon: Icon(Icons.child_care_outlined),
                                  selectedIcon: Icon(Icons.child_care_rounded),
                                  label: 'Educandos',
                                ),
                                const NavigationDestination(
                                  icon: Icon(Icons.receipt_long_outlined),
                                  selectedIcon:
                                      Icon(Icons.receipt_long_rounded),
                                  label: 'Pagamentos',
                                ),
                                NavigationDestination(
                                  icon: Badge(
                                    isLabelVisible: unreadCount > 0,
                                    label: Text('$unreadCount'),
                                    child: const Icon(
                                        Icons.notifications_outlined),
                                  ),
                                  selectedIcon: Badge(
                                    isLabelVisible: unreadCount > 0,
                                    label: Text('$unreadCount'),
                                    child: const Icon(
                                        Icons.notifications_rounded),
                                  ),
                                  label: 'Alertas',
                                ),
                                const NavigationDestination(
                                  icon: Icon(Icons.person_outline_rounded),
                                  selectedIcon: Icon(Icons.person_rounded),
                                  label: 'Perfil',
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
  }

  Widget _buildStudentSelector(List<StudentModel> students, StudentModel? active) {
    if (students.length <= 1) return const SizedBox.shrink();
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: students.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final st = students[i];
          final selected = active?.id == st.id;
          return ChoiceChip(
            selected: selected,
            label: Text(st.fullName),
            selectedColor: MobusColors.red.withValues(alpha: 0.16),
            onSelected: (_) {
              setState(() {
                _selectedStudentId = st.id;
                _revealPin = false;
              });
            },
          );
        },
      ),
    );
  }

  Widget _buildMapTab({
    required List<RouteModel> routes,
    required List<TripModel> trips,
    required List<StudentModel> students,
    required StudentModel? activeStudent,
    required RouteModel? activeRoute,
    required TripModel? activeTrip,
  }) {
    final targetStop = (activeRoute != null && activeStudent != null)
        ? activeRoute.findStop(activeStudent.stopName)
        : null;
    final distMeters = (activeTrip != null && targetStop != null)
        ? activeTrip.distanceMetersTo(targetStop.point)
        : null;
    final etaMins = (activeTrip != null && targetStop != null)
        ? activeTrip.etaMinutesTo(targetStop.point)
        : null;
    final approaching500m =
        distMeters != null && distMeters <= 500 && (activeTrip?.isActiveTrip ?? false);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (students.length > 1) ...[
          _buildStudentSelector(students, activeStudent),
          const SizedBox(height: 12),
        ],
        if (approaching500m && activeStudent != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: MobusColors.ok.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MobusColors.ok),
            ),
            child: Row(
              children: [
                const Icon(Icons.notifications_active_rounded,
                    color: MobusColors.ok),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Autocarro a ${distMeters.round()}m da paragem ${activeStudent.stopName} · Chegada em ~${etaMins ?? 1} min.',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (activeTrip?.isDelayed == true) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: MobusColors.warn.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MobusColors.warn),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: MobusColors.warn, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Atraso na rota: ${activeTrip!.delayReason ?? 'atraso operacional'}'
                        '${etaMins != null ? ' · Nova previsão ~$etaMins min' : ''}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                if (activeTrip.delayNote != null &&
                    activeTrip.delayNote!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    activeTrip.delayNote!,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
        LiveRouteMap(
          routes: routes,
          trips: trips,
          focusRouteCode: activeStudent?.routeCode,
          highlightStopName: activeStudent?.stopName,
          filterBusesToRoute: activeStudent != null,
          height: 290,
        ),
        const SizedBox(height: 14),
        if (activeStudent != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          activeStudent.fullName,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      Chip(
                        label: Text(
                          activeStudent.journeyStateLabel,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '${activeStudent.schoolName} · ${activeStudent.routeCode} · Paragem: ${activeStudent.stopName}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      Icon(
                        activeTrip?.isGpsLive == true
                            ? Icons.wifi_tethering_rounded
                            : Icons.wifi_off_rounded,
                        size: 18,
                        color: activeTrip?.isGpsLive == true
                            ? MobusColors.ok
                            : MobusColors.warn,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          activeTrip?.isGpsLive == true
                              ? 'GPS ao vivo · Atualizado às ${_formatTime(activeTrip!.lastLocationAt)}'
                              : 'Sinal GPS indisponível neste momento',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: activeTrip?.isGpsLive == true
                                ? MobusColors.ok
                                : MobusColors.warn,
                          ),
                        ),
                      ),
                      if (etaMins != null && (activeTrip?.isActiveTrip ?? false))
                        Text(
                          '~$etaMins min',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15),
                        ),
                    ],
                  ),
                  if (activeTrip != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Viagem ${activeTrip.tripCode} · Estado: ${activeTrip.stateLabel}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Nenhum educando vinculado à sua conta neste momento. '
                'Contacte a escola ou a Administração MôBus para vincular o seu educando.',
              ),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: activeStudent == null
                    ? null
                    : () => setState(() => _tab = 1),
                icon: const Icon(Icons.key_rounded, size: 18),
                label: const Text('Ver PIN Seguro'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                style:
                    ElevatedButton.styleFrom(backgroundColor: MobusColors.red),
                onPressed: () => _showSosDialog(activeStudent),
                icon: const Icon(Icons.sos_rounded, size: 18),
                label: const Text('Alerta SOS'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStudentsTab({
    required List<StudentModel> students,
    required StudentModel? activeStudent,
    required RouteModel? activeRoute,
  }) {
    if (students.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Ainda não existem educandos associados à sua conta.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (students.length > 1) ...[
          _buildStudentSelector(students, activeStudent),
          const SizedBox(height: 12),
        ],
        ...students.map(
          (st) {
            final isAbsent = st.currentJourneyState == 'absent';
            final pinDisplay =
                _revealPin ? (st.handoverPin ?? '••••') : '••••';

            return Card(
              margin: const EdgeInsets.only(bottom: 14),
              child: Padding(
                padding: const EdgeInsets.all(16),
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
                                    fontSize: 17, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                '${st.routeCode} · ${st.stopName} · ${st.schoolName}',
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
                          backgroundColor: isAbsent
                              ? MobusColors.warn.withValues(alpha: 0.2)
                              : MobusColors.ok.withValues(alpha: 0.15),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    const Text(
                      'PIN de Segurança (Embarque / Entrega)',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pinDisplay,
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 8,
                              color: MobusColors.red,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: _revealPin ? 'Ocultar PIN' : 'Mostrar PIN',
                          onPressed: () =>
                              setState(() => _revealPin = !_revealPin),
                          icon: Icon(_revealPin
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined),
                        ),
                        if (st.handoverPin != null && _revealPin)
                          IconButton(
                            tooltip: 'Copiar PIN',
                            onPressed: () => _copyText(
                              st.handoverPin!,
                              'PIN ${st.handoverPin} copiado.',
                            ),
                            icon: const Icon(Icons.copy_rounded),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _confirmRotatePin(st),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Rodar PIN'),
                        ),
                        if (isAbsent)
                          OutlinedButton.icon(
                            onPressed: () async {
                              await context
                                  .read<MobusFirebaseService>()
                                  .clearStudentAbsence(st.id);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Ausência de ${st.fullName} cancelada.',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.undo_rounded, size: 18),
                            label: const Text('Cancelar Ausência'),
                          )
                        else
                          ElevatedButton.icon(
                            onPressed: () => _showAbsenceDialog(st),
                            icon:
                                const Icon(Icons.event_busy_rounded, size: 18),
                            label: const Text('Marcar Ausente'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        if (activeRoute != null && activeRoute.stops.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Paragens da Rota ${activeRoute.code}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: activeRoute.stops.map((stop) {
                final isMine = activeStudent != null &&
                    stop.name.toLowerCase() ==
                        activeStudent.stopName.toLowerCase();
                return ListTile(
                  dense: true,
                  leading: Icon(
                    isMine
                        ? Icons.person_pin_circle_rounded
                        : Icons.place_outlined,
                    color: isMine ? MobusColors.ok : Colors.grey,
                  ),
                  title: Text(
                    stop.name,
                    style: TextStyle(
                      fontWeight: isMine ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                  trailing: Text(
                    stop.scheduledTime,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPaymentsTab({
    required MobusFirebaseService service,
    required StudentModel? activeStudent,
    required PricingConfigModel pricing,
  }) {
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
                  'Multicaixa Express · Referência',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Mensalidade atual: ${_formatAoa(pricing.studentMonthlyFeeAoa)} · Entidade: ${pricing.multicaixaEntityCode} · IVA ${pricing.ivaPercent}%',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: activeStudent == null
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
                                  'Referência Multicaixa gerada com sucesso.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.payment_rounded),
                  label: Text(
                    'Gerar Referência (${_formatAoa(pricing.studentMonthlyFeeAoa)})',
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_latestInvoice != null &&
            _latestInvoice!.paymentReferencePin != null) ...[
          const SizedBox(height: 12),
          Card(
            color: MobusColors.warn.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Dados Multicaixa · ${_latestInvoice!.invoiceNumber}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                      TextButton.icon(
                        onPressed: () => _copyText(
                          _latestInvoice!.paymentReferencePin!
                              .replaceAll(' ', ''),
                          'Referência Multicaixa copiada.',
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copiar'),
                      ),
                    ],
                  ),
                  Text(
                    'Entidade: ${_latestInvoice!.paymentEntity ?? pricing.multicaixaEntityCode}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _latestInvoice!.paymentReferencePin!,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: MobusColors.red,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Montante: ${_formatAoa(_latestInvoice!.amountAoa)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Histórico de Faturas',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        StreamBuilder<List<InvoiceModel>>(
          stream: service.invoicesStream(ownOnly: true),
          builder: (context, invSnap) {
            final invoices = invSnap.data ?? [];
            if (invoices.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Sem faturas registadas.'),
                ),
              );
            }
            return Column(
              children: invoices.map((inv) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: inv.isConfirmed
                          ? MobusColors.ok.withValues(alpha: 0.15)
                          : MobusColors.warn.withValues(alpha: 0.15),
                      child: Icon(
                        inv.isConfirmed
                            ? Icons.check_circle_rounded
                            : Icons.receipt_long_rounded,
                        color: inv.isConfirmed
                            ? MobusColors.ok
                            : MobusColors.warn,
                      ),
                    ),
                    title: Text(
                      '${inv.invoiceNumber} · ${_formatAoa(inv.amountAoa)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Ent: ${inv.paymentEntity ?? pricing.multicaixaEntityCode} · Ref: ${inv.paymentReferencePin ?? '—'}\n'
                      '${inv.isConfirmed ? 'Confirmado' : 'Aguarda pagamento MCX'} · ${inv.studentName}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    isThreeLine: true,
                    trailing: inv.paymentReferencePin == null
                        ? null
                        : IconButton(
                            tooltip: 'Copiar referência',
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () => _copyText(
                              inv.paymentReferencePin!.replaceAll(' ', ''),
                              'Referência ${inv.paymentReferencePin} copiada.',
                            ),
                          ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildAlertsTab({
    required MobusFirebaseService service,
    required List<NotificationModel> notifications,
    required StudentModel? activeStudent,
  }) {
    final unread = notifications.where((n) => n.isUnread).length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Alertas (${notifications.length})',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (unread > 0)
              TextButton(
                onPressed: () =>
                    service.markAllNotificationsRead(notifications),
                child: const Text('Marcar todas lidas'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (notifications.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Sem notificações novas neste momento.'),
            ),
          )
        else
          ...notifications.map(
            (n) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: n.isUnread
                      ? MobusColors.red.withValues(alpha: 0.6)
                      : Colors.grey.withValues(alpha: 0.25),
                ),
              ),
              child: ListTile(
                leading: Icon(
                  n.type == 'sos'
                      ? Icons.sos_rounded
                      : n.type == 'delay'
                          ? Icons.warning_amber_rounded
                          : Icons.notifications_active_rounded,
                  color: n.isUnread ? MobusColors.red : Colors.grey,
                ),
                title: Text(
                  n.title,
                  style: TextStyle(
                    fontWeight: n.isUnread ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                subtitle: Text(
                  '${n.typeLabel} · ${_formatDateTime(n.createdAt)}\n${n.body}',
                  style: const TextStyle(fontSize: 12),
                ),
                isThreeLine: true,
                trailing: n.isUnread
                    ? TextButton(
                        onPressed: () => service.markNotificationRead(n.id),
                        child: const Text('Lida'),
                      )
                    : null,
              ),
            ),
          ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: () => _showSosDialog(activeStudent),
          icon: const Icon(Icons.sos_rounded),
          label: const Text('Enviar Alerta SOS à Central'),
        ),
      ],
    );
  }

  Widget _buildProfileTab({
    required MobusFirebaseService service,
    required UserProfileModel? profile,
  }) {
    if (profile == null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 26,
                  backgroundColor: MobusColors.red,
                  child: Icon(Icons.person_rounded,
                      color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.fullName,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      Text(profile.email,
                          style: const TextStyle(
                              fontSize: 12, color: Colors.grey)),
                      const SizedBox(height: 4),
                      Chip(
                        label: Text(
                          profile.roleLabel,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Editar Nome e Telefone'),
                subtitle: Text(
                    profile.phone.isEmpty ? 'Sem telefone' : profile.phone),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _editProfileDialog(profile),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Política de Privacidade'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const LegalComplianceScreen(initialTabIndex: 0),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Termos de Serviço'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const LegalComplianceScreen(initialTabIndex: 1),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: MobusColors.red),
                title: const Text(
                  'Eliminar Conta e Dados',
                  style: TextStyle(color: MobusColors.red),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const LegalComplianceScreen(initialTabIndex: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => service.signOut(),
          icon: const Icon(Icons.logout_rounded, color: MobusColors.red),
          label: const Text(
            'Terminar Sessão',
            style: TextStyle(color: MobusColors.red),
          ),
        ),
      ],
    );
  }
}
