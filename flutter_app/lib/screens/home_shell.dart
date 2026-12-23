import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import 'admin_panel_screen.dart';
import 'driver_home_screen.dart';
import 'owner_home_screen.dart';
import 'parent_home_screen.dart';
import 'school_portal_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();
    final profile = service.profile!;

    final tabs = <({String label, IconData icon, Widget page})>[
      if (profile.isVehicleOwner)
        (
          label: 'Parceiro',
          icon: Icons.local_shipping_rounded,
          page: const OwnerHomeScreen(),
        )
      else if (profile.isParentClient)
        (
          label: 'Cliente',
          icon: Icons.family_restroom_rounded,
          page: const ParentHomeScreen(),
        ),
      if (profile.isDriver)
        (
          label: 'Motorista',
          icon: Icons.directions_bus_rounded,
          page: const DriverHomeScreen(),
        ),
      if (profile.isSchoolAdmin)
        (
          label: 'Escola',
          icon: Icons.school_rounded,
          page: const SchoolPortalScreen(),
        ),
      if (profile.isStaff)
        (
          label: 'Admin',
          icon: Icons.admin_panel_settings_rounded,
          page: const AdminPanelScreen(),
        ),
    ];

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
                'MôBus · ${tabs[safeIndex].label}',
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
