/// Address of the web app that the QR of a certificate opens. Override it with
/// --dart-define=PUBLIC_WEB_URL=... when the app is published somewhere else.
const String publicWebUrl = String.fromEnvironment('PUBLIC_WEB_URL',
    defaultValue: 'https://yakucontrol-v2.web.app');

/// Public page where anyone can verify a certificate without signing in.
String verifyUrl(String publicCode) => '$publicWebUrl/#/verify/$publicCode';
