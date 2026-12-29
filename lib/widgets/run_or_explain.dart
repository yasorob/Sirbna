import 'package:flutter/material.dart';

import '../data/family_repository.dart';
import '../l10n/strings.dart';
import '../theme.dart';

/// Runs [action]. If the server refuses or can't be reached, shows why.
/// Returns whether it worked.
Future<bool> runOrExplain(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  try {
    await action();
    return true;
  } on FamilyException catch (e) {
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: SirbnaColors.danger,
        content: Text(
          s.error(e.error),
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
    return false;
  }
}

/// Asks before something that others will notice or that can't be undone.
Future<bool> askFirst(
  BuildContext context, {
  required String title,
  required String note,
  required String yes,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(note),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(S.of(context).cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return answer ?? false;
}
