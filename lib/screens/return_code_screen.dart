import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_repository.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/code_card.dart';
import '../widgets/layout.dart';
import '../widgets/run_or_explain.dart';

/// The code that brings this person back after deleting the app.
class ReturnCodeScreen extends StatefulWidget {
  const ReturnCodeScreen({super.key});

  @override
  State<ReturnCodeScreen> createState() => _ReturnCodeScreenState();
}

class _ReturnCodeScreenState extends State<ReturnCodeScreen> {
  String? _code;
  FamilyError? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repository = StoreScope.read(context).repository;
    try {
      final code = await repository.myReturnCode();
      if (!mounted) return;
      setState(() => _code = code);
      AppScope.read(context).seenReturnCode = true;
    } on FamilyException catch (e) {
      if (mounted) setState(() => _error = e.error);
    }
  }

  Future<void> _renew() async {
    final s = S.of(context);
    final repository = StoreScope.read(context).repository;
    final sure = await askFirst(
      context,
      title: s.changeCodeQuestion,
      note: s.changeCodeNote,
      yes: s.changeCode,
    );
    if (!sure || !mounted) return;
    await runOrExplain(context, () async {
      final code = await repository.newReturnCode();
      if (mounted) setState(() => _code = code);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final code = _code;
    final error = _error;
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(title: s.myReturnCode, canGoBack: true),
          Expanded(
            child: Narrow(child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(s.myReturnNote, style: text.bodyLarge),
                const SizedBox(height: 18),
                if (code != null)
                  CodeCard(code: code)
                else if (error != null)
                  OutlinedButton(
                    onPressed: () {
                      setState(() => _error = null);
                      _load();
                    },
                    child: Text(s.error(error)),
                  )
                else
                  const Center(child: CircularProgressIndicator()),
                const SizedBox(height: 16),
                Text(
                  s.returnWarning,
                  style: text.titleMedium
                      ?.copyWith(color: context.palette.danger),
                ),
                const SizedBox(height: 4),
                Text(
                  s.returnOnce,
                  style: text.bodyMedium
                      ?.copyWith(color: context.palette.muted),
                ),
                if (code != null) ...[
                  const SizedBox(height: 12),
                  TextButton(onPressed: _renew, child: Text(s.changeCode)),
                ],
              ],
            )),
          ),
        ],
      ),
    );
  }
}
