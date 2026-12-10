import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Set when an auth payload looks like an account created in the last few
/// minutes. Google sign-in from the sign-in screen can create an account
/// without visiting /signup, and those travelers still need the quiz.
class FreshAccount extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final freshAccountProvider = NotifierProvider<FreshAccount, bool>(FreshAccount.new);
