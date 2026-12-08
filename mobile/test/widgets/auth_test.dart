import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/core/networking/api_exception.dart';
import 'package:quickbite/core/providers.dart';
import 'package:quickbite/features/auth/application/auth_controller.dart';
import 'package:quickbite/features/auth/presentation/auth_screens.dart';

import '../support/fixtures.dart';
import '../support/harness.dart';

void main() {
  testWidgets('sign-in validates the form before calling the server', (
    tester,
  ) async {
    final app = TestApp();
    await app.pump(tester, const SignInScreen());

    await tester.tap(find.text('Sign in').last);
    await tester.pump();

    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(app.auth.signInCalls, 0);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'not-an-email',
    );
    await tester.tap(find.text('Sign in').last);
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
  });

  testWidgets('sign-in shows the server message when credentials are wrong', (
    tester,
  ) async {
    final app = TestApp(
      auth: FakeAuthRepository(
        signInError: const ApiException(
          code: 'INVALID_CREDENTIALS',
          message: 'Email or password is incorrect.',
          status: 401,
        ),
      ),
    );
    await app.pump(tester, const SignInScreen());

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'demo@quickbite.test',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'wrong-password-1',
    );
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();

    expect(app.auth.signInCalls, 1);
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    expect(app.container.read(authControllerProvider), isA<SignedOut>());
  });

  testWidgets('successful sign-in moves the app to signed in', (tester) async {
    final app = TestApp();
    await app.pump(tester, const SignInScreen());

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'demo@quickbite.test',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'Correct-horse-1',
    );
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();

    final state = app.container.read(authControllerProvider);
    expect(state, isA<SignedIn>());
    expect((state as SignedIn).user.email, demoUser.email);
  });

  testWidgets('an expired session signs the customer out with an explanation', (
    tester,
  ) async {
    final app = TestApp(auth: FakeAuthRepository(user: demoUser));
    await app.pump(tester, const SignInScreen());
    await tester.pumpAndSettle();
    expect(app.container.read(authControllerProvider), isA<SignedIn>());

    // What ApiClient does when a refresh token is rejected.
    app.container.read(apiClientProvider).onSessionEnded!.call();
    await tester.pumpAndSettle();

    expect(app.container.read(authControllerProvider), isA<SignedOut>());
    expect(
      find.text('Your session has ended. Please sign in again.'),
      findsOneWidget,
    );
  });

  test('new passwords need length, a letter and a number', () {
    expect(validateNewPassword('short1'), isNotNull);
    expect(validateNewPassword('onlyletters'), isNotNull);
    expect(validateNewPassword('1234567890'), isNotNull);
    expect(validateNewPassword('quickbite2026'), isNull);
  });
}
