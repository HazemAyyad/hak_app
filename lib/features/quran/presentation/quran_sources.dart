import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app_appearance.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import '../data/quran_repository.dart';
import 'quran_widgets.dart';

class QuranSourcesDialog extends StatelessWidget {
  const QuranSourcesDialog({super.key, required this.repository});

  final QuranRepository repository;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Directionality(
      textDirection:
          LocalizationScope.maybeOf(context)?.language.direction ??
          TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        scrollable: true,
        titlePadding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.paleTeal,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.menu_book_rounded, color: palette.tealHeading),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr('quran.sources.title'),
                style: qText(context, size: 19, weight: FontWeight.w800),
              ),
            ),
          ],
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        content: SizedBox(
          width: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sourceCard(
                context,
                title: context.tr('quran.sources.textTitle'),
                description: context.tr('quran.sources.textDescription'),
                link: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: palette.tealHeading,
                    textStyle: qText(context, size: 12),
                  ),
                  onPressed: () => _openSource(context),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: Text(context.tr('quran.sources.visitTanzil')),
                ),
              ),
              const SizedBox(height: 12),
              _sourceCard(
                context,
                title: context.tr('quran.sources.pagesTitle'),
                description: context.tr('quran.sources.pagesDescription'),
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                shape: const Border(),
                collapsedShape: const Border(),
                iconColor: palette.tealHeading,
                collapsedIconColor: palette.tealHeading,
                title: Text(
                  context.tr('quran.sources.details'),
                  style: qText(context, size: 12, color: palette.tealHeading),
                ),
                children: [
                  SelectableText(
                    [
                      context.tr(
                        'quran.sourceAttribution',
                        args: {
                          'sourceUrl': repository.sourceUrl,
                          'license': repository.license,
                        },
                      ),
                      context.tr('quran.mushafAttribution'),
                    ].join('\n\n'),
                    style: qText(context, size: 12, color: palette.heading),
                  ),
                ],
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: qAccentFill(context),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                textStyle: qText(context, weight: FontWeight.w800),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.pop(context),
              child: Text(context.quranLabel('إغلاق')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceCard(
    BuildContext context, {
    required String title,
    required String description,
    Widget? link,
  }) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppPalette.of(context).neutral,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppPalette.of(context).border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: qText(context, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(description, style: qText(context, size: 13)),
        if (link != null)
          Align(alignment: AlignmentDirectional.centerStart, child: link),
      ],
    ),
  );

  Future<void> _openSource(BuildContext context) async {
    try {
      if (await launchUrl(
        Uri.parse(repository.sourceUrl),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Keep the dialog usable if the device has no browser available.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('quran.sources.openFailed'))),
    );
  }
}
