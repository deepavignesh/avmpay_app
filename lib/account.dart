import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_lock.dart';
import 'store.dart';
import 'style.dart';
import 'wallet.dart';

const privacyPolicyUrl = 'https://www.avmbazaar.in/privacy';

/// Opens a page of the AVM bazaar website in the browser.
Future<void> openWebPage(BuildContext context, String url) async {
  final opened = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Could not open $url')));
  }
}

/// The privacy policy link, shown on every page.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: muted,
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 13),
      ),
      onPressed: () => openWebPage(context, privacyPolicyUrl),
      child: const Text('Privacy policy'),
    );
  }
}

enum _AuthMode { phone, signIn, register, forgot, reset }

/// A page body that scrolls, stays narrow on wide screens and clears the keyboard.
Widget _pageBody(Widget child) => SafeArea(
  child: Align(
    alignment: Alignment.topCenter,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: child,
      ),
    ),
  ),
);

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.enabled,
    required this.validator,
    this.helper,
    this.isNew = false,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool enabled, isNew;
  final FormFieldValidator<String> validator;
  final VoidCallback? onSubmitted;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    enabled: widget.enabled,
    obscureText: hidden,
    autocorrect: false,
    enableSuggestions: false,
    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
    autofillHints: [
      widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
    ],
    textInputAction: widget.onSubmitted == null
        ? TextInputAction.next
        : TextInputAction.done,
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.helper,
      errorMaxLines: 2,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: hidden ? 'Show password' : 'Hide password',
        onPressed: () => setState(() => hidden = !hidden),
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
    validator: widget.validator,
    onFieldSubmitted: widget.onSubmitted == null
        ? null
        : (_) => widget.onSubmitted!(),
  );
}

/// Login, registration and password reset. Pops with true once signed in.
class AuthPage extends StatefulWidget {
  const AuthPage({
    super.key,
    required this.store,
    this.onWalletSignIn,
    this.recoveryEmail,
  });

  final Store store;
  final Future<void> Function()? onWalletSignIn;
  final String? recoveryEmail;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  late final email = TextEditingController(text: widget.recoveryEmail);
  final password = TextEditingController();
  final confirm = TextEditingController();
  final resetLink = TextEditingController();
  final phone = TextEditingController();
  final code = TextEditingController();
  late var mode = widget.recoveryEmail != null ? _AuthMode.forgot : loginMode;
  String? codeSentTo;
  int resendIn = 0;
  Timer? resendTimer;
  var form = GlobalKey<FormState>();
  bool busy = false;
  bool failed = false;
  String feedback = '';

