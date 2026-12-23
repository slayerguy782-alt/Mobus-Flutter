import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import 'legal_compliance_screen.dart';

class OwnerHomeScreen extends StatefulWidget {
  const OwnerHomeScreen({super.key});

  @override
  State<OwnerHomeScreen> createState() => _OwnerHomeScreenState();
}

class _OwnerHomeScreenState extends State<OwnerHomeScreen> {
  final _reportCtrl = TextEditingController();
  bool _sending = false;
  final _aoaFmt = NumberFormat('#,##0', 'en_US');

  @override
  void dispose() {
    _reportCtrl.dispose();
    super.dispose();
  }

  String _formatAoa(num value) =>
      '${_aoaFmt.format(value).replaceAll(',', ' ')} Kz';

  Future<void> _sendReport() async {
    final text = _reportCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await context.read<MobusFirebaseService>().createIncident(
            category: 'breakdown',
            severity: 'medium',
            description: '[Parceiro Frota] $text',
          );
      if (!mounted) return;
      _reportCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Comunicação enviada à Gestão de Frota MôBus.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao enviar: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<MobusFirebaseService>();

    return StreamBuilder<Map<String, dynamic>?>(
      stream: service.myOwnerProfileStream(),
      builder: (context, ownerSnap) {
        final owner = ownerSnap.data;
        final monthlyPerVehicle =
            (owner?['monthlySettlementAoa'] as num?)?.toInt() ?? 0;

        return StreamBuilder<List<VehicleModel>>(
          stream: service.myOwnerVehiclesStream(),
          builder: (context, vehSnap) {
            final vehicles = vehSnap.data ?? [];
            final activeCount = vehicles
                .where((v) =>
                    v.status == 'assigned' ||
                    v.status == 'on_trip' ||
                    v.status == 'available')
                .length;
            final dnvtValid =
                vehicles.where((v) => v.dnvtStatus == 'valid').length;
            final totalSettlement = monthlyPerVehicle * vehicles.length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.verified_user_rounded,
                                color: MobusColors.ok),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                (owner?['fullName'] ??
                                        service.profile?.fullName ??
                                        'Parceiro MôBus')
                                    .toString(),
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Chip(
                              label: Text(
                                owner?['verificationStatus'] == 'verified'
                                    ? 'Verificado'
                                    : 'Em revisão',
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'NIF: ${owner?['nif'] ?? 'A atualizar'} · Tel: ${owner?['phone'] ?? service.profile?.phone ?? '—'}',
                          style:
                              const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _OwnerKpi(
                        label: 'Viaturas',
                        value: '${vehicles.length}',
                        sub: '$activeCount ativas',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _OwnerKpi(
                        label: 'DNVT Válido',
                        value: '$dnvtValid/${vehicles.length}',
                        sub: 'Conformidade',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _OwnerKpi(
                  label: 'Liquidação Mensal Estimada',
                  value: _formatAoa(totalSettlement),
                  sub: owner?['settlementModel'] == 'per_trip'
                      ? 'Modelo por viagem'
                      : 'Mensalidade fixa por viatura',
                  highlight: true,
                ),
                const SizedBox(height: 20),
                const Text(
                  'As Minhas Viaturas',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (vehicles.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Nenhuma viatura associada ao seu perfil ainda. '
                        'A Gestão de Frota MôBus pode alocar os seus autocarros no painel Admin.',
                      ),
                    ),
                  )
                else
                  ...vehicles.map(
                    (v) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Autocarro ${v.fleetNumber} · ${v.plate}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15),
                                  ),
                                ),
                                Chip(label: Text(v.status)),
                              ],
                            ),
                            Text(
                              'Rota: ${v.routeCode ?? '—'} · Lotação: ${v.capacity} lugares · Combustível: ${v.fuelPercent}%',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              runSpacing: 6,
                              children: [
                                Text(
                                  'DNVT: ${v.dnvtStatus == 'valid' ? 'Válida' : v.dnvtStatus}${v.dnvtExpiry != null ? ' (${v.dnvtExpiry})' : ''}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: v.dnvtStatus == 'valid'
                                        ? MobusColors.ok
                                        : MobusColors.warn,
                                  ),
                                ),
                                Text(
                                  'Seguro: ${v.insuranceProvider ?? 'ENSA'} (${v.insuranceStatus == 'valid' || v.insuranceStatus == 'active' ? 'Válido' : 'Pendente'})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Comunicar Manutenção / Ocorrência',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _reportCtrl,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            hintText:
                                'Ex: Pedido de revisão preventiva ou alteração de motorista...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton(
                          onPressed: _sending ? null : _sendReport,
                          child: Text(
                            _sending ? 'A enviar...' : 'Enviar à Central',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LegalComplianceScreen(),
                      ),
                    );
                  },
                  child: const Text('Privacidade · Termos · Eliminar Conta'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _OwnerKpi extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final bool highlight;

  const _OwnerKpi({
    required this.label,
    required this.value,
    required this.sub,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: highlight ? MobusColors.red : null,
              ),
            ),
            Text(sub, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
