import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';

class LegalComplianceScreen extends StatefulWidget {
  final int initialTabIndex;
  const LegalComplianceScreen({super.key, this.initialTabIndex = 0});

  @override
  State<LegalComplianceScreen> createState() => _LegalComplianceScreenState();
}

class _LegalComplianceScreenState extends State<LegalComplianceScreen> {
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;
  bool _submitted = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitDeletion() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar Pedido de Eliminação'),
        content: const Text(
          'O seu pedido será registado e processado pela equipa MôBus em até 48 horas. '
          'Pretende continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: MobusColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      await context
          .read<MobusFirebaseService>()
          .submitAccountDeletionRequest(_reasonCtrl.text);
      if (!mounted) return;
      setState(() => _submitted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pedido registado. A equipa MôBus responderá em até 48 horas.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao registar pedido: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Privacidade & Termos'),
          bottom: const TabBar(
            labelColor: MobusColors.red,
            indicatorColor: MobusColors.red,
            tabs: [
              Tab(text: 'Privacidade'),
              Tab(text: 'Termos'),
              Tab(text: 'Eliminar Conta'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(20),
              children: const [
                Text(
                  'Política de Privacidade · MôBus Angola',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 12),
                Text(
                  'A MôBus recolhe apenas os dados estritamente necessários para operar o '
                  'transporte escolar seguro em Luanda: nome, contacto telefónico, rota, paragem, '
                  'registos de embarque/desembarque por PIN e telemetria GPS do autocarro em serviço.',
                ),
                SizedBox(height: 12),
                Text(
                  'Localização GPS',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'A aplicação do Encarregado não partilha a sua localização pessoal com terceiros. '
                  'A localização GPS é transmitida apenas pela aplicação do Motorista durante '
                  'viagens escolares ativas.',
                ),
                SizedBox(height: 12),
                Text(
                  'Segurança & Retenção',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'Os dados são protegidos no Firebase Authentication e Cloud Firestore com controlo '
                  'de acesso por perfil (Encarregado, Motorista, Escola e Administração MôBus).',
                ),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(20),
              children: const [
                Text(
                  'Termos de Serviço · MôBus',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 12),
                Text(
                  '1. As contas de acesso são provisionadas exclusivamente pela Administração MôBus '
                  'ou pela escola parceira contratada.',
                ),
                SizedBox(height: 10),
                Text(
                  '2. O PIN de 4 dígitos de embarque e entrega é pessoal e intransmissível. '
                  'Partilhe-o apenas com o motorista autorizado ou pessoa de confiança.',
                ),
                SizedBox(height: 10),
                Text(
                  '3. As ausências devem ser comunicadas antecipadamente na aplicação para evitar '
                  'atrasos nas restantes paragens da rota.',
                ),
                SizedBox(height: 10),
                Text(
                  '4. Os pagamentos mensais geram referência Multicaixa Express (Entidade + PIN) e '
                  'ficam pendentes até confirmação financeira.',
                ),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Eliminação de Conta e Dados',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pode solicitar a eliminação permanente da sua conta e dados pessoais associados '
                  'diretamente aqui. A equipa MôBus concluirá a verificação em até 48 horas úteis.',
                ),
                const SizedBox(height: 16),
                if (_submitted)
                  Card(
                    color: MobusColors.ok.withValues(alpha: 0.12),
                    child: const Padding(
                      padding: EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_rounded,
                              color: MobusColors.ok),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Pedido enviado com sucesso. Receberá confirmação pela Administração MôBus.',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  TextField(
                    controller: _reasonCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Motivo (opcional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _submitting ? null : _submitDeletion,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(
                      _submitting
                          ? 'A enviar pedido...'
                          : 'Solicitar Eliminação de Conta',
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
