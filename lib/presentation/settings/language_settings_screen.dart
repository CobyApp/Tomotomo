import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/locale/languages.dart';
import '../../core/ui/app_settings_tile.dart';
import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_status_views.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../domain/entities/profile.dart';
import '../../domain/repositories/profile_repository.dart';
import '../locale/l10n_context.dart';
import '../locale/locale_notifier.dart';

/// Single local user id (no auth).
const String _localUserId = 'local';

/// The app's language: the phone's by default, or one picked here. Which
/// language to practise is not a setting: every friend has their own.
class LanguageSettingsScreen extends StatelessWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PaperScaffold(
      title: context.tr('languageMenuTitle'),
      transparentBackground: false,
      body: FutureBuilder<Profile?>(
        future: context.read<ProfileRepository>().getProfile(_localUserId),
        builder: (context, snap) {
          if (!snap.hasData) return const PaperLoadingBody();
          final profile = snap.data;
          if (profile == null) {
            return Center(
              child: Text(
                context.tr('profileEditLoadError'),
                style: TextStyle(color: context.paper.inkSoft),
              ),
            );
          }
          final p = context.paper;
          final locale = context.watch<LocaleNotifier>();

          Widget tile(
            String label,
            bool selected,
            VoidCallback onTap, {
            String? subtitle,
          }) {
            return AppSettingsNavTile(
              title: label,
              subtitle: subtitle,
              showChevron: false,
              trailing: selected
                  ? Icon(
                      Icons.check_circle_rounded,
                      color: p.coralDeep,
                      size: 24,
                    )
                  : null,
              onTap: onTap,
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageH,
              AppSpacing.pageTop,
              AppSpacing.pageH,
              AppSpacing.pageBottom,
            ),
            children: [
              AppSettingsPanel(
                dividerIndent: 16,
                children: [
                  tile(
                    context.tr('languageFollowDevice'),
                    locale.followsDevice,
                    () => context.read<LocaleNotifier>().setAppLanguage(
                      kFollowDevice,
                      profile,
                    ),
                    subtitle: languageEndonym(deviceLanguage()),
                  ),
                  for (final code in kSupportedLanguageList)
                    tile(
                      languageEndonym(code),
                      !locale.followsDevice && locale.languageCode == code,
                      () => context.read<LocaleNotifier>().setAppLanguage(
                        code,
                        profile,
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                child: Text(
                  context.tr('languageFriendsHint'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.inkSoft,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
