import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../config/theme.dart';
import '../../../domain/pond.dart';
import '../../../l10n/app_localizations.dart';

/// Returns true when an error indicates the device cannot reach the server.
bool isOfflineError(Object error) {
  if (error is DioException) {
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return true;
    }
    if (error.type == DioExceptionType.unknown && error.response == null) {
      return true;
    }
  }
  return false;
}

/// Finds the latest reading for a normalized parameter key (`TEMP`, `TURB`, `PH`, `ICA`).
SensorReading? findSensorReading(List<SensorReading> readings, String key) {
  final target = key.toUpperCase();
  for (final r in readings) {
    final t = r.sensorType.toUpperCase();
    if (target == 'PH') {
      if (t == 'PH') return r;
    } else if (t.contains(target)) {
      return r;
    }
  }
  return null;
}

/// Matches a raw sensorType string against a normalized key (`TEMP`, `TURB`, `PH`, `ICA`).
bool matchesSensorType(String sensorType, String key) {
  final t = sensorType.toUpperCase();
  final target = key.toUpperCase();
  if (target == 'PH') return t == 'PH';
  return t.contains(target);
}

/// Formats a relative time string for the most recent reading in [readings].
String formatRelativeTimestamp(BuildContext context, String timestamp) {
  final parsed = DateTime.tryParse(timestamp)?.toLocal();
  if (parsed == null) return '';
  final diff = DateTime.now().difference(parsed);
  if (diff.inMinutes < 1) return context.tr('operator.timeNow');
  if (diff.inMinutes < 60) {
    return context.tr('operator.timeMinsAgo', {'n': diff.inMinutes});
  }
  if (diff.inHours < 24) {
    return context.tr('operator.timeHoursAgo', {'n': diff.inHours});
  }
  return context.tr('operator.timeDaysAgo', {'n': diff.inDays});
}

/// Consistent loading view for operator screens.
class OperatorLoadingView extends StatelessWidget {
  const OperatorLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: kPrimary),
          const SizedBox(height: 12),
          Text(
            context.tr('common.loading'),
            style: const TextStyle(fontSize: 13, color: kTextSecondary),
          ),
        ],
      ),
    );
  }
}

/// Consistent offline / error / empty state view with optional retry action.
class OperatorStateView extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback? onRetry;

  const OperatorStateView({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.onRetry,
  });

  factory OperatorStateView.offline(
    BuildContext context, {
    required VoidCallback onRetry,
  }) {
    return OperatorStateView(
      icon: Icons.wifi_off_rounded,
      iconColor: kWarning,
      title: context.tr('operator.offlineTitle'),
      subtitle: context.tr('operator.offlineHint'),
      onRetry: onRetry,
    );
  }

  factory OperatorStateView.error(
    BuildContext context, {
    required String message,
    required VoidCallback onRetry,
  }) {
    return OperatorStateView(
      icon: Icons.error_outline_rounded,
      iconColor: kError,
      title: message,
      onRetry: onRetry,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 28),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: kNavy,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: kTextSecondary),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(context.tr('common.retry')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kNavy,
                  side: const BorderSide(color: kBorder),
                  minimumSize: const Size(140, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
