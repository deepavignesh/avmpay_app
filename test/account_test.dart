import 'package:avm_bazaar/account.dart';
import 'package:avm_bazaar/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _profile = <String, dynamic>{
  'email': 'fixture@example.test',
  'name': '',
  'emailVerified': false,
  'phone': '',
  'phoneVerified': false,
  'uid': 'u',
  'status': 'active',
  'lastSignIn': '2026-12-15T09:23:26.000Z',
  'role': '',
  'hasPassword': true,
};

class _AccountStore extends Store {
  final calls = <(String, Json)>[];

  @override
  Future<void> endSession({bool all = false}) async {
    await call(all ? 'endSessions' : 'logout');
  }

  @override
  Future<Json> call(String name, [Json? data]) async {
    calls.add((name, data ?? {}));
    if (name == 'updateProfile') return {'name': data!['name']};
    if (name == 'profile') return {..._profile, 'emailVerified': true};
    return {'accepted': true};
  }

  @override
  Future<void> signIn(String email, String password) async {
    await call('login', {'email': email, 'password': password});
  }

  @override
  Future<void> verifyOtp(String phone, String code) async {
    await call('verifyOtp', {'phone': phone, 'code': code});
  }
}

const _password = 'fixture-password-123';

Future<_AccountStore> _open(
  WidgetTester tester,
  Widget Function(Store) page, {
  bool phone = true,
  Size size = const Size(360, 740),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/local_auth'),
    (_) async => false,
  );
  SharedPreferences.setMockInitialValues({});
  final loader = FontLoader('Inter')
    ..addFont(rootBundle.load('assets/Inter.ttf'));
  await loader.load();
  final store = _AccountStore()..phoneSignIn = phone;
  addTearDown(store.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: 'Inter'),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<Object?>(builder: (_) => page(store)),
          ),
          child: const Text('Open page'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open page'));
  await tester.pumpAndSettle();
  return store;
}

Future<void> _press(WidgetTester tester, String label) async {
  final button = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (widget) => widget is ButtonStyleButton || widget is ListTile,
    ),
  );
  await tester.ensureVisible(button.last);
  await tester.pumpAndSettle();
  await tester.tap(button.last);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Signs in with a mobile number and a WhatsApp code', (
    tester,
  ) async {
    final store = await _open(tester, (store) => AuthPage(store: store));
    await _enter(tester, 'Mobile number', '12345');
    await _press(tester, 'Send code on WhatsApp');
    expect(find.text('Enter your 10-digit mobile number.'), findsOneWidget);
    expect(store.calls, isEmpty);

    // The country code may be typed too, and the message goes once it is right.
    await _enter(tester, 'Mobile number', '+91 98765 43210');
    expect(find.text('Enter your 10-digit mobile number.'), findsNothing);
    await _press(tester, 'Send code on WhatsApp');
    expect(store.calls.last.$1, 'requestOtp');
    expect(store.calls.last.$2, {'phone': '9876543210'});
    expect(
      find.text('We sent it to +91 9876543210 on WhatsApp.'),
      findsOneWidget,
    );
    expect(find.text('Resend code in 30s'), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Resend code'), findsOneWidget);

    await _press(tester, 'Verify and sign in');
    expect(find.text('Enter the 6-digit code.'), findsOneWidget);
    await _enter(tester, '6-digit code', '042917');
    await _press(tester, 'Verify and sign in');
    expect(store.calls.last.$1, 'verifyOtp');
    expect(store.calls.last.$2, {'phone': '9876543210', 'code': '042917'});
    expect(find.byType(AuthPage), findsNothing);
  });

  testWidgets('Registers, recovers and signs in by email', (tester) async {
    final store = await _open(
      tester,
      (store) => AuthPage(store: store),
      phone: false,
    );
    const email = 'fixture@example.test';
    void expectCall(String name, Json data) {
      expect(store.calls.last.$1, name);
      expect(store.calls.last.$2, data);
    }

    // Mobile sign-in is hidden until the backend can send codes.
    expect(find.text('Mobile'), findsNothing);
    await _press(tester, 'Sign in');
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);

    await _press(tester, 'Create an account');
    expect(find.text('Create your account'), findsOneWidget);
    await _enter(tester, 'Email', email);
    await _enter(tester, 'Password', 'short');
    await _enter(tester, 'Confirm password', 'different');
    await _press(tester, 'Create account');
    expect(find.text('Use at least 12 characters.'), findsOneWidget);
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(store.calls, isEmpty);
    await _enter(tester, 'Password', _password);
    await _enter(tester, 'Confirm password', _password);
    await _press(tester, 'Create account');
    expectCall('register', {'email': email, 'password': _password});
    expect(find.textContaining('Check your email'), findsOneWidget);

    await _press(tester, 'Forgot password?');
    await _press(tester, 'Send reset link');
    expectCall('requestPasswordReset', {'email': email});
    await _press(tester, 'I have a reset link');
    final token = 'a' * 64;
    await _enter(
      tester,
      'Reset link',
      'https://other.example.test/account-action#reset=$token',
    );
    await _enter(tester, 'New password', _password);
    await _enter(tester, 'Confirm password', _password);
    await _press(tester, 'Save new password');
    expect(store.calls, hasLength(2));
    expect(
      find.text('Paste the full reset link from AVM bazaar.'),
      findsOneWidget,
    );
    final origin = store.endpoint('resetPassword').origin;
    await _enter(tester, 'Reset link', '$origin/account-action#reset=$token');
    await _press(tester, 'Save new password');
    expectCall('resetPassword', {'token': token, 'password': _password});

    // The eye button shows what was typed.
    await _enter(tester, 'Password', _password);
    bool hidden() => tester
        .widgetList<EditableText>(find.byType(EditableText))
        .last
        .obscureText;
    expect(hidden(), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(hidden(), isFalse);
    await _press(tester, 'Sign in');
    expectCall('login', {'email': email, 'password': _password});
    expect(find.byType(AuthPage), findsNothing);
  });

  testWidgets('Back returns to the login page before closing', (tester) async {
    await _open(tester, (store) => AuthPage(store: store), phone: false);
    await _press(tester, 'Create an account');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AuthPage), findsNothing);
  });

  testWidgets('Profile saves a name, checks verification and signs out', (
    tester,
  ) async {
    final store = await _open(
      tester,
      (store) => ProfilePage(store: store, profile: _profile),
    );
    expect(find.text('Email not verified'), findsOneWidget);
    expect(find.textContaining('Last sign-in: 15 Dec 2026, '), findsOneWidget);
    await _press(tester, 'I have verified');
    expect(find.text('Verify your email'), findsNothing);

    FilledButton save() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save changes'),
    );
    expect(save().onPressed, isNull); // nothing changed yet
    await _enter(tester, 'Display name', 'Asha');
    await _press(tester, 'Save changes');
    expect(store.calls.last.$1, 'updateProfile');
    expect(store.calls.last.$2, {'name': 'Asha'});
    expect(save().onPressed, isNull);
    await _enter(tester, 'Display name', '   ');
    expect(find.text('Enter your name.'), findsOneWidget);
    await _press(tester, 'Save changes');
    expect(
      store.calls.where((call) => call.$1 == 'updateProfile'),
      hasLength(1),
    );

    await _press(tester, 'Sign out');
    await _press(tester, 'Cancel');
    expect(find.byType(ProfilePage), findsOneWidget);
    await _press(tester, 'Sign out');
    await _press(tester, 'Sign out');
    expect(store.calls.last.$1, 'logout');
    expect(find.byType(ProfilePage), findsNothing);
  });
}
