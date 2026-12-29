import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_target.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/mobus_bottom_nav.dart';
import '../widgets/mobus_modals.dart';
import 'admin_panel_screen.dart';
import 'driver_home_screen.dart';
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

  Widget _buildRestrictedScreen({
    required MobusFirebaseService service,
    required String title,
    required String message,
    required IconData icon,
  }) {
    return Scaffold(
      backgroundColor: MobusColors.bgDark,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: MobusColors.surfaceDark,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: MobusColors.borderDark),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/mobus-logo-dark.png',
                      width: 140,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 20),
                    Icon(icon, size: 32, color: MobusColors.red),
                    const SizedBox(height: 12),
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
                    const SizedBox(height: 22),
                    ElevatedButton.icon(
                      onPressed: () => service.signOut(),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Terminar Sessão'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();
    final profile = service.profile!;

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
                'Esta conta (${profile.email}) não tem acesso à app MôBus Cliente. '
                'Se é motorista, utilize a app MôBus Motorista. '
                'Para escola ou administração, aceda pelo portal web.',
            icon: Icons.family_restroom_rounded,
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
                'A conta ${profile.email} não está registada como motorista. '
                'Encarregados e parceiros devem utilizar a app MôBus Cliente.',
            icon: Icons.directions_bus_rounded,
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
                'A conta ${profile.email} ainda não tem permissões ativas. '
                'Contacte o administrador MôBus.',
            icon: Icons.lock_outline_rounded,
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

                  // Profile pill badge matching NativeMobileApp.tsx
                  Container(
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
                  const SizedBox(width: 6),

                  // Universal circular red SOS badge matching NativeMobileApp.tsx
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
                  const SizedBox(width: 6),

                  // Compact sign-out button
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => service.signOut(),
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
