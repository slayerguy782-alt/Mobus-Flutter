import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/mobus_models.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/live_route_map.dart';
import '../widgets/mobus_avatar.dart';

class SchoolPortalScreen extends StatefulWidget {
  const SchoolPortalScreen({super.key});

  @override
  State<SchoolPortalScreen> createState() => _SchoolPortalScreenState();
}

class _SchoolPortalScreenState extends State<SchoolPortalScreen> {
  int? _selectedSchoolId;
  String _studentQuery = '';
  String _studentRouteFilter = 'ALL';
  final Set<int> _revealedPins = {};
  final ImagePicker _imagePicker = ImagePicker();

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? MobusColors.redDark : MobusColors.bgDark,
      ),
    );
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      _showSnack('Não foi possível abrir o marcador para $phone.', isError: true);
    }
  }

  Future<void> _openWhatsApp(String phone, String message) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    final normalized = digits.startsWith('244') ? digits : '244$digits';
    final uri = Uri.https(
      'wa.me',
      '/$normalized',
      {'text': message},
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showSnack('WhatsApp não disponível neste dispositivo.', isError: true);
    }
  }

  // ---- Dialogs ----

  Widget _buildDialogPhotoPicker({
    required String label,
    required String name,
    required String? photoUrl,
    required bool picking,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    final hasPhoto = (photoUrl ?? '').trim().isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F4F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4E4E7)),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              MobusAvatar(
                photoUrl: photoUrl,
                name: name.isEmpty ? label : name,
                size: 52,
                backgroundColor: const Color(0xFF18181B),
                foregroundColor: Colors.white,
                fallbackIcon: name.trim().isEmpty ? Icons.person_rounded : null,
              ),
              Positioned(
                bottom: -2,
                right: -2,
                child: InkWell(
                  onTap: picking ? null : onPick,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: MobusColors.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: const Icon(Icons.camera_alt_rounded,
                        size: 11, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF09090B),
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: Colors.white,
                      ),
                      onPressed: picking ? null : onPick,
                      icon: const Icon(Icons.photo_library_outlined,
                          size: 14, color: Color(0xFF09090B)),
                      label: Text(
                        picking
                            ? 'A carregar...'
                            : (hasPhoto ? 'Alterar' : 'Carregar'),
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF09090B)),
                      ),
                    ),
                    if (hasPhoto)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: picking ? null : onClear,
                        child: const Text(
                          'Remover',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: MobusColors.red),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddStudentDialog(
    MobusFirebaseService service,
    int schoolId,
    List<RouteModel> routes,
  ) async {
    final nameCtrl = TextEditingController();
    final stopCtrl = TextEditingController();
    final guardianCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: '+244 9');
    final emailCtrl = TextEditingController();
    String selectedRoute =
        routes.isNotEmpty ? routes.first.code : 'ROTA-A';
    String? photoUrl;
    bool pickingPhoto = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Adicionar Aluno'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDialogPhotoPicker(
                  label: 'Fotografia do Aluno (opcional)',
                  name: nameCtrl.text,
                  photoUrl: photoUrl,
                  picking: pickingPhoto,
                  onPick: () async {
                    try {
                      setDialog(() => pickingPhoto = true);
                      final url =
                          await pickAndCompressAvatarDataUrl(_imagePicker);
                      if (url != null) setDialog(() => photoUrl = url);
                    } catch (e) {
                      _showSnack('Erro ao carregar foto: $e', isError: true);
                    } finally {
                      setDialog(() => pickingPhoto = false);
                    }
                  },
                  onClear: () => setDialog(() => photoUrl = null),
                ),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setDialog(() {}),
                  decoration: const InputDecoration(labelText: 'Nome do Aluno *'),
                ),
                const SizedBox(height: 8),
                if (routes.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedRoute,
                    decoration: const InputDecoration(labelText: 'Rota'),
                    items: routes
                        .map((r) => DropdownMenuItem(
                              value: r.code,
                              child: Text('${r.code} · ${r.name}',
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialog(() => selectedRoute = v);
                    },
                  )
                else
                  TextField(
                    onChanged: (v) => selectedRoute = v.trim().toUpperCase(),
                    decoration: const InputDecoration(
                      labelText: 'Código da Rota',
                      hintText: 'ROTA-A',
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: stopCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Paragem *',
                    hintText: 'Ex: Mutamba, Largo do Kinaxixi',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: guardianCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Nome do Encarregado *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'Telefone Encarregado'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail Encarregado (opcional)',
                  ),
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
                      if (nameCtrl.text.trim().isEmpty) {
                        _showSnack('Indique o nome do aluno.', isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        final pin = await service.addStudent(
                          schoolId: schoolId,
                          fullName: nameCtrl.text,
                          routeCode: selectedRoute,
                          stopName: stopCtrl.text.trim().isEmpty
                              ? 'Mutamba'
                              : stopCtrl.text,
                          guardianName: guardianCtrl.text.trim().isEmpty
                              ? 'Encarregado'
                              : guardianCtrl.text,
                          guardianPhone: phoneCtrl.text,
                          guardianEmail: emailCtrl.text,
                          photoUrl: photoUrl,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Aluno registado! PIN inicial: $pin');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao criar aluno: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    stopCtrl.dispose();
    guardianCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
  }

  Future<void> _showEditStudentDialog(
    MobusFirebaseService service,
    StudentModel student,
    List<RouteModel> routes,
  ) async {
    final nameCtrl = TextEditingController(text: student.fullName);
    final stopCtrl = TextEditingController(text: student.stopName);
    final guardianCtrl = TextEditingController(text: student.guardianName);
    final phoneCtrl = TextEditingController(text: student.guardianPhone);
    final emailCtrl = TextEditingController(text: student.guardianEmail ?? '');
    final routeCodes = routes.map((r) => r.code).toSet();
    String selectedRoute = student.routeCode;
    if (routeCodes.isNotEmpty && !routeCodes.contains(selectedRoute)) {
      selectedRoute = routes.first.code;
    }
    final routeCtrl = TextEditingController(text: selectedRoute);
    String? photoUrl = student.photoUrl;
    bool photoChanged = false;
    bool pickingPhoto = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Editar Aluno · ${student.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDialogPhotoPicker(
                  label: 'Fotografia do Aluno',
                  name: nameCtrl.text,
                  photoUrl: photoUrl,
                  picking: pickingPhoto,
                  onPick: () async {
                    try {
                      setDialog(() => pickingPhoto = true);
                      final url =
                          await pickAndCompressAvatarDataUrl(_imagePicker);
                      if (url != null) {
                        setDialog(() {
                          photoUrl = url;
                          photoChanged = true;
                        });
                      }
                    } catch (e) {
                      _showSnack('Erro ao carregar foto: $e', isError: true);
                    } finally {
                      setDialog(() => pickingPhoto = false);
                    }
                  },
                  onClear: () => setDialog(() {
                    photoUrl = null;
                    photoChanged = true;
                  }),
                ),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setDialog(() {}),
                  decoration: const InputDecoration(labelText: 'Nome do Aluno *'),
                ),
                const SizedBox(height: 8),
                if (routes.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedRoute,
                    decoration: const InputDecoration(labelText: 'Rota'),
                    items: routes
                        .map((r) => DropdownMenuItem(
                              value: r.code,
                              child: Text('${r.code} · ${r.name}',
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialog(() => selectedRoute = v);
                    },
                  )
                else
                  TextField(
                    controller: routeCtrl,
                    onChanged: (v) => selectedRoute = v.trim().toUpperCase(),
                    decoration: const InputDecoration(labelText: 'Código da Rota'),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: stopCtrl,
                  decoration: const InputDecoration(labelText: 'Paragem *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: guardianCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration:
                      const InputDecoration(labelText: 'Nome do Encarregado'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'Telefone Encarregado'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail Encarregado (opcional)',
                  ),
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
                      if (nameCtrl.text.trim().isEmpty) {
                        _showSnack('Indique o nome do aluno.', isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.updateStudent(
                          studentId: student.id,
                          fullName: nameCtrl.text,
                          routeCode: selectedRoute,
                          stopName: stopCtrl.text,
                          guardianName: guardianCtrl.text,
                          guardianPhone: phoneCtrl.text,
                          guardianEmail: emailCtrl.text,
                          photoUrl: photoUrl,
                          updatePhoto: photoChanged,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Dados do aluno atualizados.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao atualizar aluno: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    stopCtrl.dispose();
    guardianCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    routeCtrl.dispose();
  }

  Future<void> _showLinkGuardianDialog(
    MobusFirebaseService service,
    StudentModel student,
  ) async {
    final nameCtrl = TextEditingController(text: student.guardianName);
    final phoneCtrl = TextEditingController(text: student.guardianPhone);
    final emailCtrl = TextEditingController(text: student.guardianEmail ?? '');
    final uidCtrl = TextEditingController();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Vincular Encarregado · ${student.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nome completo'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefone'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'E-mail'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: uidCtrl,
                  decoration: const InputDecoration(
                    labelText: 'UID Firebase (opcional)',
                    helperText: 'Deixe vazio para manter a ligação atual.',
                  ),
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
                      if (emailCtrl.text.trim().isEmpty) {
                        _showSnack('Indique o e-mail do encarregado.',
                            isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.linkStudentGuardian(
                          studentId: student.id,
                          guardianName: nameCtrl.text,
                          guardianPhone: phoneCtrl.text,
                          guardianEmail: emailCtrl.text,
                          guardianUid: uidCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Dados do encarregado atualizados.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao vincular: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    uidCtrl.dispose();
  }

  Future<void> _confirmRotatePin(
    MobusFirebaseService service,
    StudentModel student,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gerar Novo PIN?'),
        content: Text(
          'O PIN atual de ${student.fullName} será substituído imediatamente. '
          'Partilhe o novo código apenas com o encarregado autorizado.',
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
    if (confirmed != true) return;
    try {
      final newPin = await service.rotateStudentPin(student.id);
      if (mounted) {
        setState(() => _revealedPins.add(student.id));
      }
      _showSnack('Novo PIN de ${student.fullName}: $newPin');
    } catch (e) {
      _showSnack('Erro ao gerar PIN: $e', isError: true);
    }
  }

  Future<void> _showAddDriverDialog(
    MobusFirebaseService service,
    int schoolId,
  ) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: '+244 9');
    final licenceCtrl = TextEditingController();
    final categoryCtrl =
        TextEditingController(text: 'Pesados Profissional D');
    final expiryCtrl = TextEditingController(text: '2028-12-31');
    String? photoUrl;
    bool pickingPhoto = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Adicionar Motorista'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDialogPhotoPicker(
                  label: 'Fotografia do Motorista (opcional)',
                  name: nameCtrl.text,
                  photoUrl: photoUrl,
                  picking: pickingPhoto,
                  onPick: () async {
                    try {
                      setDialog(() => pickingPhoto = true);
                      final url =
                          await pickAndCompressAvatarDataUrl(_imagePicker);
                      if (url != null) setDialog(() => photoUrl = url);
                    } catch (e) {
                      _showSnack('Erro ao carregar foto: $e', isError: true);
                    } finally {
                      setDialog(() => pickingPhoto = false);
                    }
                  },
                  onClear: () => setDialog(() => photoUrl = null),
                ),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setDialog(() {}),
                  decoration: const InputDecoration(labelText: 'Nome completo *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefone *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: licenceCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Número da Carta *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: categoryCtrl,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: expiryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Validade da Carta (AAAA-MM-DD)',
                  ),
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
                          licenceCtrl.text.trim().isEmpty) {
                        _showSnack('Preencha o nome e o número da carta.',
                            isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.addDriver(
                          schoolId: schoolId,
                          fullName: nameCtrl.text,
                          phone: phoneCtrl.text,
                          licenceNumber: licenceCtrl.text,
                          licenceCategory: categoryCtrl.text,
                          licenceExpiry: expiryCtrl.text,
                          photoUrl: photoUrl,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Motorista adicionado com sucesso.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao criar motorista: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    phoneCtrl.dispose();
    licenceCtrl.dispose();
    categoryCtrl.dispose();
    expiryCtrl.dispose();
  }

  Future<void> _showEditDriverDialog(
    MobusFirebaseService service,
    DriverModel driver,
  ) async {
    final nameCtrl = TextEditingController(text: driver.fullName);
    final phoneCtrl = TextEditingController(text: driver.phone);
    final licenceCtrl = TextEditingController(text: driver.licenceNumber);
    final categoryCtrl = TextEditingController(text: driver.licenceCategory);
    final expiryCtrl =
        TextEditingController(text: driver.licenceExpiry ?? '2028-12-31');
    String? photoUrl = driver.photoUrl;
    bool photoChanged = false;
    bool pickingPhoto = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Editar Motorista · ${driver.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDialogPhotoPicker(
                  label: 'Fotografia do Motorista',
                  name: nameCtrl.text,
                  photoUrl: photoUrl,
                  picking: pickingPhoto,
                  onPick: () async {
                    try {
                      setDialog(() => pickingPhoto = true);
                      final url =
                          await pickAndCompressAvatarDataUrl(_imagePicker);
                      if (url != null) {
                        setDialog(() {
                          photoUrl = url;
                          photoChanged = true;
                        });
                      }
                    } catch (e) {
                      _showSnack('Erro ao carregar foto: $e', isError: true);
                    } finally {
                      setDialog(() => pickingPhoto = false);
                    }
                  },
                  onClear: () => setDialog(() {
                    photoUrl = null;
                    photoChanged = true;
                  }),
                ),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setDialog(() {}),
                  decoration: const InputDecoration(labelText: 'Nome completo *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefone *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: licenceCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Número da Carta *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: categoryCtrl,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: expiryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Validade da Carta (AAAA-MM-DD)',
                  ),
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
                          licenceCtrl.text.trim().isEmpty) {
                        _showSnack('Preencha o nome e o número da carta.',
                            isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.updateDriver(
                          driverId: driver.id,
                          fullName: nameCtrl.text,
                          phone: phoneCtrl.text,
                          licenceNumber: licenceCtrl.text,
                          licenceCategory: categoryCtrl.text,
                          licenceExpiry: expiryCtrl.text,
                          photoUrl: photoUrl,
                          updatePhoto: photoChanged,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Motorista atualizado com sucesso.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao atualizar motorista: $e',
                            isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    phoneCtrl.dispose();
    licenceCtrl.dispose();
    categoryCtrl.dispose();
    expiryCtrl.dispose();
  }

  Future<void> _showAddVehicleDialog(
    MobusFirebaseService service,
    int schoolId,
    List<RouteModel> routes,
    List<DriverModel> drivers,
  ) async {
    final fleetCtrl = TextEditingController();
    final plateCtrl = TextEditingController();
    final capacityCtrl = TextEditingController(text: '22');
    final insuranceCtrl =
        TextEditingController(text: 'ENSA Seguros de Angola');
    final dnvtCtrl = TextEditingController(text: '2028-06-30');
    String selectedRoute = routes.isNotEmpty ? routes.first.code : 'ROTA-A';
    int? selectedDriverId;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Adicionar Viatura Escolar'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: fleetCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'N.º Frota *',
                    hintText: 'Ex: 14',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: plateCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Matrícula *',
                    hintText: 'Ex: LD-42-18-AB',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: capacityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Lotação'),
                ),
                const SizedBox(height: 8),
                if (routes.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedRoute,
                    decoration: const InputDecoration(labelText: 'Rota'),
                    items: routes
                        .map((r) => DropdownMenuItem(
                              value: r.code,
                              child: Text('${r.code} · ${r.name}',
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialog(() => selectedRoute = v);
                    },
                  ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: selectedDriverId,
                  decoration:
                      const InputDecoration(labelText: 'Motorista atribuído'),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Sem motorista'),
                    ),
                    ...drivers
                        .where((d) => d.verificationStatus != 'suspended')
                        .map((d) => DropdownMenuItem<int?>(
                              value: d.id,
                              child: Text(d.fullName,
                                  overflow: TextOverflow.ellipsis),
                            )),
                  ],
                  onChanged: (v) => setDialog(() => selectedDriverId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: insuranceCtrl,
                  decoration: const InputDecoration(labelText: 'Seguradora'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: dnvtCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Validade DNVT (AAAA-MM-DD)',
                  ),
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
                      final fleetNo = int.tryParse(fleetCtrl.text.trim());
                      final plate = plateCtrl.text.trim().toUpperCase();
                      if (fleetNo == null || plate.isEmpty) {
                        _showSnack('Indique o n.º de frota e a matrícula.',
                            isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.addVehicle(
                          schoolId: schoolId,
                          fleetNumber: fleetNo,
                          plate: plate,
                          capacity: int.tryParse(capacityCtrl.text.trim()) ?? 22,
                          routeCode: selectedRoute,
                          assignedDriverId: selectedDriverId,
                          insuranceProvider: insuranceCtrl.text,
                          dnvtExpiry: dnvtCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Viatura registada com sucesso.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao criar viatura: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    fleetCtrl.dispose();
    plateCtrl.dispose();
    capacityCtrl.dispose();
    insuranceCtrl.dispose();
    dnvtCtrl.dispose();
  }

  Future<void> _showAssignVehicleDialog(
    MobusFirebaseService service,
    VehicleModel vehicle,
    List<RouteModel> routes,
    List<DriverModel> drivers,
  ) async {
    String selectedRoute = vehicle.routeCode ??
        (routes.isNotEmpty ? routes.first.code : 'ROTA-A');
    if (routes.isNotEmpty && !routes.any((r) => r.code == selectedRoute)) {
      selectedRoute = routes.first.code;
    }
    int? selectedDriverId = vehicle.assignedDriverId;
    if (selectedDriverId != null &&
        !drivers.any((d) => d.id == selectedDriverId)) {
      selectedDriverId = null;
    }
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Atribuir Viatura #${vehicle.fleetNumber}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (routes.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: selectedRoute,
                  decoration: const InputDecoration(labelText: 'Rota'),
                  items: routes
                      .map((r) => DropdownMenuItem(
                            value: r.code,
                            child: Text('${r.code} · ${r.name}',
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialog(() => selectedRoute = v);
                  },
                ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                initialValue: selectedDriverId,
                decoration: const InputDecoration(labelText: 'Motorista'),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Sem motorista'),
                  ),
                  ...drivers
                      .where((d) => d.verificationStatus != 'suspended')
                      .map((d) => DropdownMenuItem<int?>(
                            value: d.id,
                            child: Text(d.fullName,
                                overflow: TextOverflow.ellipsis),
                          )),
                ],
                onChanged: (v) => setDialog(() => selectedDriverId = v),
              ),
            ],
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
                        final routeName = routes
                            .where((r) => r.code == selectedRoute)
                            .map((r) => r.name)
                            .firstOrNull;
                        await service.assignVehicleToRoute(
                          vehicleId: vehicle.id,
                          routeCode: selectedRoute,
                          routeName: routeName,
                          driverId: selectedDriverId,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Atribuição atualizada.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao atribuir viatura: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Confirmar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddScheduleDialog(
    MobusFirebaseService service,
    int schoolId,
    List<RouteModel> routes,
    List<VehicleModel> vehicles,
    List<DriverModel> drivers,
  ) async {
    String selectedRoute = routes.isNotEmpty ? routes.first.code : 'ROTA-A';
    String shiftType = 'morning';
    int? selectedVehicleId;
    int? selectedDriverId;
    final depCtrl = TextEditingController(text: '06:30');
    final arrCtrl = TextEditingController(text: '07:30');
    final notesCtrl = TextEditingController();
    final selectedDays = {'mon', 'tue', 'wed', 'thu', 'fri'};
    const dayOptions = [
      ('mon', 'Seg'),
      ('tue', 'Ter'),
      ('wed', 'Qua'),
      ('thu', 'Qui'),
      ('fri', 'Sex'),
      ('sat', 'Sáb'),
    ];
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Nova Escala de Rota'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (routes.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedRoute,
                    decoration: const InputDecoration(labelText: 'Rota'),
                    items: routes
                        .map((r) => DropdownMenuItem(
                              value: r.code,
                              child: Text('${r.code} · ${r.name}',
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialog(() => selectedRoute = v);
                    },
                  ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: shiftType,
                  decoration: const InputDecoration(labelText: 'Turno'),
                  items: const [
                    DropdownMenuItem(value: 'morning', child: Text('Manhã')),
                    DropdownMenuItem(value: 'afternoon', child: Text('Tarde')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDialog(() {
                        shiftType = v;
                        if (v == 'afternoon') {
                          depCtrl.text = '12:30';
                          arrCtrl.text = '13:45';
                        } else {
                          depCtrl.text = '06:30';
                          arrCtrl.text = '07:30';
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: depCtrl,
                        decoration: const InputDecoration(labelText: 'Partida'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: arrCtrl,
                        decoration: const InputDecoration(labelText: 'Chegada'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Dias da semana',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: dayOptions.map((d) {
                    final active = selectedDays.contains(d.$1);
                    return FilterChip(
                      label: Text(d.$2),
                      selected: active,
                      selectedColor: MobusColors.red.withValues(alpha: 0.2),
                      onSelected: (sel) {
                        setDialog(() {
                          if (sel) {
                            selectedDays.add(d.$1);
                          } else if (selectedDays.length > 1) {
                            selectedDays.remove(d.$1);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: selectedVehicleId,
                  decoration: const InputDecoration(labelText: 'Viatura'),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Por definir'),
                    ),
                    ...vehicles.map((v) => DropdownMenuItem<int?>(
                          value: v.id,
                          child: Text('#${v.fleetNumber} · ${v.plate}'),
                        )),
                  ],
                  onChanged: (v) => setDialog(() => selectedVehicleId = v),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: selectedDriverId,
                  decoration: const InputDecoration(labelText: 'Motorista'),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Por definir'),
                    ),
                    ...drivers.map((d) => DropdownMenuItem<int?>(
                          value: d.id,
                          child: Text(d.fullName),
                        )),
                  ],
                  onChanged: (v) => setDialog(() => selectedDriverId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Notas (opcional)'),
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
                        final routeName = routes
                            .where((r) => r.code == selectedRoute)
                            .map((r) => r.name)
                            .firstOrNull;
                        await service.addRouteSchedule(
                          schoolId: schoolId,
                          routeCode: selectedRoute,
                          routeName: routeName,
                          vehicleId: selectedVehicleId,
                          driverId: selectedDriverId,
                          daysOfWeek: selectedDays.join(','),
                          shiftType: shiftType,
                          departureTime: depCtrl.text,
                          arrivalTime: arrCtrl.text,
                          notes: notesCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Escala criada com sucesso.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao criar escala: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A guardar...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );

    depCtrl.dispose();
    arrCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _showNewChangeRequestDialog(
    MobusFirebaseService service,
    int schoolId,
  ) async {
    String reqType = 'new_student';
    final titleCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Novo Pedido à MôBus'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: reqType,
                  decoration: const InputDecoration(labelText: 'Tipo de pedido'),
                  items: const [
                    DropdownMenuItem(
                        value: 'new_student', child: Text('Novo Aluno')),
                    DropdownMenuItem(
                        value: 'stop_change', child: Text('Mudança de Paragem')),
                    DropdownMenuItem(
                        value: 'schedule_change',
                        child: Text('Ajuste de Horário')),
                    DropdownMenuItem(
                        value: 'extra_bus', child: Text('Autocarro Extra')),
                    DropdownMenuItem(
                        value: 'remove_student',
                        child: Text('Cancelamento de Aluno')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialog(() => reqType = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Título *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: detailsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Detalhes *',
                    hintText: 'Descreva a alteração necessária...',
                  ),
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
                      if (titleCtrl.text.trim().isEmpty ||
                          detailsCtrl.text.trim().isEmpty) {
                        _showSnack('Preencha título e detalhes do pedido.',
                            isError: true);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await service.submitChangeRequest(
                          schoolId: schoolId,
                          requestType: reqType,
                          title: titleCtrl.text,
                          details: detailsCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('Pedido enviado à central MôBus.');
                      } catch (e) {
                        setDialog(() => saving = false);
                        _showSnack('Erro ao enviar pedido: $e', isError: true);
                      }
                    },
              child: Text(saving ? 'A enviar...' : 'Enviar Pedido'),
            ),
          ],
        ),
      ),
    );

    titleCtrl.dispose();
    detailsCtrl.dispose();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'boarded':
      case 'in_transit':
      case 'present':
      case 'handed_over':
      case 'verified':
      case 'available':
      case 'approved':
      case 'valid':
        return MobusColors.ok;
      case 'absent':
      case 'suspended':
      case 'rejected':
      case 'out_of_service':
      case 'verification_failed':
        return MobusColors.red;
      case 'maintenance':
      case 'pending':
      case 'under_review':
      case 'off_duty':
        return MobusColors.warn;
      default:
        return MobusColors.info;
    }
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: color,
            ),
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
    final service = context.watch<MobusFirebaseService>();
    final profile = service.profile;
    final defaultSchoolId = profile?.schoolId ?? 1;
    final schoolId = _selectedSchoolId ?? defaultSchoolId;
    final canSwitchSchool = profile?.isStaff == true;

    return StreamBuilder<List<SchoolModel>>(
      stream: service.schoolsStream(),
      builder: (context, schoolSnap) {
        final schools = schoolSnap.data ?? [];
        final currentSchool = schools
                .where((s) => s.id == schoolId)
                .firstOrNull ??
            (schools.isNotEmpty ? schools.first : null);
        final effectiveSchoolId = currentSchool?.id ?? schoolId;

        return StreamBuilder<List<RouteModel>>(
          stream: service.routesStream(),
          builder: (context, routesSnap) {
            final routes = routesSnap.data ?? [];
            return StreamBuilder<List<StudentModel>>(
              stream: service.allStudentsStream(schoolId: effectiveSchoolId),
              builder: (context, studentsSnap) {
                final students = studentsSnap.data ?? [];
                return StreamBuilder<List<DriverModel>>(
                  stream: service.driversStream(schoolId: effectiveSchoolId),
                  builder: (context, driversSnap) {
                    final drivers = driversSnap.data ?? [];
                    return StreamBuilder<List<VehicleModel>>(
                      stream:
                          service.vehiclesStream(schoolId: effectiveSchoolId),
                      builder: (context, vehiclesSnap) {
                        final vehicles = vehiclesSnap.data ?? [];
                        return DefaultTabController(
                          length: 5,
                          child: Column(
                            children: [
                              const TabBar(
                                isScrollable: true,
                                tabAlignment: TabAlignment.start,
                                labelColor: MobusColors.red,
                                indicatorColor: MobusColors.red,
                                tabs: [
                                  Tab(
                                      text: 'Visão Geral',
                                      icon: Icon(Icons.dashboard_rounded)),
                                  Tab(
                                      text: 'Alunos',
                                      icon: Icon(Icons.groups_rounded)),
                                  Tab(
                                      text: 'Motoristas',
                                      icon: Icon(Icons.badge_rounded)),
                                  Tab(
                                      text: 'Frota',
                                      icon: Icon(Icons.directions_bus_rounded)),
                                  Tab(
                                      text: 'Escalas & Pedidos',
                                      icon: Icon(Icons.schedule_rounded)),
                                ],
                              ),
                              Expanded(
                                child: TabBarView(
                                  children: [
                                    _buildOverviewTab(
                                      service: service,
                                      schoolId: effectiveSchoolId,
                                      schools: schools,
                                      currentSchool: currentSchool,
                                      canSwitchSchool: canSwitchSchool,
                                      routes: routes,
                                      students: students,
                                      drivers: drivers,
                                      vehicles: vehicles,
                                    ),
                                    _buildStudentsTab(
                                      service: service,
                                      schoolId: effectiveSchoolId,
                                      routes: routes,
                                      students: students,
                                    ),
                                    _buildDriversTab(
                                      service: service,
                                      schoolId: effectiveSchoolId,
                                      drivers: drivers,
                                    ),
                                    _buildFleetTab(
                                      service: service,
                                      schoolId: effectiveSchoolId,
                                      routes: routes,
                                      drivers: drivers,
                                      vehicles: vehicles,
                                    ),
                                    _buildSchedulesAndRequestsTab(
                                      service: service,
                                      schoolId: effectiveSchoolId,
                                      routes: routes,
                                      drivers: drivers,
                                      vehicles: vehicles,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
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

  // ---- Tab 1: Overview ----

  Widget _buildOverviewTab({
    required MobusFirebaseService service,
    required int schoolId,
    required List<SchoolModel> schools,
    required SchoolModel? currentSchool,
    required bool canSwitchSchool,
    required List<RouteModel> routes,
    required List<StudentModel> students,
    required List<DriverModel> drivers,
    required List<VehicleModel> vehicles,
  }) {
    final activeCount = students
        .where((s) =>
            s.currentJourneyState == 'boarded' ||
            s.currentJourneyState == 'in_transit' ||
            s.currentJourneyState == 'present')
        .length;
    final absentCount =
        students.where((s) => s.currentJourneyState == 'absent').length;
    final deliveredCount =
        students.where((s) => s.currentJourneyState == 'handed_over').length;

    return StreamBuilder<List<TripModel>>(
      stream: service.tripsStream(),
      builder: (context, tripsSnap) {
        final schoolTrips = (tripsSnap.data ?? [])
            .where((t) => t.schoolId == null || t.schoolId == schoolId)
            .toList();

        return StreamBuilder<List<TransportChangeRequestModel>>(
          stream: service.changeRequestsStream(schoolId: schoolId),
          builder: (context, reqSnap) {
            final pendingReqs = (reqSnap.data ?? [])
                .where((r) =>
                    r.status == 'pending' || r.status == 'under_review')
                .length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (canSwitchSchool && schools.length > 1) ...[
                  DropdownButtonFormField<int>(
                    key: ValueKey<int>(schoolId),
                    initialValue: schoolId,
                    decoration: const InputDecoration(
                      labelText: 'Escola ativa',
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: schools
                        .map((s) => DropdownMenuItem(
                              value: s.id,
                              child: Text('${s.name} · ${s.municipality}',
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _selectedSchoolId = v;
                          _studentRouteFilter = 'ALL';
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: MobusColors.red.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.school_rounded,
                              color: MobusColors.red, size: 26),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                currentSchool?.name ??
                                    'Portal da Escola #$schoolId',
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${currentSchool?.municipality ?? 'Luanda'}'
                                '${currentSchool?.contactPhone != null ? ' · ${currentSchool!.contactPhone}' : ''}',
                                style: const TextStyle(
                                    color: Colors.grey, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.96,
                  children: [
                    _kpiCard('Alunos', '${students.length}',
                        Icons.groups_rounded, MobusColors.info),
                    _kpiCard('A bordo', '$activeCount',
                        Icons.directions_bus_rounded, MobusColors.ok),
                    _kpiCard('Ausentes', '$absentCount',
                        Icons.event_busy_rounded, MobusColors.red),
                    _kpiCard('Entregues', '$deliveredCount',
                        Icons.verified_rounded, MobusColors.ok),
                    _kpiCard('Motoristas', '${drivers.length}',
                        Icons.badge_rounded, MobusColors.info),
                    _kpiCard('Pedidos Pend.', '$pendingReqs',
                        Icons.pending_actions_rounded, MobusColors.warn),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: MobusColors.red),
                      onPressed: () =>
                          _showAddStudentDialog(service, schoolId, routes),
                      icon: const Icon(Icons.person_add_rounded, size: 18),
                      label: const Text('Novo Aluno'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _showAddDriverDialog(service, schoolId),
                      icon: const Icon(Icons.badge_rounded, size: 18),
                      label: const Text('Motorista'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showAddVehicleDialog(
                          service, schoolId, routes, drivers),
                      icon: const Icon(Icons.directions_bus_rounded, size: 18),
                      label: const Text('Viatura'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _showNewChangeRequestDialog(service, schoolId),
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: const Text('Pedido'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Mapa Escolar ao Vivo',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    Text(
                      '${vehicles.length} viaturas · ${schoolTrips.where((t) => t.isActiveTrip).length} ativas',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LiveRouteMap(
                  routes: routes,
                  trips: schoolTrips,
                  height: 250,
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ---- Tab 2: Students ----

  Widget _buildStudentsTab({
    required MobusFirebaseService service,
    required int schoolId,
    required List<RouteModel> routes,
    required List<StudentModel> students,
  }) {
    final routeCodes = <String>{
      'ALL',
      ...routes.map((r) => r.code),
      ...students.map((s) => s.routeCode),
    }.toList();

    final query = _studentQuery.trim().toLowerCase();
    final filtered = students.where((s) {
      if (_studentRouteFilter != 'ALL' && s.routeCode != _studentRouteFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return s.fullName.toLowerCase().contains(query) ||
          s.stopName.toLowerCase().contains(query) ||
          s.guardianName.toLowerCase().contains(query);
    }).toList();

    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Pesquisar aluno, paragem ou encarregado...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (v) => setState(() => _studentQuery = v),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: routeCodes.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final code = routeCodes[i];
                  final selected = _studentRouteFilter == code;
                  return ChoiceChip(
                    label: Text(code == 'ALL' ? 'Todas' : code),
                    selected: selected,
                    selectedColor: MobusColors.red.withValues(alpha: 0.2),
                    onSelected: (_) =>
                        setState(() => _studentRouteFilter = code),
                  );
                },
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum aluno encontrado para este filtro.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final st = filtered[i];
                        final revealed = _revealedPins.contains(st.id);
                        final pinText = revealed
                            ? (st.handoverPin ?? '—')
                            : '••••';
                        final badgeColor = _statusColor(st.currentJourneyState);

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    MobusAvatar(
                                      photoUrl: st.photoUrl,
                                      name: st.fullName,
                                      size: 38,
                                      backgroundColor: const Color(0xFF18181B),
                                      foregroundColor: Colors.white,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        st.fullName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color:
                                            badgeColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        st.journeyStateLabel,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: badgeColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${st.routeCode} · ${st.stopName}',
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Encarregado: ${st.guardianName}'
                                  '${st.guardianPhone.isNotEmpty ? ' · ${st.guardianPhone}' : ''}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                if (st.guardianEmail != null &&
                                    st.guardianEmail!.isNotEmpty)
                                  Text(
                                    st.guardianEmail!,
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey),
                                  ),
                                const Divider(height: 18),
                                Row(
                                  children: [
                                    InkWell(
                                      onTap: () {
                                        setState(() {
                                          if (revealed) {
                                            _revealedPins.remove(st.id);
                                          } else {
                                            _revealedPins.add(st.id);
                                          }
                                        });
                                      },
                                      child: Row(
                                        children: [
                                          Icon(
                                            revealed
                                                ? Icons.visibility_off_rounded
                                                : Icons.visibility_rounded,
                                            size: 16,
                                            color: MobusColors.red,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'PIN: $pinText',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: MobusColors.red,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (revealed && st.handoverPin != null)
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Copiar PIN',
                                        icon: const Icon(Icons.copy_rounded,
                                            size: 16),
                                        onPressed: () {
                                          Clipboard.setData(ClipboardData(
                                              text: st.handoverPin!));
                                          _showSnack('PIN copiado.');
                                        },
                                      ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Rodar PIN',
                                      icon: const Icon(Icons.refresh_rounded,
                                          size: 18),
                                      onPressed: () =>
                                          _confirmRotatePin(service, st),
                                    ),
                                    const Spacer(),
                                    if (st.guardianPhone.isNotEmpty) ...[
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Ligar encarregado',
                                        icon: const Icon(Icons.call_rounded,
                                            size: 18, color: MobusColors.ok),
                                        onPressed: () =>
                                            _callPhone(st.guardianPhone),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'WhatsApp',
                                        icon: const Icon(Icons.chat_rounded,
                                            size: 18, color: MobusColors.ok),
                                        onPressed: () => _openWhatsApp(
                                          st.guardianPhone,
                                          'Olá ${st.guardianName}, contacto da secretaria escolar sobre o transporte de ${st.fullName}.',
                                        ),
                                      ),
                                    ],
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Editar aluno',
                                      icon: const Icon(Icons.edit_rounded,
                                          size: 18, color: Color(0xFF09090B)),
                                      onPressed: () => _showEditStudentDialog(
                                          service, st, routes),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Vincular encarregado',
                                      icon: const Icon(Icons.link_rounded,
                                          size: 18, color: MobusColors.info),
                                      onPressed: () =>
                                          _showLinkGuardianDialog(service, st),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'school_add_student_fab',
            backgroundColor: MobusColors.red,
            foregroundColor: Colors.white,
            onPressed: () => _showAddStudentDialog(service, schoolId, routes),
            icon: const Icon(Icons.add),
            label: const Text('Novo Aluno'),
          ),
        ),
      ],
    );
  }

  // ---- Tab 3: Drivers ----

  Widget _buildDriversTab({
    required MobusFirebaseService service,
    required int schoolId,
    required List<DriverModel> drivers,
  }) {
    return Stack(
      children: [
        drivers.isEmpty
            ? const Center(
                child: Text(
                  'Nenhum motorista registado nesta escola.',
                  style: TextStyle(color: Colors.grey),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
                itemCount: drivers.length,
                itemBuilder: (_, i) {
                  final d = drivers[i];
                  final suspended = d.verificationStatus == 'suspended';
                  final statusColor = _statusColor(
                      suspended ? 'suspended' : d.availabilityStatus);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              MobusAvatar(
                                photoUrl: d.photoUrl,
                                name: d.fullName,
                                size: 42,
                                backgroundColor:
                                    statusColor.withValues(alpha: 0.14),
                                foregroundColor: statusColor,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(d.fullName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15)),
                                    Text(
                                      'Carta: ${d.licenceNumber} · ${d.licenceCategory}',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.grey),
                                    ),
                                    if (d.licenceExpiry != null)
                                      Text('Validade: ${d.licenceExpiry}',
                                          style: const TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey)),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  suspended
                                      ? 'Suspenso'
                                      : d.availabilityLabel,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 18),
                          Row(
                            children: [
                              if (!suspended)
                                PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    try {
                                      await service.updateDriverStatus(
                                        driverId: d.id,
                                        availabilityStatus: value,
                                      );
                                      _showSnack('Disponibilidade atualizada.');
                                    } catch (e) {
                                      _showSnack('Erro: $e', isError: true);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'available',
                                        child: Text('Disponível')),
                                    PopupMenuItem(
                                        value: 'in_service',
                                        child: Text('Em serviço')),
                                    PopupMenuItem(
                                        value: 'off_duty',
                                        child: Text('Fora de turno')),
                                  ],
                                  child: const Chip(
                                    avatar: Icon(Icons.swap_horiz_rounded,
                                        size: 16),
                                    label: Text('Turno'),
                                  ),
                                ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Editar motorista',
                                icon: const Icon(Icons.edit_rounded,
                                    color: Color(0xFF09090B), size: 19),
                                onPressed: () =>
                                    _showEditDriverDialog(service, d),
                              ),
                              IconButton(
                                tooltip: 'Ligar motorista',
                                icon: const Icon(Icons.call_rounded,
                                    color: MobusColors.ok),
                                onPressed: () => _callPhone(d.phone),
                              ),
                              TextButton.icon(
                                onPressed: () async {
                                  try {
                                    await service.updateDriverStatus(
                                      driverId: d.id,
                                      verificationStatus:
                                          suspended ? 'verified' : 'suspended',
                                    );
                                    _showSnack(suspended
                                        ? 'Motorista reativado.'
                                        : 'Motorista suspenso.');
                                  } catch (e) {
                                    _showSnack('Erro: $e', isError: true);
                                  }
                                },
                                icon: Icon(
                                  suspended
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.block_rounded,
                                  size: 18,
                                  color: suspended
                                      ? MobusColors.ok
                                      : MobusColors.red,
                                ),
                                label: Text(
                                  suspended ? 'Reativar' : 'Suspender',
                                  style: TextStyle(
                                    color: suspended
                                        ? MobusColors.ok
                                        : MobusColors.red,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'school_add_driver_fab',
            backgroundColor: MobusColors.red,
            foregroundColor: Colors.white,
            onPressed: () => _showAddDriverDialog(service, schoolId),
            icon: const Icon(Icons.person_add_rounded),
            label: const Text('Motorista'),
          ),
        ),
      ],
    );
  }

  // ---- Tab 4: Fleet ----

  Widget _buildFleetTab({
    required MobusFirebaseService service,
    required int schoolId,
    required List<RouteModel> routes,
    required List<DriverModel> drivers,
    required List<VehicleModel> vehicles,
  }) {
    return Stack(
      children: [
        vehicles.isEmpty
            ? const Center(
                child: Text(
                  'Nenhuma viatura atribuída a esta escola.',
                  style: TextStyle(color: Colors.grey),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
                itemCount: vehicles.length,
                itemBuilder: (_, i) {
                  final v = vehicles[i];
                  final statusColor = _statusColor(v.status);
                  final dnvtOk = v.dnvtStatus == 'valid';
                  final insOk = v.insuranceStatus == 'valid';
                  final driverName = drivers
                          .where((d) => d.id == v.assignedDriverId)
                          .map((d) => d.fullName)
                          .firstOrNull ??
                      'Sem motorista';

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor:
                                    MobusColors.red.withValues(alpha: 0.14),
                                child: Text(
                                  '#${v.fleetNumber}',
                                  style: const TextStyle(
                                    color: MobusColors.red,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${v.plate} · ${v.routeCode ?? 'Sem rota'}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      '$driverName · Lotação ${v.capacity}',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  v.statusLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.local_gas_station_rounded,
                                  size: 16, color: Colors.grey),
                              const SizedBox(width: 6),
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: (v.fuelPercent / 100).clamp(0.0, 1.0),
                                  backgroundColor:
                                      Colors.grey.withValues(alpha: 0.2),
                                  color: v.fuelPercent < 25
                                      ? MobusColors.red
                                      : MobusColors.ok,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('${v.fuelPercent}%',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: [
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'DNVT: ${dnvtOk ? 'Válido' : v.dnvtStatus}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: dnvtOk
                                        ? MobusColors.ok
                                        : MobusColors.warn,
                                  ),
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'Seguro: ${insOk ? 'Válido' : v.insuranceStatus}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: insOk
                                        ? MobusColors.ok
                                        : MobusColors.warn,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                          Row(
                            children: [
                              TextButton.icon(
                                onPressed: () => _showAssignVehicleDialog(
                                    service, v, routes, drivers),
                                icon: const Icon(Icons.alt_route_rounded,
                                    size: 18),
                                label: const Text('Atribuir'),
                              ),
                              const Spacer(),
                              PopupMenuButton<String>(
                                onSelected: (status) async {
                                  try {
                                    await service.updateVehicleStatus(
                                      vehicleId: v.id,
                                      status: status,
                                    );
                                    _showSnack('Estado da viatura atualizado.');
                                  } catch (e) {
                                    _showSnack('Erro: $e', isError: true);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'available',
                                      child: Text('Disponível')),
                                  PopupMenuItem(
                                      value: 'assigned',
                                      child: Text('Atribuída')),
                                  PopupMenuItem(
                                      value: 'maintenance',
                                      child: Text('Manutenção')),
                                  PopupMenuItem(
                                      value: 'out_of_service',
                                      child: Text('Fora de serviço')),
                                  PopupMenuItem(
                                      value: 'suspended',
                                      child: Text('Suspensa')),
                                ],
                                child: const Chip(
                                  avatar: Icon(Icons.tune_rounded, size: 16),
                                  label: Text('Estado'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'school_add_vehicle_fab',
            backgroundColor: MobusColors.red,
            foregroundColor: Colors.white,
            onPressed: () =>
                _showAddVehicleDialog(service, schoolId, routes, drivers),
            icon: const Icon(Icons.add),
            label: const Text('Viatura'),
          ),
        ),
      ],
    );
  }

  // ---- Tab 5: Schedules & Change Requests ----

  Widget _buildSchedulesAndRequestsTab({
    required MobusFirebaseService service,
    required int schoolId,
    required List<RouteModel> routes,
    required List<DriverModel> drivers,
    required List<VehicleModel> vehicles,
  }) {
    return StreamBuilder<List<RouteScheduleModel>>(
      stream: service.routeSchedulesStream(schoolId: schoolId),
      builder: (context, schSnap) {
        final schedules = schSnap.data ?? [];
        return StreamBuilder<List<TransportChangeRequestModel>>(
          stream: service.changeRequestsStream(schoolId: schoolId),
          builder: (context, reqSnap) {
            final requests = reqSnap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Escalas Recorrentes',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: MobusColors.red),
                      onPressed: () => _showAddScheduleDialog(
                          service, schoolId, routes, vehicles, drivers),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Nova Escala'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (schedules.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Ainda não existem escalas recorrentes para esta escola.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                else
                  ...schedules.map((sch) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            sch.shiftType == 'morning'
                                ? Icons.wb_sunny_rounded
                                : Icons.nights_stay_rounded,
                            color: sch.active ? MobusColors.red : Colors.grey,
                          ),
                          title: Text(
                            '${sch.routeCode} · ${sch.shiftLabel} (${sch.departureTime}–${sch.arrivalTime})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${sch.daysLabel}${sch.notes != null && sch.notes!.isNotEmpty ? ' · ${sch.notes}' : ''}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: sch.active,
                                activeThumbColor: MobusColors.red,
                                onChanged: (val) async {
                                  try {
                                    await service.toggleRouteScheduleActive(
                                        sch.id, val);
                                  } catch (e) {
                                    _showSnack('Erro: $e', isError: true);
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: 'Remover escala',
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: MobusColors.red),
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Remover escala?'),
                                      content: Text(
                                          'Apagar escala ${sch.routeCode} (${sch.departureTime}–${sch.arrivalTime})?'),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancelar'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Remover'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok != true) return;
                                  try {
                                    await service.deleteRouteSchedule(sch.id);
                                    _showSnack('Escala removida.');
                                  } catch (e) {
                                    _showSnack('Erro: $e', isError: true);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      )),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Pedidos de Alteração',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _showNewChangeRequestDialog(service, schoolId),
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: const Text('Novo Pedido'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (requests.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Sem pedidos enviados à central MôBus.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                else
                  ...requests.map((r) {
                    final color = _statusColor(r.status);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    r.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    r.statusLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${r.typeLabel} · ${r.requestedByName}',
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.grey),
                            ),
                            const SizedBox(height: 6),
                            Text(r.details,
                                style: const TextStyle(fontSize: 13)),
                            if (r.reviewNotes != null &&
                                r.reviewNotes!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Resposta MôBus: ${r.reviewNotes}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: MobusColors.info,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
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
}
