import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';

class MobusQuickMessage {
  const MobusQuickMessage({
    required this.id,
    required this.fromDriver,
    required this.senderName,
    required this.text,
    required this.time,
  });

  final String id;
  final bool fromDriver;
  final String senderName;
  final String text;
  final String time;
}

Future<void> showMobusSosSheet({
  required BuildContext context,
  required MobusFirebaseService service,
  bool darkMode = true,
  String? routeCode,
  int? tripId,
  required String roleLabel,
}) async {
  const options = [
    ('mechanical_breakdown', 'Avaria Mecânica', 'Autocarro imobilizado na via',
        Icons.build_rounded),
    ('accident', 'Acidente / Colisão', 'Enviar apoio imediato ao local',
        Icons.car_crash_rounded),
    ('medical', 'Emergência Médica', 'Prioridade máxima com ambulância',
        Icons.medical_services_rounded),
    ('security', 'Situação de Segurança', 'Risco ou incidente na rota',
        Icons.shield_rounded),
  ];

  String selectedCat = options.first.$1;
  String selectedLabel = options.first.$2;
  bool sending = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final bg = darkMode ? MobusColors.surfaceDark : Colors.white;
        final fg = darkMode ? Colors.white : MobusColors.paperInk;
        final dim = darkMode ? MobusColors.dim : const Color(0xFF71717A);
        final border = darkMode ? MobusColors.borderDark : MobusColors.line;

        return Container(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: border)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: MobusColors.red.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.warning_rounded,
                          color: MobusColors.red, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Emergência SOS MôBus',
                            style: MobusTheme.display(size: 17, color: fg),
                          ),
                          Text(
                            'Alerta prioritário para a Central em Luanda',
                            style: TextStyle(fontSize: 11, color: dim),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: Icon(Icons.close_rounded, color: dim),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...options.map((opt) {
                  final active = selectedCat == opt.$1;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setSheet(() {
                        selectedCat = opt.$1;
                        selectedLabel = opt.$2;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: active
                              ? MobusColors.red.withValues(alpha: 0.12)
                              : (darkMode
                                  ? MobusColors.bgDark
                                  : MobusColors.bgLight),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: active ? MobusColors.red : border,
                            width: active ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(opt.$4,
                                color: active ? MobusColors.red : dim,
                                size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.$2,
                                    style: TextStyle(
                                      color: fg,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    opt.$3,
                                    style: TextStyle(color: dim, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            if (active)
                              const Icon(Icons.check_circle_rounded,
                                  color: MobusColors.red, size: 20),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MobusColors.red,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: sending
                      ? null
                      : () async {
                          setSheet(() => sending = true);
                          try {
                            await service.createIncident(
                              category: selectedCat,
                              severity: 'critical',
                              description:
                                  'SOS [$roleLabel]: $selectedLabel acionado na app móvel.',
                              routeCode: routeCode,
                              tripId: tripId,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  backgroundColor: MobusColors.red,
                                  content: Text(
                                    'SOS enviado: $selectedLabel — Central MôBus notificada.',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            setSheet(() => sending = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Erro ao enviar SOS: $e')),
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.sos_rounded),
                  label: Text(
                    sending ? 'A ENVIAR SOS...' : 'CONFIRMAR ALERTA SOS',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<void> showMobusWalkieTalkieSheet({
  required BuildContext context,
  required bool darkMode,
  required bool isDriver,
  required String partnerLabel,
  required List<MobusQuickMessage> messages,
  required ValueChanged<String> onSend,
}) async {
  final presets = isDriver
      ? const [
          'Já cheguei à paragem.',
          'Aguardando 2 minutos.',
          'Trânsito congestionado na via (+5 min).',
          'Chegámos à escola em segurança.',
        ]
      : const [
          'Já estamos na paragem à espera.',
          'A descer do prédio agora.',
          'Recebemos a criança, obrigado!',
          'O educando vai com a tia hoje.',
        ];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final bg = darkMode ? MobusColors.surfaceDark : Colors.white;
      final fg = darkMode ? Colors.white : MobusColors.paperInk;
      final dim = darkMode ? MobusColors.dim : const Color(0xFF71717A);
      final border = darkMode ? MobusColors.borderDark : MobusColors.line;

      return Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.78,
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: border)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: MobusColors.red.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.radio_rounded,
                        color: MobusColors.red, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Walkie-Talkie MôBus',
                          style: MobusTheme.display(size: 16, color: fg),
                        ),
                        Text(
                          partnerLabel,
                          style: TextStyle(fontSize: 11, color: dim),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(Icons.close_rounded, color: dim),
                  ),
                ],
              ),
              Divider(color: border),
              Flexible(
                child: messages.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          'Sem mensagens ainda. Toque numa mensagem rápida abaixo para comunicar instantaneamente.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: dim, fontSize: 12),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        itemCount: messages.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final m = messages[i];
                          final isMe = m.fromDriver == isDriver;
                          return Column(
                            crossAxisAlignment: isMe
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${m.senderName} · ${m.time}',
                                style: TextStyle(fontSize: 10, color: dim),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 280),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 9),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? MobusColors.red
                                      : (darkMode
                                          ? MobusColors.bgDark
                                          : const Color(0xFFF4F4F5)),
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(16),
                                    topRight: const Radius.circular(16),
                                    bottomLeft: Radius.circular(isMe ? 16 : 4),
                                    bottomRight: Radius.circular(isMe ? 4 : 16),
                                  ),
                                  border: !isMe && darkMode
                                      ? Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.10))
                                      : null,
                                ),
                                child: Text(
                                  m.text,
                                  style: TextStyle(
                                    color: isMe ? Colors.white : fg,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              Divider(color: border),
              const SizedBox(height: 8),
              Text(
                'ENVIAR MENSAGEM PRÉ-DEFINIDA COM 1 TOQUE:',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: dim,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: presets
                    .map(
                      (p) => ActionChip(
                        backgroundColor: MobusColors.red,
                        side: BorderSide.none,
                        labelStyle: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                        label: Text(p),
                        onPressed: () {
                          onSend(p);
                          Navigator.pop(ctx);
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> showMobusAttendanceSheet({
  required BuildContext context,
  required List<StudentModel> students,
  required String routeCode,
  required String routeName,
}) async {
  final boarded = students
      .where((s) =>
          s.currentJourneyState == 'boarded' ||
          s.currentJourneyState == 'in_transit')
      .length;
  final handedOver =
      students.where((s) => s.currentJourneyState == 'handed_over').length;
  final absent =
      students.where((s) => s.currentJourneyState == 'absent').length;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: const BoxDecoration(
        color: MobusColors.surfaceDark,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: MobusColors.borderDark)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.assignment_turned_in_rounded,
                    color: MobusColors.red),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pauta Diária · $routeCode',
                        style: MobusTheme.display(
                            size: 16, color: Colors.white),
                      ),
                      Text(
                        routeName,
                        style: const TextStyle(
                            fontSize: 11, color: MobusColors.dim),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: MobusColors.dim),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _statPill('Total', students.length, Colors.white),
                const SizedBox(width: 6),
                _statPill('A bordo', boarded, MobusColors.info),
                const SizedBox(width: 6),
                _statPill('Entregues', handedOver, MobusColors.ok),
                const SizedBox(width: 6),
                _statPill('Ausentes', absent, MobusColors.red),
              ],
            ),
            const SizedBox(height: 14),
            Flexible(
              child: students.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Sem alunos atribuídos a esta rota.',
                          style: TextStyle(color: MobusColors.dim),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: students.length,
                      separatorBuilder: (_, __) => const Divider(
                        color: MobusColors.borderDark,
                        height: 1,
                      ),
                      itemBuilder: (_, i) {
                        final s = students[i];
                        final badgeColor =
                            s.currentJourneyState == 'handed_over'
                                ? MobusColors.ok
                                : (s.currentJourneyState == 'boarded' ||
                                        s.currentJourneyState == 'in_transit')
                                    ? MobusColors.info
                                    : s.currentJourneyState == 'absent'
                                        ? MobusColors.red
                                        : MobusColors.dim;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.fullName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${s.stopName} · ${s.guardianName}',
                                      style: const TextStyle(
                                        color: MobusColors.dim,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  s.journeyStateLabel,
                                  style: TextStyle(
                                    color: badgeColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _statPill(String label, int value, Color color) {
  return Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: MobusColors.bgDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MobusColors.borderDark),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: MobusColors.dim, fontSize: 10),
          ),
        ],
      ),
    ),
  );
}

Future<void> showMobusVehicleDocsSheet({
  required BuildContext context,
  required VehicleModel? vehicle,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      decoration: const BoxDecoration(
        color: MobusColors.surfaceDark,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: MobusColors.borderDark)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.description_rounded, color: MobusColors.red),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Documentos da Viatura',
                    style: MobusTheme.display(size: 16, color: Colors.white),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: MobusColors.dim),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (vehicle == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Nenhuma viatura atribuída à sua viagem.',
                  style: TextStyle(color: MobusColors.dim, fontSize: 13),
                ),
              )
            else ...[
              _docRow('Autocarro / Matrícula',
                  '#${vehicle.fleetNumber} · ${vehicle.plate}'),
              _docRow('Lotação', '${vehicle.capacity} lugares'),
              _docRow('Combustível', '${vehicle.fuelPercent}%'),
              _docRow('Inspeção DNVT',
                  '${vehicle.dnvtExpiry ?? 'Em vigor'} (${vehicle.dnvtStatus == 'valid' ? 'Válido' : 'Rever'})'),
              _docRow('Seguradora',
                  '${vehicle.insuranceProvider ?? 'Ativo'} (${vehicle.insuranceStatus == 'valid' ? 'Válido' : 'Rever'})'),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget _docRow(String label, String value) {
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: MobusColors.bgDark,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: MobusColors.borderDark),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: const TextStyle(color: MobusColors.dim, fontSize: 12)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

Future<void> showMobusShareTripSheet({
  required BuildContext context,
  required String studentName,
  required String routeCode,
  required String busLabel,
  required String driverName,
  required String stopName,
}) async {
  final msg =
      'MôBus ao Vivo · $studentName está na rota $routeCode ($busLabel), '
      'motorista $driverName. Paragem: $stopName.';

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
                const Icon(Icons.share_rounded, color: MobusColors.red),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Partilhar Viagem ao Vivo',
                    style: MobusTheme.display(
                        size: 16, color: MobusColors.paperInk),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: MobusColors.bgLight,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: MobusColors.line),
              ),
              child: Text(
                msg,
                style: const TextStyle(
                  fontSize: 12,
                  color: MobusColors.paperInk,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: msg));
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Resumo copiado para partilha.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copiar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                    ),
                    onPressed: () async {
                      final uri = Uri.parse(
                        'https://wa.me/?text=${Uri.encodeComponent(msg)}',
                      );
                      await launchUrl(uri,
                          mode: LaunchMode.externalApplication);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.chat_rounded, size: 16),
                    label: const Text('WhatsApp'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
