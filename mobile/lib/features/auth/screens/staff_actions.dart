import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import '../models/auth_session.dart';

class StaffActions extends ConsumerWidget {
  const StaffActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final actions = ref.read(authProvider.notifier);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (auth.grant?.role == 'ADMIN' && auth.stage != AppFlowStage.admin)
          IconButton(
            tooltip: 'Dashboard Admin',
            onPressed: actions.openStaffHome,
            icon: const Icon(Icons.dashboard_outlined),
          ),
        if (auth.session.roles.length > 1)
          PopupMenuButton<StaffRoleInfo>(
            tooltip: 'Ganti peran atau outlet',
            icon: const Icon(Icons.swap_horiz),
            onSelected: actions.selectRole,
            itemBuilder: (_) => [
              for (final grant in auth.session.roles)
                CheckedPopupMenuItem(
                  value: grant,
                  checked: grant == auth.grant,
                  child: Text('Outlet #${grant.outletId} • ${grant.role}'),
                ),
            ],
          ),
        IconButton(
          tooltip: 'Keluar',
          onPressed: actions.logout,
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    );
  }
}
