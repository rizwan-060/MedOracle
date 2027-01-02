import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../models/dashboard_models.dart';
import 'dashboard_icons.dart';

/// Bottom navigation bar of the dashboard.
///
/// Matches `medoracle-auth-dashboard/SKILL.md`: white bar with 1px top border
/// and `AppColors.orangeRed` active item.
class DashboardBottomNavBar extends StatelessWidget {
  const DashboardBottomNavBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  /// The destination that is currently active.
  final DashboardDestination selected;

  /// Invoked with the destination the user tapped.
  final ValueChanged<DashboardDestination> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 22),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(
          top: BorderSide(color: AppColors.line, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            for (final DashboardDestination destination
                in DashboardDestination.values)
              Expanded(
                child: _NavDestinationTile(
                  destination: destination,
                  isSelected: destination == selected,
                  onTap: () => onSelected(destination),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A single tab of the bottom navigation bar.
class _NavDestinationTile extends StatelessWidget {
  const _NavDestinationTile({
    required this.destination,
    required this.isSelected,
    required this.onTap,
  });

  /// The destination this tab represents.
  final DashboardDestination destination;

  /// Whether this tab is the active one.
  final bool isSelected;

  /// Invoked when the tab is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color foreground =
        isSelected ? AppColors.orangeRed : AppColors.navInactive;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 56,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: DashboardIcon(
                  _iconFor(destination),
                  size: 24,
                  color: foreground,
                  strokeWidth: destination == DashboardDestination.home
                      ? 1.9
                      : 1.8,
                  filled: destination == DashboardDestination.home && isSelected,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _labelFor(destination),
                style: AppText.lexend(
                  size: 11,
                  height: 14 / 11,
                  weight: isSelected ? FontWeight.w800 : FontWeight.w700,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Glyph of the destination.
  static DashboardIconType _iconFor(DashboardDestination destination) {
    return switch (destination) {
      DashboardDestination.home => DashboardIconType.home,
      DashboardDestination.history => DashboardIconType.history,
      DashboardDestination.doctors => DashboardIconType.doctors,
      DashboardDestination.profile => DashboardIconType.profile,
    };
  }

  /// Caption of the destination.
  static String _labelFor(DashboardDestination destination) {
    return switch (destination) {
      DashboardDestination.home => 'Home',
      DashboardDestination.history => 'History',
      DashboardDestination.doctors => 'Doctors',
      DashboardDestination.profile => 'Profile',
    };
  }
}
