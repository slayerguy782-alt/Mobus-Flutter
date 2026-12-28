import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/live_route_map.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  String _mapRouteFilter = 'ALL';
  String _incidentFilter = 'open';
  String _invoiceFilter = 'all';

  final _aoaFmt = NumberFormat('#,##0', 'en_US');

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? MobusColors.redDark : MobusColors.bgDark,
      ),
    );
  }

  String _formatAoa(int amount) =>
      '${_aoaFmt.format(amount).replaceAll(',', ' ')} Kz';

  Color _statusColor(String status) {
    switch (status) {
      case 'confirmed':
      case 'approved':
      case 'accepted':
      case 'resolved':
      case 'closed':
      case 'active':
      case 'available':
      case 'valid':
        return MobusColors.ok;
      case 'critical':
      case 'rejected':
      case 'suspended':
      case 'out_of_service':
        return MobusColors.red;
      case 'high':
      case 'pending':
      case 'pending_provider':
      case 'request_received':
      case 'under_review':
      case 'acknowledged':
      case 'in_progress':
      case 'maintenance':
      case 'onboarding':
        return MobusColors.warn;
      default:
        return MobusColors.info;
    }
  }

  String _contractStatusLabel(String status) {
    switch (status) {
      case 'request_received':
        return 'Recebido';
      case 'under_review':
        return 'Em análise';
      case 'proposal_sent':
        return 'Proposta enviada';
      case 'accepted':
        return 'Aprovado';
      case 'rejected':
        return 'Recusado';
      default:
        return status;
    }
  }

  String _incidentStatusLabel(String status) {
    switch (status) {
      case 'new':
        return 'Nova';
      case 'acknowledged':
        return 'Reconhecida';
      case 'assigned':
        return 'Atribuída';
      case 'in_progress':
        return 'Em tratamento';
      case 'resolved':
        return 'Resolvida';
      case 'closed':
        return 'Encerrada';
      default:
        return status;
    }
  }

  // ---- Dialogs ----

  Future<void> _showResolveIncidentDialog(
    MobusFirebaseService service,
    IncidentModel inc,
    String nextStatus,
  ) async {
    final notesCtrl = TextEditingController();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Ocorrência #${inc.id} · ${_incidentStatusLabel(nextStatus)}'),
          content: TextField(
            controller: notesCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Notas de resolução (opcional)',
              hintText: 'Descreva a ação tomada...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialog(() => saving = true);
                      try {
                        await service.resolveIncident(
                          inc.id,
                          nextStatus,
                          resolutionNotes: notesCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Ocorrência atualizada.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Confirmar'),
            ),
          ],
        ),
      ),
    );
    notesCtrl.dispose();
  }

  Future<void> _showReviewChangeRequestDialog(
    MobusFirebaseService service,
    TransportChangeRequestModel req,
    String nextStatus,
  ) async {
    final notesCtrl = TextEditingController(text: req.reviewNotes ?? '');
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Rever pedido · ${req.title}'),
          content: TextField(
            controller: notesCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Resposta para a escola (opcional)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialog(() => saving = true);
                      try {
                        await service.updateTransportChangeRequestStatus(
                          req.id,
                          nextStatus,
                          reviewNotes: notesCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Pedido escolar atualizado.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
    notesCtrl.dispose();
  }

  Future<void> _confirmReconcileInvoice(
    MobusFirebaseService service,
    InvoiceModel inv,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar Pagamento?'),
        content: Text(
          'Reconciliar fatura ${inv.invoiceNumber} (${_formatAoa(inv.amountAoa)}) '
          'de ${inv.studentName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: MobusColors.ok),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar Pagamento'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await service.reconcileInvoice(inv.id);
      await service.writeAuditLog(
        action: 'invoice.reconciled',
        targetEntity: 'invoices',
        targetId: '${inv.id}',
        summary:
            'Fatura ${inv.invoiceNumber} (${inv.amountAoa} Kz) reconciliada.',
      );
      _showSnack('Fatura ${inv.invoiceNumber} confirmada!');
    } catch (e) {
      _showSnack('Erro ao reconciliar: $e', isError: true);
    }
  }

  Future<void> _showPricingDialog(
    MobusFirebaseService service,
    PricingConfigModel current,
  ) async {
    final studentCtrl =
        TextEditingController(text: '${current.studentMonthlyFeeAoa}');
    final driverCtrl =
        TextEditingController(text: '${current.driverMonthlyFeeAoa}');
    final ivaCtrl = TextEditingController(text: '${current.ivaPercent}');
    final entityCtrl =
        TextEditingController(text: current.multicaixaEntityCode);
    final companyCtrl = TextEditingController(text: current.companyName);
    final nifCtrl = TextEditingController(text: current.companyNif);
    final addrCtrl = TextEditingController(text: current.companyAddress);
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Configurar Tarifário & Empresa'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: studentCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Mensalidade Aluno (Kz)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: driverCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Mensalidade Motorista (Kz)',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: ivaCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'IVA (%)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: entityCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Entidade Multicaixa'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: companyCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Nome da Empresa'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nifCtrl,
                  decoration: const InputDecoration(labelText: 'NIF'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: addrCtrl,
                  decoration: const InputDecoration(labelText: 'Morada'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final studentFee = int.tryParse(studentCtrl.text.trim());
                      final driverFee = int.tryParse(driverCtrl.text.trim());
                      final iva = int.tryParse(ivaCtrl.text.trim());
                      if (studentFee == null ||
                          driverFee == null ||
                          iva == null) {
                        _showSnack('Introduza valores numéricos válidos.',
                            isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.updatePricingConfig(
                          PricingConfigModel(
                            studentMonthlyFeeAoa: studentFee,
                            driverMonthlyFeeAoa: driverFee,
                            ivaPercent: iva.clamp(0, 50),
                            companyName: companyCtrl.text,
                            companyNif: nifCtrl.text,
                            companyAddress: addrCtrl.text,
                            multicaixaEntityCode: entityCtrl.text,
                          ),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Tabela de preços atualizada!');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    studentCtrl.dispose();
    driverCtrl.dispose();
    ivaCtrl.dispose();
    entityCtrl.dispose();
    companyCtrl.dispose();
    nifCtrl.dispose();
    addrCtrl.dispose();
  }

  Future<void> _showAddSchoolDialog(MobusFirebaseService service) async {
    final nameCtrl = TextEditingController();
    final municipalityCtrl = TextEditingController(text: 'Talatona');
    final addrCtrl = TextEditingController();
    final contactNameCtrl = TextEditingController();
    final contactPhoneCtrl = TextEditingController(text: '+244 9');
    final contactEmailCtrl = TextEditingController();
    String status = 'active';
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Nova Escola Parceira'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Nome da Escola *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: municipalityCtrl,
                  decoration: const InputDecoration(labelText: 'Município *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: addrCtrl,
                  decoration: const InputDecoration(labelText: 'Endereço'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contactNameCtrl,
                  decoration: const InputDecoration(labelText: 'Responsável'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contactPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefone'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contactEmailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'E-mail'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('Ativa')),
                    DropdownMenuItem(
                        value: 'onboarding', child: Text('Em onboarding')),
                    DropdownMenuItem(
                        value: 'suspended', child: Text('Suspensa')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialog(() => status = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty ||
                          municipalityCtrl.text.trim().isEmpty) {
                        _showSnack('Preencha nome e município.', isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.addSchool(
                          name: nameCtrl.text,
                          municipality: municipalityCtrl.text,
                          address: addrCtrl.text,
                          contactName: contactNameCtrl.text,
                          contactPhone: contactPhoneCtrl.text,
                          contactEmail: contactEmailCtrl.text,
                          status: status,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Escola registada com sucesso!');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    municipalityCtrl.dispose();
    addrCtrl.dispose();
    contactNameCtrl.dispose();
    contactPhoneCtrl.dispose();
    contactEmailCtrl.dispose();
  }

  Future<void> _showEditUserRoleDialog(
    MobusFirebaseService service,
    UserProfileModel user,
    List<SchoolModel> schools,
  ) async {
    String selectedRole = user.primaryRole;
    int? selectedSchoolId = user.schoolId;
    bool active = user.active;
    bool saving = false;

    const roles = [
      ('parent_guardian', 'Encarregado de Educação'),
      ('vehicle_owner', 'Proprietário Parceiro'),
      ('driver', 'Motorista Oficial'),
      ('school_admin', 'Administrador Escolar'),
      ('safety_support_agent', 'Agente Segurança & SOS'),
      ('finance_officer', 'Oficial Financeiro'),
      ('school_account_manager', 'Gestor de Contas Escolares'),
      ('fleet_manager', 'Gestor de Frota'),
      ('operations_manager', 'Gestor de Operações'),
      ('mobuss_super_admin', 'Super Admin MôBus'),
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Gerir Acesso · ${user.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(user.email,
                    style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: roles.any((r) => r.$1 == selectedRole)
                      ? selectedRole
                      : 'parent_guardian',
                  decoration: const InputDecoration(labelText: 'Papel'),
                  items: roles
                      .map((r) => DropdownMenuItem(
                            value: r.$1,
                            child: Text(r.$2,
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialog(() => selectedRole = v);
                  },
                ),
                if (schools.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    initialValue: schools.any((s) => s.id == selectedSchoolId)
                        ? selectedSchoolId
                        : null,
                    decoration:
                        const InputDecoration(labelText: 'Escola vinculada'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Nenhuma'),
                      ),
                      ...schools.map((s) => DropdownMenuItem<int?>(
                            value: s.id,
                            child: Text(s.name,
                                overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: (v) => setDialog(() => selectedSchoolId = v),
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Conta ativa'),
                  value: active,
                  activeThumbColor: MobusColors.ok,
                  onChanged: (v) => setDialog(() => active = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialog(() => saving = true);
                      try {
                        await service.updateUserRole(
                          uid: user.uid,
                          primaryRole: selectedRole,
                          active: active,
                          schoolId: selectedSchoolId,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Permissões atualizadas!');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, color: color, size: 18),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<MobusFirebaseService>();

    return DefaultTabController(
      length: 6,
      child: Column(
        children: [
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: MobusColors.red,
            indicatorColor: MobusColors.red,
            tabs: [
              Tab(text: 'Visão Geral', icon: Icon(Icons.dashboard_rounded)),
              Tab(text: 'Pedidos', icon: Icon(Icons.assignment_rounded)),
              Tab(text: 'Ocorrências', icon: Icon(Icons.warning_rounded)),
              Tab(text: 'Finanças', icon: Icon(Icons.payments_rounded)),
              Tab(text: 'Escolas & Frota', icon: Icon(Icons.domain_rounded)),
              Tab(text: 'Acesso & Logs', icon: Icon(Icons.security_rounded)),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildOverviewTab(service),
                _buildRequestsTab(service),
                _buildIncidentsTab(service),
                _buildFinanceTab(service),
                _buildSchoolsAndFleetTab(service),
                _buildUsersAndAuditTab(service),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- Tab 1: Overview ----

  Widget _buildOverviewTab(MobusFirebaseService service) {
    return StreamBuilder<List<RouteModel>>(
      stream: service.routesStream(),
      builder: (context, rSnap) {
        return StreamBuilder<List<TripModel>>(
          stream: service.tripsStream(),
          builder: (context, tSnap) {
            return StreamBuilder<List<StudentModel>>(
              stream: service.allStudentsStream(),
              builder: (context, sSnap) {
                return StreamBuilder<List<VehicleModel>>(
                  stream: service.vehiclesStream(),
                  builder: (context, vSnap) {
                    return StreamBuilder<List<IncidentModel>>(
                      stream: service.incidentsStream(),
                      builder: (context, iSnap) {
                        return StreamBuilder<List<InvoiceModel>>(
                          stream: service.invoicesStream(),
                          builder: (context, invSnap) {
                            final routes = rSnap.data ?? [];
                            final trips = tSnap.data ?? [];
                            final students = sSnap.data ?? [];
                            final vehicles = vSnap.data ?? [];
                            final incidents = iSnap.data ?? [];
                            final invoices = invSnap.data ?? [];

                            final activeTrips =
                                trips.where((t) => t.isActiveTrip).length;
                            final openIncidents = incidents
                                .where((i) =>
                                    i.status != 'resolved' &&
                                    i.status != 'closed')
                                .length;
                            final confirmedTotal = invoices
                                .where((i) => i.isConfirmed)
                                .fold<int>(0, (s, i) => s + i.amountAoa);

                            final routeCodes = <String>[
                              'ALL',
                              ...routes.map((r) => r.code),
                            ];

                            return ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                GridView.count(
                                  crossAxisCount: 3,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  childAspectRatio: 0.96,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                  children: [
                                    _kpiCard('Alunos', '${students.length}',
                                        Icons.groups_rounded, MobusColors.info),
                                    _kpiCard(
                                        'Autocarros',
                                        '${vehicles.length}',
                                        Icons.directions_bus_rounded,
                                        MobusColors.ok),
                                    _kpiCard('Viagens Ativas', '$activeTrips',
                                        Icons.route_rounded, MobusColors.info),
                                    _kpiCard(
                                        'Rotas',
                                        '${routes.length}',
                                        Icons.alt_route_rounded,
                                        MobusColors.ok),
                                    _kpiCard(
                                        'SOS Abertos',
                                        '$openIncidents',
                                        Icons.warning_rounded,
                                        openIncidents > 0
                                            ? MobusColors.red
                                            : MobusColors.ok),
                                    _kpiCard(
                                        'Receita Conf.',
                                        '${(confirmedTotal / 1000).toStringAsFixed(0)}k',
                                        Icons.payments_rounded,
                                        MobusColors.ok),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'Mapa Global da Frota em Tempo Real',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 40,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: routeCodes.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(width: 6),
                                    itemBuilder: (_, i) {
                                      final code = routeCodes[i];
                                      return ChoiceChip(
                                        label: Text(
                                            code == 'ALL' ? 'Todas' : code),
                                        selected: _mapRouteFilter == code,
                                        selectedColor: MobusColors.red
                                            .withValues(alpha: 0.2),
                                        onSelected: (_) => setState(
                                            () => _mapRouteFilter = code),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 8),
                                LiveRouteMap(
                                  routes: routes,
                                  trips: trips,
                                  focusRouteCode: _mapRouteFilter == 'ALL'
                                      ? null
                                      : _mapRouteFilter,
                                  filterBusesToRoute: _mapRouteFilter != 'ALL',
                                  height: 290,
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

  // ---- Tab 2: Contract Requests + School Change Requests ----

  Widget _buildRequestsTab(MobusFirebaseService service) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: service.contractRequestsStream(),
      builder: (context, cSnap) {
        final contractReqs = cSnap.data ?? [];
        return StreamBuilder<List<TransportChangeRequestModel>>(
          stream: service.changeRequestsStream(),
          builder: (context, sSnap) {
            final schoolReqs = sSnap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Pedidos de Contrato (${contractReqs.length})',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (contractReqs.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Sem pedidos de contrato pendentes.',
                          style: TextStyle(color: Colors.grey)),
                    ),
                  )
                else
                  ...contractReqs.map((req) {
                    final id = (req['id'] as num?)?.toInt() ?? 0;
                    final st = (req['status'] ?? 'request_received').toString();
                    final color = _statusColor(st);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(
                          '${req['schoolName']} (${req['referenceCode']})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${req['municipality']} · ${req['busesRequested']} autocarros · ${req['studentsEstimate']} alunos\nEstado: ${_contractStatusLabel(st)}',
                        ),
                        isThreeLine: true,
                        leading: Icon(Icons.assignment_rounded, color: color),
                        trailing: PopupMenuButton<String>(
                          onSelected: (status) async {
                            try {
                              await service.updateContractRequestStatus(
                                  id, status);
                              _showSnack('Estado do contrato atualizado.');
                            } catch (e) {
                              _showSnack('Erro: $e', isError: true);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'under_review',
                                child: Text('Em análise')),
                            PopupMenuItem(
                                value: 'proposal_sent',
                                child: Text('Proposta enviada')),
                            PopupMenuItem(
                                value: 'accepted', child: Text('Aprovar')),
                            PopupMenuItem(
                                value: 'rejected', child: Text('Recusar')),
                          ],
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 20),
                Text(
                  'Pedidos das Escolas (${schoolReqs.length})',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (schoolReqs.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Sem pedidos de alteração escolar.',
                          style: TextStyle(color: Colors.grey)),
                    ),
                  )
                else
                  ...schoolReqs.map((r) {
                    final color = _statusColor(r.status);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: Icon(Icons.swap_horiz_rounded, color: color),
                        title: Text(
                          r.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${r.typeLabel} · Escola #${r.schoolId}\n${r.details}\nEstado: ${r.statusLabel}',
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          onSelected: (next) =>
                              _showReviewChangeRequestDialog(service, r, next),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'under_review',
                                child: Text('Em análise')),
                            PopupMenuItem(
                                value: 'approved', child: Text('Aprovar')),
                            PopupMenuItem(
                                value: 'rejected', child: Text('Recusar')),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            );
          },
        );
      },
    );
  }

  // ---- Tab 3: Incidents ----

  Widget _buildIncidentsTab(MobusFirebaseService service) {
    return StreamBuilder<List<IncidentModel>>(
      stream: service.incidentsStream(),
      builder: (context, snap) {
        final all = snap.data ?? [];
        final items = all.where((inc) {
          switch (_incidentFilter) {
            case 'open':
              return inc.status != 'resolved' && inc.status != 'closed';
            case 'critical':
              return inc.severity == 'critical' || inc.severity == 'high';
            case 'resolved':
              return inc.status == 'resolved' || inc.status == 'closed';
            default:
              return true;
          }
        }).toList();

        return Column(
          children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: [
                  ('open', 'Abertas'),
                  ('critical', 'Críticas/Alta'),
                  ('resolved', 'Resolvidas'),
                  ('all', 'Todas'),
                ].map((f) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f.$2),
                      selected: _incidentFilter == f.$1,
                      selectedColor: MobusColors.red.withValues(alpha: 0.2),
                      onSelected: (_) =>
                          setState(() => _incidentFilter = f.$1),
                    ),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Text('Sem ocorrências para este filtro.',
                          style: TextStyle(color: Colors.grey)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final inc = items[i];
                        final color = _statusColor(
                            inc.status == 'new' ? inc.severity : inc.status);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: Icon(Icons.warning_amber_rounded,
                                color: color),
                            title: Text(
                              '${inc.category} · ${inc.routeCode ?? '—'}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${inc.description}\n${inc.reporterName} · Estado: ${_incidentStatusLabel(inc.status)}',
                            ),
                            isThreeLine: true,
                            trailing: PopupMenuButton<String>(
                              onSelected: (next) =>
                                  _showResolveIncidentDialog(
                                      service, inc, next),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: 'acknowledged',
                                    child: Text('Reconhecer')),
                                PopupMenuItem(
                                    value: 'in_progress',
                                    child: Text('Em tratamento')),
                                PopupMenuItem(
                                    value: 'resolved',
                                    child: Text('Resolver')),
                                PopupMenuItem(
                                    value: 'closed', child: Text('Encerrar')),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  // ---- Tab 4: Finance & Pricing Config ----

  Widget _buildFinanceTab(MobusFirebaseService service) {
    return StreamBuilder<PricingConfigModel>(
      stream: service.pricingStream(),
      builder: (context, pSnap) {
        final pricing = pSnap.data ?? const PricingConfigModel();
        return StreamBuilder<List<InvoiceModel>>(
          stream: service.invoicesStream(),
          builder: (context, snap) {
            final all = snap.data ?? [];
            final confirmedSum = all
                .where((i) => i.isConfirmed)
                .fold<int>(0, (s, i) => s + i.amountAoa);
            final pendingSum = all
                .where((i) => !i.isConfirmed)
                .fold<int>(0, (s, i) => s + i.amountAoa);

            final items = all.where((inv) {
              if (_invoiceFilter == 'pending') return !inv.isConfirmed;
              if (_invoiceFilter == 'confirmed') return inv.isConfirmed;
              return true;
            }).toList();

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Tarifário Ativo & Multicaixa',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () =>
                                  _showPricingDialog(service, pricing),
                              icon: const Icon(Icons.edit_rounded, size: 16),
                              label: const Text('Editar'),
                            ),
                          ],
                        ),
                        Text(
                          'Aluno: ${_formatAoa(pricing.studentMonthlyFeeAoa)}/mês · Motorista: ${_formatAoa(pricing.driverMonthlyFeeAoa)}/mês',
                          style: const TextStyle(fontSize: 13),
                        ),
                        Text(
                          'IVA: ${pricing.ivaPercent}% · Entidade: ${pricing.multicaixaEntityCode} · NIF: ${pricing.companyNif}',
                          style:
                              const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _kpiCard('Recebido', _formatAoa(confirmedSum),
                          Icons.verified_rounded, MobusColors.ok),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _kpiCard('Pendente', _formatAoa(pendingSum),
                          Icons.hourglass_bottom_rounded, MobusColors.warn),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    ('all', 'Todas (${all.length})'),
                    ('pending', 'Pendentes'),
                    ('confirmed', 'Confirmadas'),
                  ].map((f) {
                    return ChoiceChip(
                      label: Text(f.$2),
                      selected: _invoiceFilter == f.$1,
                      selectedColor: MobusColors.red.withValues(alpha: 0.2),
                      onSelected: (_) => setState(() => _invoiceFilter = f.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Sem faturas para este filtro.',
                          style: TextStyle(color: Colors.grey)),
                    ),
                  )
                else
                  ...items.map((inv) => Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(
                            '${inv.invoiceNumber} · ${_formatAoa(inv.amountAoa)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${inv.studentName} · ${inv.isConfirmed ? 'Confirmada' : 'Pendente'}\nEnt: ${inv.paymentEntity ?? pricing.multicaixaEntityCode} · Ref: ${inv.paymentReferencePin ?? '—'}',
                          ),
                          isThreeLine: true,
                          trailing: !inv.isConfirmed
                              ? ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(92, 36),
                                    backgroundColor: MobusColors.ok,
                                  ),
                                  onPressed: () =>
                                      _confirmReconcileInvoice(service, inv),
                                  child: const Text('Confirmar'),
                                )
                              : const Icon(Icons.verified_rounded,
                                  color: MobusColors.ok),
                        ),
                      )),
              ],
            );
          },
        );
      },
    );
  }

  // ---- Tab 5: Schools & Fleet ----

  Widget _buildSchoolsAndFleetTab(MobusFirebaseService service) {
    return StreamBuilder<List<SchoolModel>>(
      stream: service.schoolsStream(),
      builder: (context, sSnap) {
        final schools = sSnap.data ?? [];
        return StreamBuilder<List<VehicleModel>>(
          stream: service.vehiclesStream(),
          builder: (context, vSnap) {
            final vehicles = vSnap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Escolas Parceiras (${schools.length})',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: MobusColors.red),
                      onPressed: () => _showAddSchoolDialog(service),
                      icon: const Icon(Icons.add_business_rounded, size: 18),
                      label: const Text('Nova Escola'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (schools.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Sem escolas registadas.',
                          style: TextStyle(color: Colors.grey)),
                    ),
                  )
                else
                  ...schools.map((s) {
                    final color = _statusColor(s.status);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading:
                            Icon(Icons.school_rounded, color: MobusColors.red),
                        title: Text(s.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${s.municipality}${s.contactPhone != null ? ' · ${s.contactPhone}' : ''}',
                        ),
                        trailing: Chip(
                          label: Text(
                            s.status,
                            style: TextStyle(fontSize: 11, color: color),
                          ),
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 18),
                Text(
                  'Frota Global (${vehicles.length})',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (vehicles.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Sem viaturas registadas.',
                          style: TextStyle(color: Colors.grey)),
                    ),
                  )
                else
                  ...vehicles.map((v) {
                    final color = _statusColor(v.status);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              MobusColors.red.withValues(alpha: 0.14),
                          child: Text(
                            '#${v.fleetNumber}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: MobusColors.red,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        title: Text(
                          '${v.plate} · ${v.routeCode ?? 'Sem rota'}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'Escola #${v.assignedSchoolId ?? '—'} · DNVT: ${v.dnvtStatus} · Seguro: ${v.insuranceStatus}',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (next) async {
                            try {
                              await service.updateVehicleStatus(
                                vehicleId: v.id,
                                status: next,
                              );
                              _showSnack('Estado da viatura atualizado.');
                            } catch (e) {
                              _showSnack('Erro: $e', isError: true);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'available', child: Text('Disponível')),
                            PopupMenuItem(
                                value: 'assigned', child: Text('Atribuída')),
                            PopupMenuItem(
                                value: 'maintenance',
                                child: Text('Manutenção')),
                            PopupMenuItem(
                                value: 'suspended', child: Text('Suspensa')),
                          ],
                          child: Chip(
                            label: Text(
                              v.statusLabel,
                              style: TextStyle(fontSize: 11, color: color),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            );
          },
        );
      },
    );
  }

  // ---- Tab 6: Users & Audit Logs ----

  Widget _buildUsersAndAuditTab(MobusFirebaseService service) {
    final isSuperAdmin =
        service.profile?.primaryRole == 'mobuss_super_admin';

    return StreamBuilder<List<SchoolModel>>(
      stream: service.schoolsStream(),
      builder: (context, sSnap) {
        final schools = sSnap.data ?? [];
        return StreamBuilder<List<UserProfileModel>>(
          stream: service.usersStream(),
          builder: (context, uSnap) {
            final users = uSnap.data ?? [];
            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: service.auditLogsStream(),
              builder: (context, aSnap) {
                final logs = aSnap.data ?? [];
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'Utilizadores (${users.length})',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    if (users.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Sem utilizadores visíveis.',
                              style: TextStyle(color: Colors.grey)),
                        ),
                      )
                    else
                      ...users.map((u) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: (u.active
                                        ? MobusColors.info
                                        : MobusColors.red)
                                    .withValues(alpha: 0.14),
                                child: Icon(
                                  Icons.person_rounded,
                                  color: u.active
                                      ? MobusColors.info
                                      : MobusColors.red,
                                ),
                              ),
                              title: Text(u.fullName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text('${u.email}\n${u.roleLabel}'),
                              isThreeLine: true,
                              trailing: isSuperAdmin
                                  ? IconButton(
                                      tooltip: 'Editar papel',
                                      icon: const Icon(
                                          Icons.admin_panel_settings_rounded,
                                          color: MobusColors.red),
                                      onPressed: () => _showEditUserRoleDialog(
                                          service, u, schools),
                                    )
                                  : null,
                            ),
                          )),
                    const SizedBox(height: 18),
                    Text(
                      'Registo de Auditoria (${logs.length})',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    if (logs.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Sem eventos de auditoria ainda.',
                              style: TextStyle(color: Colors.grey)),
                        ),
                      )
                    else
                      ...logs.map((l) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.history_rounded,
                                  size: 20, color: MobusColors.info),
                              title: Text(
                                (l['summary'] ?? l['action'] ?? '').toString(),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              subtitle: Text(
                                '${l['action'] ?? ''} · ${l['actorEmail'] ?? l['actorRole'] ?? ''}\n${(l['createdAt'] ?? '').toString().replaceAll('T', ' ').split('.').first}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              isThreeLine: true,
                            ),
                          )),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
