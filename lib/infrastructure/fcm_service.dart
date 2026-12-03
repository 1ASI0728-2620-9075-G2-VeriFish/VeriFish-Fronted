import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:yaku_frontend/config/api_config.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';

/// Foreground push alert surfaced in-app so the operator can jump to the pond.
class PushAlertEvent {
  final String title;
  final String body;
  final int? pondId;
  final String category;
  final String type;

  const PushAlertEvent({
    required this.title,
    required this.body,
    this.pondId,
    this.category = 'THRESHOLD',
    this.type = '',
  });

  bool get isPreventive => category.toUpperCase() == 'PREVENTIVE_PH';

  bool get isCritical => type.toUpperCase() == 'CRITICAL';

  String get targetRoute =>
      pondId != null ? '/op/pond/$pondId' : '/op/alerts';
}

class FcmService {
  static final StreamController<String> _openedRouteController =
      StreamController<String>.broadcast();
  static final StreamController<PushAlertEvent> _foregroundAlertController =
      StreamController<PushAlertEvent>.broadcast();

  static StreamSubscription<RemoteMessage>? _onMessageSub;
  static StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  static StreamSubscription<String>? _onTokenRefreshSub;

  static int? _currentUserId;
  static bool _listenersInitialized = false;
  static bool _initialMessageChecked = false;
  static String? _pendingRoute;

  /// Emits an operator route (e.g. `/op/pond/42`) when a push notification is
  /// tapped while the app is in background or launched from terminated state.
  static Stream<String> get openedRouteStream => _openedRouteController.stream;

  /// Emits an alert event when a push notification arrives while the app is open.
  static Stream<PushAlertEvent> get foregroundAlertStream =>
      _foregroundAlertController.stream;

  /// Extracts a positive pond id from FCM `data` payload keys.
  static int? extractPondId(Map<String, dynamic> data) {
    final raw = data['pondId'] ?? data['pond_id'] ?? data['estanqueId'];
    if (raw == null) return null;
    final id = raw is int ? raw : int.tryParse(raw.toString().trim());
    if (id == null || id <= 0) return null;
    return id;
  }

  /// Resolves the target operator route for a notification payload.
  static String routeForMessageData(Map<String, dynamic> data) {
    final pondId = extractPondId(data);
    return pondId != null ? '/op/pond/$pondId' : '/op/alerts';
  }

  /// Returns and clears any push route that arrived before the UI attached.
  static String? consumePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  static Future<void> initializeAndSendToken(int userId) async {
    _currentUserId = userId;
    await ensurePushListenersInitialized();
    try {
      final messaging = FirebaseMessaging.instance;

      final settings = await messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        final token = await messaging.getToken();
        if (token != null) {
          await _sendToken(userId, token);
        }
      }
    } catch (e) {
      debugPrint('Error initializing FCM or sending token: $e');
    }
  }

  /// Wires foreground, background-tap, terminated-launch and token-refresh
  /// handlers once. Safe to call when Firebase is unavailable (tests / web).
  static Future<void> ensurePushListenersInitialized() async {
    if (_listenersInitialized) return;
    try {
      final messaging = FirebaseMessaging.instance;
      _listenersInitialized = true;

      _onTokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        final uid = _currentUserId;
        if (uid != null && uid > 0) {
          _sendToken(uid, newToken);
        }
      });

      _onMessageSub = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title ?? 'YakuControl';
        final body = message.notification?.body ?? '';
        _emitForeground(
          title: title,
          body: body,
          data: message.data,
        );
      });

      _onMessageOpenedSub =
          FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _emitOpened(message.data);
      });

      if (!_initialMessageChecked) {
        _initialMessageChecked = true;
        final initial = await messaging.getInitialMessage();
        if (initial != null) {
          _emitOpened(initial.data);
        }
      }
    } catch (e) {
      _listenersInitialized = false;
      debugPrint('FCM listeners skipped: $e');
    }
  }

  static Future<void> _sendToken(int userId, String token) async {
    try {
      await httpClient.post(
        ApiEndpoints.deviceTokens(userId),
        data: {'fcmToken': token},
      );
    } catch (e) {
      debugPrint('Error sending FCM token: $e');
    }
  }

  static void _emitForeground({
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) {
    _foregroundAlertController.add(
      PushAlertEvent(
        title: title,
        body: body,
        pondId: extractPondId(data),
        category: data['category']?.toString() ?? 'THRESHOLD',
        type: data['type']?.toString() ?? '',
      ),
    );
  }

  static void _emitOpened(Map<String, dynamic> data) {
    final route = routeForMessageData(data);
    if (_openedRouteController.hasListener) {
      _openedRouteController.add(route);
    } else {
      _pendingRoute = route;
    }
  }

  @visibleForTesting
  static void dispatchForegroundMessage({
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
  }) {
    _emitForeground(title: title, body: body, data: data);
  }

  @visibleForTesting
  static void dispatchOpenedMessage(Map<String, dynamic> data) {
    _emitOpened(data);
  }

  @visibleForTesting
  static Future<void> resetForTesting() async {
    await _onMessageSub?.cancel();
    await _onMessageOpenedSub?.cancel();
    await _onTokenRefreshSub?.cancel();
    _onMessageSub = null;
    _onMessageOpenedSub = null;
    _onTokenRefreshSub = null;
    _listenersInitialized = false;
    _initialMessageChecked = false;
    _currentUserId = null;
    _pendingRoute = null;
  }
}
