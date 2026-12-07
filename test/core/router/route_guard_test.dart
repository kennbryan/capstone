import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/core/router/app_routes.dart';
import 'package:msu_wellbeing/core/router/route_guard.dart';

GateState _state({
  bool ready = true,
  bool locked = false,
  bool onboardingSeen = true,
  bool consentValid = true,
  bool authenticated = true,
}) => GateState(
  ready: ready,
  locked: locked,
  onboardingSeen: onboardingSeen,
  consentValid: consentValid,
  authenticated: authenticated,
);

void main() {
  group('guardRedirect', () {
    test('holds on splash until ready', () {
      expect(guardRedirect(_state(ready: false), '/home'), AppRoutes.splash);
      expect(guardRedirect(_state(ready: false), AppRoutes.splash), isNull);
    });

    test('follows lock → onboarding → login → consent order', () {
      final everythingMissing = _state(
        locked: true,
        onboardingSeen: false,
        consentValid: false,
        authenticated: false,
      );
      expect(guardRedirect(everythingMissing, '/home'), AppRoutes.lock);
      expect(
        guardRedirect(
          _state(onboardingSeen: false, consentValid: false),
          '/home',
        ),
        AppRoutes.onboarding,
      );
      expect(
        guardRedirect(_state(consentValid: false, authenticated: false), '/'),
        AppRoutes.login,
      );
      expect(guardRedirect(_state(authenticated: false), '/home'), '/login');
      expect(
        guardRedirect(_state(consentValid: false), '/home'),
        AppRoutes.consent,
      );
    });

    test('logout (session and consent wiped) lands on login', () {
      final loggedOut = _state(authenticated: false, consentValid: false);
      expect(guardRedirect(loggedOut, AppRoutes.profile), AppRoutes.login);
      expect(guardRedirect(loggedOut, AppRoutes.login), isNull);
    });

    test('a signed-in user without consent stays on consent', () {
      final noConsent = _state(consentValid: false);
      expect(guardRedirect(noConsent, AppRoutes.login), AppRoutes.consent);
      expect(guardRedirect(noConsent, AppRoutes.consent), isNull);
    });

    test('leaves gate screens once everything is satisfied', () {
      expect(guardRedirect(_state(), AppRoutes.login), AppRoutes.home);
      expect(guardRedirect(_state(), AppRoutes.splash), AppRoutes.home);
      expect(guardRedirect(_state(), '/learn/breathing'), isNull);
    });

    test('crisis screen is reachable before sign-in', () {
      final signedOut = _state(authenticated: false, consentValid: false);
      expect(guardRedirect(signedOut, AppRoutes.crisis), isNull);
    });
  });
}
