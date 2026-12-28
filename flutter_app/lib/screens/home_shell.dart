import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_target.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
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
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: MobusColors.red.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 36, color: MobusColors.red),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () => service.signOut(),
                      icon: const Icon(Icons.logout_rounded),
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

    return Scaffold(
      appBar: AppBar(
        backgroundColor: MobusColors.surfaceDark,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: MobusColors.red,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.directions_bus_rounded,
                  size: 18, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.target == MobusAppTarget.unified
                    ? 'MôBus · ${tabs[safeIndex].label}'
                    : widget.target.appTitle,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Center(
              child: Text(
                profile.fullName,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Terminar Sessão',
            icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            onPressed: () => service.signOut(),
          ),
        ],
      ),
      body: tabs[safeIndex].page,
      bottomNavigationBar: tabs.length > 1
          ? NavigationBar(
              selectedIndex: safeIndex,
              backgroundColor: MobusColors.surfaceDark,
              indicatorColor: MobusColors.red.withValues(alpha: 0.2),
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: tabs
                  .map(
                    (t) => NavigationDestination(
                      icon: Icon(t.icon, color: Colors.white70),
                      selectedIcon: Icon(t.icon, color: MobusColors.red),
                      label: t.label,
                    ),
                  )
                  .toList(),
            )
          : null,
    );
  }
}
