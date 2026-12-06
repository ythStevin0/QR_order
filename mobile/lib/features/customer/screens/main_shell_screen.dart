import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/customer_provider.dart';
import 'cart_tab.dart';
import 'categories_tab.dart';
import 'home_tab.dart';
import 'profile_tab.dart';

class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(customerProvider);
    final notifier = ref.read(customerProvider.notifier);

    final pages = const [
      HomeTab(),
      CategoriesTab(),
      CartTab(),
      ProfileTab(),
    ];

    return MobileViewportFrame(
      child: Scaffold(
        body: SafeArea(
          child: IndexedStack(
            index: state.selectedTabIndex,
            children: pages,
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 14,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.home_rounded,
                    label: 'Beranda',
                    selected: state.selectedTabIndex == 0,
                    onTap: () => notifier.setTab(0),
                  ),
                ),
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.grid_view_rounded,
                    label: 'Kategori',
                    selected: state.selectedTabIndex == 1,
                    onTap: () => notifier.setTab(1),
                  ),
                ),
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.shopping_cart_rounded,
                    label: 'Keranjang',
                    badgeCount: state.totalCartCount,
                    selected: state.selectedTabIndex == 2,
                    onTap: () => notifier.setTab(2),
                  ),
                ),
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.person_rounded,
                    label: 'Profil',
                    selected: state.selectedTabIndex == 3,
                    onTap: () => notifier.setTab(3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryOrangeLight : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: selected
                      ? AppTheme.primaryOrange
                      : Colors.grey.shade500,
                ),
                if (badgeCount > 0)
                  Positioned(
                    top: -5,
                    right: -8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4.5,
                        vertical: 1,
                      ),
                      decoration: const BoxDecoration(
                        color: AppTheme.primaryOrange,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected
                    ? AppTheme.primaryOrange
                    : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
