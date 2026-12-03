import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../infrastructure/fcm_service.dart';
import '../../l10n/app_localizations.dart';

class OperatorLayout extends StatefulWidget {
  final Widget child;
  final String currentRoute;

  const OperatorLayout({
    super.key,
    required this.child,
    required this.currentRoute,
  });

  @override
  State<OperatorLayout> createState() => _OperatorLayoutState();
}

class _OperatorLayoutState extends State<OperatorLayout> {
  StreamSubscription<String>? _openedSub;
  StreamSubscription<PushAlertEvent>? _foregroundSub;

  @override
  void initState() {
    super.initState();
    FcmService.ensurePushListenersInitialized();
    _openedSub = FcmService.openedRouteStream.listen(_navigateToRoute);
    _foregroundSub =
        FcmService.foregroundAlertStream.listen(_showForegroundAlert);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pending = FcmService.consumePendingRoute();
      if (pending != null) {
        _navigateToRoute(pending);
      }
    });
  }

  @override
  void dispose() {
    _openedSub?.cancel();
    _foregroundSub?.cancel();
    super.dispose();
  }

  void _navigateToRoute(String route) {
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(route);
    }
  }

  void _showForegroundAlert(PushAlertEvent event) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    final actionLabel = event.pondId != null
        ? context.tr('operator.openPond')
        : context.tr('operator.viewAlerts');
    final bgColor = event.isCritical
        ? kError
        : event.isPreventive
            ? const Color(0xFFB45309)
            : kNavy;
    final alertIcon = event.isPreventive
        ? Icons.schedule_rounded
        : event.isCritical
            ? Icons.error_rounded
            : Icons.notifications_active_outlined;
    final categoryLabel = event.isPreventive
        ? context.tr('operator.preventiveBadge')
        : event.isCritical
            ? context.tr('operator.criticalBadge')
            : null;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: bgColor,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(alertIcon, color: Colors.white, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (categoryLabel != null)
                      Text(
                        categoryLabel.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                          letterSpacing: 0.6,
                        ),
                      ),
                    Text(
                      event.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    if (event.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        event.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: actionLabel,
            textColor: Colors.white,
            onPressed: () => _navigateToRoute(event.targetRoute),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      _Tab(
        context.tr('operator.tabHome'),
        Icons.home_outlined,
        Icons.home,
        '/op/home',
      ),
      _Tab(
        context.tr('operator.tabAlerts'),
        Icons.notifications_outlined,
        Icons.notifications,
        '/op/alerts',
      ),
      _Tab(
        context.tr('operator.tabEquipment'),
        Icons.build_outlined,
        Icons.build,
        '/op/equipment',
      ),
      _Tab(
        context.tr('operator.tabProfile'),
        Icons.person_outline,
        Icons.person,
        '/op/profile',
      ),
    ];
    final idx = tabs.indexWhere((t) => widget.currentRoute.startsWith(t.route));
    final currentIndex = idx < 0 ? 0 : idx;

    return Scaffold(
      backgroundColor: kBackground,
      body: widget.child,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: kNavy,
          border: Border(top: BorderSide(color: Color(0xFF1E293B))),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              children: List.generate(tabs.length, (i) {
                final tab = tabs[i];
                final selected = i == currentIndex;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected,
                    excludeSemantics: true,
                    label: tab.label,
                    child: GestureDetector(
                      onTap: () => _navigateToRoute(tab.route),
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (selected)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: kSuccess,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                tab.activeIcon,
                                color: Colors.white,
                                size: 20,
                              ),
                            )
                          else
                            Icon(
                              tab.icon,
                              color: const Color(0xFF94A3B8),
                              size: 22,
                            ),
                          const SizedBox(height: 4),
                          Text(
                            tab.label,
                            style: TextStyle(
                              color: selected
                                  ? Colors.white
                                  : const Color(0xFF94A3B8),
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String route;
  const _Tab(this.label, this.icon, this.activeIcon, this.route);
}
