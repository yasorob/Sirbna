import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/update_check.dart';
import '../l10n/strings.dart';
import '../theme.dart';

/// Says that a newer version is out, and gets it with one tap.
class UpdateBar extends StatelessWidget {
  const UpdateBar({super.key, required this.updates});

  final UpdateCheck updates;

  Future<void> _get() async {
    try {
      await (kIsWeb
          ? launchUrl(Uri.parse(S.webUrl), webOnlyWindowName: '_self')
          : launchUrl(
              Uri.parse(S.downloadUrl),
              mode: LaunchMode.externalApplication,
            ));
    } on Exception catch (e) {
      debugPrint("Couldn't open the update: $e");
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: updates,
        builder: (context, _) {
          if (!updates.isOut) return const SizedBox.shrink();
          final s = S.of(context);
          final palette = context.palette;
          return Material(
            color: palette.soft,
            child: InkWell(
              onTap: _get,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4),
                child: Row(
                  children: [
                    Icon(Icons.download_rounded, color: palette.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        kIsWeb ? s.updateWeb : s.updateOut,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    TextButton(onPressed: _get, child: Text(s.updateNow)),
                    IconButton(
                      tooltip: s.close,
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: updates.close,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}
