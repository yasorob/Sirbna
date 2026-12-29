import 'package:flutter/material.dart';

import '../data/family_repository.dart';
import '../theme.dart';

/// Runs [action]. If the server refuses or can't be reached, shows why.
/// Returns whether it worked.
Future<bool> runOrExplain(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } on FamilyException catch (e) {
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: SirbnaColors.danger,
        content: Text(e.message),
      ),
    );
    return false;
  }
}