  _AuthMode get loginMode =>
      widget.store.phoneSignIn ? _AuthMode.phone : _AuthMode.signIn;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    confirm.dispose();
    resetLink.dispose();
    phone.dispose();
    code.dispose();
    resendTimer?.cancel();
    super.dispose();
  }

  /// The 10 digits of an Indian mobile number, however it was typed, or null.
  static String? phoneDigits(String? value) {
    var digits = (value ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return RegExp(r'^[6-9]\d{9}$').hasMatch(digits) ? digits : null;
  }

  static String? emailError(String? value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value?.trim() ?? '')
      ? null
      : 'Enter a valid email address.';

  static String? newPasswordError(String? value) {
    if (value == null || value.isEmpty) return 'Enter a password.';
    if (value.length < 12) return 'Use at least 12 characters.';
    if (utf8.encode(value).length > 256) return 'Use a shorter password.';
    return null;
  }

  void startResendTimer() {
    resendTimer?.cancel();
    setState(() => resendIn = 30);
    resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => resendIn--);
      if (resendIn <= 0) timer.cancel();
    });
  }

  Future<void> sendCode() async {
    final number = phoneDigits(phone.text)!;
    await widget.store.requestOtp(number);
    if (!mounted) return;
    code.clear();
    setState(() {
      codeSentTo = number;
      failed = false;
      feedback = 'We sent a 6-digit code to your WhatsApp.';
    });
    startResendTimer();
  }

  Future<void> verifyCode() async {
    await widget.store.verifyOtp(codeSentTo!, code.text.trim());
    if (mounted) Navigator.pop(context, true);
  }

  void changeMode(_AuthMode next, {String message = ''}) {
    resendTimer?.cancel();
    setState(() {
      mode = next;
      form = GlobalKey<FormState>();
      password.clear();
      confirm.clear();
      resetLink.clear();
      code.clear();
      codeSentTo = null;
      resendIn = 0;
      failed = false;
      feedback = message;
    });
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
      feedback = '';
    });
    try {
      await task();
    } catch (error) {
      if (mounted) {
        setState(() {
          failed = true;
          feedback = error is WalletFlowError
              ? error.message
              : actionError(error);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? get resetToken {
    final link = Uri.tryParse(resetLink.text.trim());
    final backend = widget.store.endpoint('resetPassword');
    if (link == null ||
        !link.hasAuthority ||
        link.scheme != backend.scheme ||
        link.origin != backend.origin ||
        link.userInfo.isNotEmpty ||
        link.path != '/account-action') {
      return null;
    }
    return RegExp(r'^reset=([0-9a-f]{64})(?:&from=admin)?$')
        .firstMatch(link.fragment)
        ?.group(1);
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final address = email.text.trim();
    switch (mode) {
      case _AuthMode.phone:
        await (codeSentTo == null ? sendCode() : verifyCode());
      case _AuthMode.signIn:
        await widget.store.signIn(address, password.text);
        if (mounted) Navigator.pop(context, true);
      case _AuthMode.register:
        await widget.store.call('register', {
          'email': address,
          'password': password.text,
        });
        if (mounted) {
          changeMode(
            _AuthMode.signIn,
            message: 'Check your email for a verification link, then sign in.',
          );
        }
      case _AuthMode.forgot:
        await widget.store.call('requestPasswordReset', {'email': address});
        if (mounted) {
          setState(() {
            feedback =
                'If an account matches, a reset link will arrive by email.';
          });
        }
      case _AuthMode.reset:
        await widget.store.call('resetPassword', {
          'token': resetToken!,
          'password': password.text,
        });
        if (widget.recoveryEmail != null) await widget.store.forgetSession();
        if (!mounted) return;
        if (widget.recoveryEmail != null) {
          Navigator.pop(context, true);
        } else {
          changeMode(
            _AuthMode.signIn,
            message: 'Password updated. Sign in with your new password.',
          );
        }
    }
  }

  /// Where the back arrow goes inside this page, or null to leave it.
  _AuthMode? get previous => switch (mode) {
    _AuthMode.phone => codeSentTo == null ? null : _AuthMode.phone,
    _AuthMode.signIn => null,
    _AuthMode.register => loginMode,
    _AuthMode.forgot => widget.recoveryEmail == null ? _AuthMode.signIn : null,
    _AuthMode.reset => _AuthMode.forgot,
  };

  Widget emailField({VoidCallback? onSubmitted}) => TextFormField(
    key: const ValueKey('email'),
    controller: email,
    enabled: !busy,
    decoration: const InputDecoration(
      labelText: 'Email',
      prefixIcon: Icon(Icons.mail_outline),
    ),
    keyboardType: TextInputType.emailAddress,
    textInputAction: onSubmitted == null
        ? TextInputAction.next
        : TextInputAction.done,
    autofillHints: const [AutofillHints.email],
    autocorrect: false,
    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
    validator: emailError,
    onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
  );

  List<Widget> get fields => switch (mode) {
    _AuthMode.phone when codeSentTo == null => [
      TextFormField(
        key: const ValueKey('phone'),
        controller: phone,
        enabled: !busy,
        decoration: const InputDecoration(
          labelText: 'Mobile number',
          prefixText: '+91 ',
          prefixIcon: Icon(Icons.phone_outlined),
        ),
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumberNational],
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
          LengthLimitingTextInputFormatter(16),
        ],
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        validator: (value) => phoneDigits(value) == null
            ? 'Enter your 10-digit mobile number.'
            : null,
        onFieldSubmitted: (_) => run(submit),
      ),
    ],
    _AuthMode.phone => [
      TextFormField(
        key: const ValueKey('code'),
        controller: code,
        enabled: !busy,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: '6-digit code',
          prefixIcon: Icon(Icons.pin_outlined),
        ),
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        validator: (value) => RegExp(r'^\d{6}$').hasMatch(value ?? '')
            ? null
            : 'Enter the 6-digit code.',
        onFieldSubmitted: (_) => run(submit),
      ),
    ],
    _AuthMode.signIn => [
      emailField(),
      gap(14),
      _PasswordField(
        key: const ValueKey('password'),
        controller: password,
        label: 'Password',
        enabled: !busy,
        validator: (value) =>
            value == null || value.isEmpty ? 'Enter your password.' : null,
        onSubmitted: () => run(submit),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 12)),
          onPressed: busy ? null : () => changeMode(_AuthMode.forgot),
          child: const Text('Forgot password?'),
        ),
      ),
    ],
    _AuthMode.forgot => [emailField(onSubmitted: () => run(submit))],
    _AuthMode.register || _AuthMode.reset => [
      if (mode == _AuthMode.register)
        emailField()
      else
        TextFormField(
          key: const ValueKey('link'),
          controller: resetLink,
          enabled: !busy,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'Reset link',
            prefixIcon: Icon(Icons.link),
          ),
          validator: (_) => resetToken == null
              ? 'Paste the full reset link from AVM bazaar.'
              : null,
        ),
      gap(14),
      _PasswordField(
        key: const ValueKey('new-password'),
        controller: password,
        label: mode == _AuthMode.reset ? 'New password' : 'Password',
        helper: 'At least 12 characters',
        enabled: !busy,
        isNew: true,
        validator: newPasswordError,
      ),
      gap(14),
      _PasswordField(
        key: const ValueKey('confirm'),
        controller: confirm,
        label: 'Confirm password',
        enabled: !busy,
        isNew: true,
        validator: (value) => value == null || value.isEmpty
            ? 'Enter the password again.'
            : value == password.text
            ? null
            : 'Passwords do not match.',
        onSubmitted: () => run(submit),
      ),
    ],
  };

  Widget link(String question, String label, VoidCallback onPressed) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      t(question, color: muted),
      TextButton(onPressed: busy ? null : onPressed, child: Text(label)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final byPhone = mode == _AuthMode.phone;
    final login = byPhone || mode == _AuthMode.signIn;
    final codeStep = byPhone && codeSentTo != null;
    final (title, detail, action) = switch (mode) {
      _AuthMode.phone when codeStep => (
        'Enter your code',
        'We sent it to +91 $codeSentTo on WhatsApp.',
        'Verify and sign in',
      ),
      _AuthMode.phone => (
        'Sign in or register',
        'We will send a code to your WhatsApp. If you are new, this creates your account.',
        'Send code on WhatsApp',
      ),
      _AuthMode.signIn => (
        'Welcome back',
        'Sign in to buy gift vouchers and see your orders.',
        'Sign in',
      ),
      _AuthMode.register => (
        'Create your account',
        'We will email you a link to confirm your address.',
        'Create account',
      ),
      _AuthMode.forgot => (
        'Reset your password',
        'Enter your email and we will send you a reset link.',
        'Send reset link',
      ),
      _AuthMode.reset => (
        'Choose a new password',
        'Paste the reset link from your email.',
        'Save new password',
      ),
    };
    final back = previous;
    return PopScope(
      canPop: !busy && back == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy && back != null) changeMode(back);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: back == null ? 'Close' : 'Back',
            icon: Icon(back == null ? Icons.close : Icons.arrow_back),
            onPressed: busy
                ? null
                : back == null
                ? () => Navigator.pop(context)
                : () => changeMode(back),
          ),
        ),
        body: _pageBody(
          AutofillGroup(
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: Mark(size: 64)),
                  gap(18),
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.5,
                      ),
                    ),
                  ),
                  gap(6),
                  Text(
                    detail,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: muted, height: 1.4),
                  ),
                  gap(24),
                  if (login && !codeStep && widget.store.phoneSignIn) ...[
                    SegmentedButton<_AuthMode>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: _AuthMode.phone,
                          label: Text('Mobile'),
                          icon: Icon(Icons.phone_outlined),
                        ),
                        ButtonSegment(
                          value: _AuthMode.signIn,
                          label: Text('Email'),
                          icon: Icon(Icons.mail_outline),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: busy
                          ? null
                          : (next) => changeMode(next.first),
                    ),
                    gap(18),
                  ],
                  ...fields,
                  if (feedback.isNotEmpty) ...[
                    gap(14),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: failed ? errorSurface : raisedSurface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: t(
                          feedback,
                          color: failed ? errorInk : successInk,
                        ),
                      ),
                    ),
                  ],
                  gap(18),
                  FilledButton(
                    onPressed: busy ? null : () => run(submit),
                    child: Text(busy ? 'Please wait…' : action),
                  ),
                  if (codeStep)
                    TextButton(
                      onPressed: busy || resendIn > 0
                          ? null
                          : () => run(sendCode),
                      child: Text(
                        resendIn > 0
                            ? 'Resend code in ${resendIn}s'
                            : 'Resend code',
                      ),
                    ),
                  if (codeStep)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => changeMode(_AuthMode.phone),
                      child: const Text('Change number'),
                    ),
                  if (login && !codeStep && widget.onWalletSignIn != null) ...[
                    gap(10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              await widget.onWalletSignIn!();
                              if (context.mounted) Navigator.pop(context, true);
                            }),
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('Sign in with AVM wallet'),
                    ),
                  ],
                  gap(10),
                  if (login && !codeStep)
                    link(
                      byPhone ? 'Prefer email?' : 'New to AVM bazaar?',
                      'Create an account',
                      () => changeMode(_AuthMode.register),
                    ),
                  if (mode == _AuthMode.register)
                    link(
                      'Already have an account?',
                      'Sign in',
                      () => changeMode(_AuthMode.signIn),
                    ),
                  if (mode == _AuthMode.forgot)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => changeMode(_AuthMode.reset),
                      child: const Text('I have a reset link'),
                    ),
                  if (mode == _AuthMode.register || byPhone)
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        t(
                          'By continuing, you agree to our ',
                          color: muted,
                          size: 13,
                        ),
                        InkWell(
                          onTap: () => openWebPage(context, privacyPolicyUrl),
                          child: t(
                            'Privacy policy',
                            color: accent,
                            size: 13,
                            weight: FontWeight.w600,
                          ),
                        ),
                        t('.', color: muted, size: 13),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.store, required this.profile});
  final Store store;
  final Json profile;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Json profile = widget.profile;
  late final name = TextEditingController(text: text('name'));
  final form = GlobalKey<FormState>();
  bool busy = false;
  bool lockAvailable = false, lockOn = false;

  String text(String key) => (profile[key] as String?) ?? '';
  bool get verified => profile['emailVerified'] == true;
  bool get active => profile['status'] == 'active';

  @override
  void initState() {
    super.initState();
    name.addListener(() => setState(() {}));
    () async {
      final available = await AppLock.available();
      final enabled = await AppLock.enabled();
      if (mounted) {
        setState(() {
          lockAvailable = available;
          lockOn = enabled;
        });
      }
    }();
  }

  Future<void> setLock(bool value) async {
    // Turning the lock on or off both need the owner's fingerprint, face or PIN.
    if (!await AppLock.unlock()) return;
    await AppLock.setEnabled(value);
    if (mounted) setState(() => lockOn = value);
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        say(error is WalletFlowError ? error.message : actionError(error));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveName() async {
    if (!form.currentState!.validate()) return;
    final saved = await widget.store.call('updateProfile', {
      'name': name.text.trim(),
    });
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => profile = {...profile, 'name': saved['name']});
    name.text = text('name');
    say('Profile saved.');
  }

  Future<void> resendVerification() async {
    await widget.store.call('resendVerification');
    if (mounted) say('Verification email sent.');
  }

  Future<void> checkVerification() async {
    final updated = await widget.store.call('profile');
    if (!mounted) return;
    setState(() => profile = updated);
    say(verified ? 'Email verified.' : 'Your email is not verified yet.');
  }

  Future<void> resetPassword() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AuthPage(store: widget.store, recoveryEmail: text('email')),
      ),
    );
    if (mounted && changed == true) Navigator.pop(context);
  }

  Future<void> openPortal() async {
    final portal = widget.store.endpoint('profile').resolve('/admin/');
    if (!await launchUrl(portal, mode: LaunchMode.externalApplication)) {
      throw const WalletFlowError('Could not open the administration portal.');
    }
  }

  Future<void> logout({bool all = false}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(all ? 'Sign out on all devices?' : 'Sign out?'),
        content: Text(
          all
              ? 'This ends your current session and sessions on other devices.'
              : 'You will need to sign in again to buy or view vouchers.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(all ? 'Sign out everywhere' : 'Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.store.endSession(all: all);
    if (mounted) Navigator.pop(context);
  }

  Widget chip(String label, {required bool good}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: raisedSurface,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          good ? Icons.check_circle : Icons.error_outline,
          size: 14,
          color: good ? successInk : accent,
        ),
        hgap(6),
        t(label, size: 12, weight: FontWeight.w600),
      ],
    ),
  );

  Widget section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: box(
      pad: 18,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: t(title, size: 16, weight: FontWeight.w700),
          ),
          gap(10),
          ...children,
        ],
      ),
    ),
  );

  Widget row(
    IconData icon,
    String title,
    Future<void> Function()? onTap, {
    String? detail,
    Color color = ink,
    bool external = false,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    enabled: !busy,
    leading: Icon(icon, color: color == ink ? muted : color),
    title: Text(title, style: TextStyle(color: color)),
    subtitle: detail == null ? null : Text(detail),
    trailing: Icon(
      external ? Icons.open_in_new : Icons.chevron_right,
      size: 18,
    ),
    onTap: busy || onTap == null ? null : () => run(onTap),
  );

  @override
  Widget build(BuildContext context) {
    final email = text('email'), phone = text('phone');
    final contact = phone.isNotEmpty ? phone : email;
    final heading = text('name').isNotEmpty
        ? text('name')
        : contact.isNotEmpty
        ? contact
        : 'Wallet account';
    final lastSignIn = DateTime.tryParse(text('lastSignIn'));
    final address = widget.store.address;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: _pageBody(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              box(
                pad: 20,
                Column(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: accentSurface,
                      child: text('name').isEmpty
                          ? const Icon(
                              Icons.person_outline,
                              color: accent,
                              size: 32,
                            )
                          : t(
                              text('name').characters.first.toUpperCase(),
                              size: 28,
                              color: accent,
                              weight: FontWeight.w800,
                            ),
                    ),
                    gap(12),
                    Text(
                      heading,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    for (final line in {phone, email})
                      if (line.isNotEmpty && line != heading)
                        Text(
                          line,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: muted, height: 1.5),
                        ),
                    gap(12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        chip(
                          active ? 'Active' : 'Account ${profile['status']}',
                          good: active,
                        ),
                        if (email.isNotEmpty)
                          chip(
                            verified ? 'Email verified' : 'Email not verified',
                            good: verified,
                          ),
                      ],
                    ),
                    if (lastSignIn != null) ...[
                      gap(12),
                      t(
                        'Last sign-in: ${dateTime(lastSignIn.millisecondsSinceEpoch)}',
                        color: muted,
                        size: 12,
                      ),
                    ],
                  ],
                ),
              ),
              if (email.isNotEmpty && !verified)
                section('Verify your email', [
                  t(
                    'Open the link we emailed to $email. Check your spam folder if you cannot find it.',
                    color: muted,
                  ),
                  gap(12),
                  FilledButton(
                    onPressed: busy ? null : () => run(checkVerification),
                    child: const Text('I have verified'),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => run(resendVerification),
                    child: const Text('Send the email again'),
                  ),
                ]),
              section('Personal details', [
                Form(
                  key: form,
                  child: TextFormField(
                    controller: name,
                    enabled: !busy && active,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: const InputDecoration(
                      labelText: 'Display name',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter your name.'
                        : null,
                    onFieldSubmitted: (_) => run(saveName),
                  ),
                ),
                gap(8),
                FilledButton(
                  onPressed: busy || !active || name.text.trim() == text('name')
                      ? null
                      : () => run(saveName),
                  child: const Text('Save changes'),
                ),
              ]),
              if (address.isNotEmpty)
                section('AVM wallet', [
                  Row(
                    children: [
                      Expanded(child: SelectableText(address)),
                      IconButton(
                        tooltip: 'Copy wallet address',
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: address));
                          if (mounted) say('Wallet address copied.');
                        },
                      ),
                    ],
                  ),
                ]),
              section('Security', [
                if (lockAvailable)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Unlock with fingerprint or face'),
                    subtitle: const Text('Asked when you open the app.'),
                    value: lockOn,
                    onChanged: busy
                        ? null
                        : (value) => run(() => setLock(value)),
                  ),
                if (email.isNotEmpty)
                  row(
                    Icons.lock_reset,
                    'Reset password',
                    resetPassword,
                    detail: 'We will email you a link.',
                  ),
                row(
                  Icons.devices_outlined,
                  'Sign out everywhere',
                  () => logout(all: true),
                  detail: 'Ends your sessions on all devices.',
                ),
              ]),
              section('More', [
                if (text('role').isNotEmpty && verified)
                  row(
                    Icons.admin_panel_settings_outlined,
                    'Administrative dashboard',
                    openPortal,
                    external: true,
                  ),
                row(
                  Icons.privacy_tip_outlined,
                  'Privacy policy',
                  () => openWebPage(context, privacyPolicyUrl),
                  external: true,
                ),
              ]),
              gap(18),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: busy ? null : () => run(logout),
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
