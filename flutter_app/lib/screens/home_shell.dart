import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_target.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/mobus_bottom_nav.dart';
import '../widgets/mobus_modals.dart';
import '../widgets/urban_facade_backdrop.dart';
import 'admin_panel_screen.dart';
import 'driver_home_screen.dart';
import 'legal_compliance_screen.dart';
import 'owner_home_screen.dart';
import 'parent_home_screen.dart';
import 'school_portal_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.target = MobusAppTarget.unified,
  });

  final MobusAppTarget target;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  Future<void> _confirmSignOut(MobusFirebaseService service,
      {required bool darkMode}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: darkMode ? MobusColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: darkMode ? MobusColors.borderDark : MobusColors.line,
          ),
        ),
        title: Row(
          children: [
            const Icon(Icons.logout_rounded, color: MobusColors.red, size: 20),
            const SizedBox(width: 8),
            Text(
              'Terminar sessão?',
              style: MobusTheme.display(
                size: 16,
                color: darkMode ? Colors.white : MobusColors.paperInk,
              ),
            ),
          ],
        ),
        content: Text(
          'Terá de introduzir novamente o seu utilizador e palavra-passe para aceder à sua conta MôBus.',
          style: TextStyle(
            color: darkMode ? Colors.white70 : const Color(0xFF52525B),
            fontSize: 13,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: MobusColors.red,
              foregroundColor: Colors.white,
              minimumSize: const Size(110, 40),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await service.signOut();
    }
  }

  Future<void> _showAccountSecuritySheet({
    required MobusFirebaseService service,
    required bool darkMode,
  }) async {
    final profile = service.profile;
    if (profile == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bg = darkMode ? MobusColors.surfaceDark : Colors.white;
        final fg = darkMode ? Colors.white : MobusColors.paperInk;
        final dim = darkMode ? MobusColors.dim : const Color(0xFF71717A);
        final border = darkMode ? MobusColors.borderDark : MobusColors.line;
        final cardBg = darkMode ? MobusColors.bgDark : MobusColors.bgLight;

        return Container(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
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
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: MobusColors.red.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.verified_user_rounded,
                        color: MobusColors.red,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MobusTheme.display(size: 16, color: fg),
                          ),
                          Text(
                            profile.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: dim),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'ATIVA',
                        style: TextStyle(
                          color: Color(0xFF10B981),
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PERFIL & PROTEÇÕES ATIVAS',
                        style: TextStyle(
                          color: dim,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _securityRow(
                        icon: Icons.badge_outlined,
                        label: 'Perfil',
                        value: profile.roleLabel,
                        fg: fg,
                        dim: dim,
                      ),
                      const SizedBox(height: 8),
                      _securityRow(
                        icon: Icons.pin_outlined,
                        label: 'Entrega Segura',
                        value: 'PIN 4 dígitos · bloqueio após 5 erros',
                        fg: fg,
                        dim: dim,
                      ),
                      const SizedBox(height: 8),
                      _securityRow(
                        icon: Icons.shield_outlined,
                        label: 'Sessão & Dados',
                        value: 'Autenticação Firebase encriptada',
                        fg: fg,
                        dim: dim,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LegalComplianceScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                  label: const Text('Privacidade, Termos & Dados'),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MobusColors.red,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _confirmSignOut(service, darkMode: darkMode);
                  },
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text(
                    'TERMINAR SESSÃO',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _securityRow({
    required IconData icon,
    required String label,
    required String value,
    required Color fg,
    required Color dim,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF10B981)),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            color: dim,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRestrictedScreen({
    required MobusFirebaseService service,
    required String title,
    required String message,
    required IconData icon,
    String? accountEmail,
    String? roleLabel,
  }) {
    return Scaffold(
      backgroundColor: MobusColors.loginDark,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const UrbanFacadeBackdrop(dark: true),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Container(
                    padding: const EdgeInsets.all(26),
                    decoration: BoxDecoration(
                      color: MobusColors.surfaceDark.withValues(alpha: 0.96),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black54,
                          blurRadius: 24,
                          offset: Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Image.asset(
                            'assets/images/mobus-logo-dark.png',
                            width: 150,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: MobusColors.red.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: MobusColors.red.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Icon(icon, size: 26, color: MobusColors.red),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: MobusTheme.display(
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                        if (accountEmail != null || roleLabel != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: MobusColors.bgDark,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                            ),
                            child: Column(
                              children: [
                                if (accountEmail != null)
                                  Text(
                                    accountEmail,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                if (roleLabel != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    roleLabel,
                                    style: const TextStyle(
                                      color: MobusColors.dim,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: MobusColors.red,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            onPressed: () => service.signOut(),
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: const Text(
                              'TERMINAR SESSÃO',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();
    final profile = service.profile!;

    if (!profile.active) {
      return _buildRestrictedScreen(
        service: service,
        title: 'Conta suspensa ou inativa',
        message:
            'Por motivos de segurança, o acesso desta conta foi temporariamente desativado. '
            'Contacte a escola ou o suporte MôBus para reativar.',
        icon: Icons.gpp_bad_outlined,
        accountEmail: profile.email,
        roleLabel: profile.roleLabel,
      );
    }

    final tabs = <({String label, IconData icon, Widget page})>[];

    switch (widget.target) {
      case MobusAppTarget.client:
        if (profile.isVehicleOwner) {
          tabs.add((
            label: 'Parceiro',
            icon: Icons.local_shipping_rounded,
            page: const OwnerHomeScreen(),
          ));
        } else if (profile.isParentClient) {
          tabs.add((
            label: 'Cliente',
            icon: Icons.family_restroom_rounded,
            page: const ParentHomeScreen(),
          ));
        }
        if (tabs.isEmpty) {
          return _buildRestrictedScreen(
            service: service,
            title: 'Aplicação incorreta',
            message:
                'Esta conta não tem acesso à app MôBus Cliente. '
                'Se é motorista, utilize a app MôBus Motorista. '
                'Para escola ou administração, aceda pelo portal web.',
            icon: Icons.family_restroom_rounded,
            accountEmail: profile.email,
            roleLabel: profile.roleLabel,
          );
        }
        break;

      case MobusAppTarget.driver:
        if (profile.isDriver) {
          tabs.add((
            label: 'Motorista',
            icon: Icons.directions_bus_rounded,
            page: const DriverHomeScreen(),
          ));
        }
        if (tabs.isEmpty) {
          return _buildRestrictedScreen(
            service: service,
            title: 'Acesso exclusivo a motoristas',
            message:
                'Esta conta não está registada como motorista. '
                'Encarregados e parceiros devem utilizar a app MôBus Cliente.',
            icon: Icons.directions_bus_rounded,
            accountEmail: profile.email,
            roleLabel: profile.roleLabel,
          );
        }
        break;

      case MobusAppTarget.unified:
        if (profile.isVehicleOwner) {
          tabs.add((
            label: 'Parceiro',
            icon: Icons.local_shipping_rounded,
            page: const OwnerHomeScreen(),
          ));
        } else if (profile.isParentClient) {
          tabs.add((
            label: 'Cliente',
            icon: Icons.family_restroom_rounded,
            page: const ParentHomeScreen(),
          ));
        }
        if (profile.isDriver) {
          tabs.add((
            label: 'Motorista',
            icon: Icons.directions_bus_rounded,
            page: const DriverHomeScreen(),
          ));
        }
        if (profile.isSchoolAdmin) {
          tabs.add((
            label: 'Escola',
            icon: Icons.school_rounded,
            page: const SchoolPortalScreen(),
          ));
        }
        if (profile.isStaff) {
          tabs.add((
            label: 'Admin',
            icon: Icons.admin_panel_settings_rounded,
            page: const AdminPanelScreen(),
          ));
        }
        if (tabs.isEmpty) {
          return _buildRestrictedScreen(
            service: service,
            title: 'Sem módulo atribuído',
            message:
                'Esta conta ainda não tem permissões ativas. '
                'Contacte o administrador MôBus.',
            icon: Icons.lock_outline_rounded,
            accountEmail: profile.email,
            roleLabel: profile.roleLabel,
          );
        }
        break;
    }

    final safeIndex = _index >= tabs.length ? 0 : _index;
    final shortName =
        profile.fullName.trim().split(RegExp(r'\s+')).take(2).join(' ');
    final isDriverMode = widget.target == MobusAppTarget.driver ||
        tabs[safeIndex].label == 'Motorista';

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(58),
        child: Container(
          decoration: BoxDecoration(
            color: MobusColors.bgDark,
            border: Border(
              bottom: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  // Real MôBus logo icon matching NativeMobileApp.tsx header
                  Container(
                    width: 34,
                    height: 34,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.15),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/images/mobus-logo-1024.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'MôBus',
                              style: MobusTheme.display(
                                size: 15,
                                weight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.0,
                              ),
                            ),
                            if (isDriverMode) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'NOTURNO',
                                  style: TextStyle(
                                    color: Color(0xFFD4D4D8),
                                    fontSize: 8,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '${tabs[safeIndex].label} · Luanda',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: MobusColors.dim,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Tappable profile pill opening Account & Security sheet
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _showAccountSecuritySheet(
                      service: service,
                      darkMode: isDriverMode,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF27272A).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            tabs[safeIndex].icon,
                            size: 12,
                            color: MobusColors.red,
                          ),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 78),
                            child: Text(
                              shortName.isEmpty ? 'Utilizador' : shortName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isDriverMode) ...[
                    const SizedBox(width: 6),
                    // Driver-only circular red SOS badge matching NativeMobileApp.tsx
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => showMobusSosSheet(
                        context: context,
                        service: service,
                        darkMode: isDriverMode,
                        roleLabel: tabs[safeIndex].label,
                      ),
                      child: Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: MobusColors.red,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black38,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Text(
                          'SOS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),

                  // Sign-out button with confirmation dialog
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _confirmSignOut(
                      service,
                      darkMode: isDriverMode,
                    ),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFF27272A).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                      child: const Icon(
                        Icons.logout_rounded,
                        size: 14,
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: tabs[safeIndex].page,
      bottomNavigationBar: tabs.length > 1
          ? MobusBottomNav(
              currentIndex: safeIndex,
              onTap: (i) => setState(() => _index = i),
              items: tabs
                  .map((t) => MobusNavItem(label: t.label, icon: t.icon))
                  .toList(),
            )
          : null,
    );
  }
}
