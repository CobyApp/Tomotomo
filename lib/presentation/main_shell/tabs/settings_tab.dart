import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/learning/speaker.dart';
import '../../../core/locale/languages.dart';
import '../../../core/ui/app_settings_tile.dart';
import '../../../core/ui/app_tokens.dart';
import '../../../core/ui/paper/paper_scaffold.dart';
import '../../../core/ui/paper/paper_widgets.dart';
import '../../locale/l10n_context.dart';
import '../../locale/locale_notifier.dart';
import '../../theme/theme_notifier.dart';
import '../../settings/appearance_settings_screen.dart';
import '../../settings/language_settings_screen.dart';
import '../../settings/legal_web_view_screen.dart';
import '../../settings/profile_edit_screen.dart';
import '../../points/points_balance_notifier.dart';
import '../../points/points_usage_screen.dart';
import '../../on_device/on_device_model_setup_screen.dart';
import '../../../data/on_device/on_device_model_manager.dart';
import '../../../domain/on_device/on_device_model_snapshot.dart';
import '../../../data/voice/voice_pack.dart';
import '../../settings/voice_settings_screen.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    // Rows show the current value, so the setting is readable without
    // opening it.
    final locale = context.watch<LocaleNotifier>();
    final appLanguage = locale.followsDevice
        ? '${context.tr('languageFollowDevice')} · ${languageEndonym(locale.languageCode)}'
        : languageEndonym(locale.languageCode);
    final appearance = switch (context.watch<ThemeNotifier>().mode) {
      ThemeMode.dark => context.tr('appearanceDark'),
      // Like the language row: the setting, then what it means right now.
      ThemeMode.system =>
        '${context.tr('appearanceSystem')} · ${context.tr(MediaQuery.platformBrightnessOf(context) == Brightness.dark ? 'appearanceDark' : 'appearanceLight')}',
      ThemeMode.light => context.tr('appearanceLight'),
    };
    return PaperScaffold(
      title: context.tr('settingsTitle'),
      showBackground: false,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.pageTop,
          AppSpacing.pageH,
          AppSpacing.pageBottom,
        ),
        children: [
          PaperSectionLabel(context.tr('settingsProfileSection')),
          AppSettingsPanel(
            dividerIndent: 16,
            children: [
              // One row like every other setting; earning lives on the
              // points screen only, not in a second copy here.
              Consumer<PointsBalanceNotifier>(
                builder: (context, points, _) => AppSettingsNavTile(
                  title: context.tr('settingsPointsBalance'),
                  subtitle: points.balance == null
                      ? null
                      : '${points.balance} P',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const PointsUsageScreen(),
                    ),
                  ),
                ),
              ),
              AppSettingsNavTile(
                title: context.tr('settingsEditProfile'),
                subtitle: context.tr('settingsEditProfileSubtitle'),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ProfileEditScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          PaperSectionLabel(context.tr('settingsAppSection')),
          AppSettingsPanel(
            dividerIndent: 16,
            children: [
              AppSettingsNavTile(
                title: context.tr('languageMenuTitle'),
                subtitle: appLanguage,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LanguageSettingsScreen(),
                    ),
                  );
                },
              ),
              AppSettingsNavTile(
                title: context.tr('appearanceTitle'),
                subtitle: appearance,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const AppearanceSettingsScreen(),
                    ),
                  );
                },
              ),
              // Shows where the engine stands, so nobody has to open the
              // screen to find out whether chat will work.
              Consumer<OnDeviceModelManager>(
                builder: (context, manager, _) => AppSettingsNavTile(
                  title: context.tr('onDeviceModelTitle'),
                  subtitle: _engineStatus(context, manager),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const OnDeviceModelSetupScreen(),
                      ),
                    );
                  },
                ),
              ),
              Consumer<VoicePacks>(
                builder: (context, voices, _) => AppSettingsNavTile(
                  title: context.tr('voiceTitle'),
                  subtitle: context.tr(_voiceStatus(voices)),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const VoiceSettingsScreen(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          PaperSectionLabel(context.tr('settingsLegalSection')),
          AppSettingsPanel(
            dividerIndent: 16,
            children: [
              AppSettingsNavTile(
                title: context.tr('settingsPrivacyPolicy'),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => LegalWebViewScreen(
                        doc: LegalDoc.privacy,
                        title: context.tr('settingsPrivacyPolicy'),
                      ),
                    ),
                  );
                },
              ),
              AppSettingsNavTile(
                title: context.tr('settingsTerms'),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => LegalWebViewScreen(
                        doc: LegalDoc.terms,
                        title: context.tr('settingsTerms'),
                      ),
                    ),
                  );
                },
              ),
              AppSettingsNavTile(
                title: context.tr('settingsMarketing'),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => LegalWebViewScreen(
                        doc: LegalDoc.marketing,
                        title: context.tr('settingsMarketing'),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One line on where the chat engine stands, for the Settings row.
String _engineStatus(BuildContext context, OnDeviceModelManager manager) {
  final snap = manager.snapshot;
  final target = manager.switchingTo;
  if (target != null &&
      (snap.phase == OnDeviceModelPhase.downloading ||
          snap.phase == OnDeviceModelPhase.finalizing)) {
    return context.tr(
      'engineStatusSwitching',
      params: {
        'name': manager.inUse.name,
        'target': target.name,
        'progress': '${(snap.progress.clamp(0.0, 1.0) * 100).round()}',
      },
    );
  }
  return switch (snap.phase) {
    OnDeviceModelPhase.ready => context.tr('engineStatusReady'),
    OnDeviceModelPhase.downloading => context.tr(
      'engineStatusDownloading',
      params: {'progress': '${(snap.progress.clamp(0.0, 1.0) * 100).round()}'},
    ),
    OnDeviceModelPhase.finalizing => context.tr('onDeviceModelFinalizing'),
    OnDeviceModelPhase.error => context.tr('engineStatusError'),
    OnDeviceModelPhase.notInstalled => context.tr('engineStatusMissing'),
    _ => context.tr('onDeviceModelSettingsSubtitle'),
  };
}

/// Which voices friends speak in, for the Voices row.
String _voiceStatus(VoicePacks voices) {
  final packs = voices.packs;
  if (packs.any(
    (p) =>
        p.phase == VoicePackPhase.downloading ||
        p.phase == VoicePackPhase.extracting,
  )) {
    return 'voiceStatusDownloading';
  }
  final ready = packs.where((p) => p.isReady).map((p) => p.info.model).toSet();
  if (ready.length == packs.length) return 'voiceStatusAll';
  if (ready.contains(VoiceModel.kokoro)) return 'voiceStatusKokoro';
  if (ready.contains(VoiceModel.supertonic)) return 'voiceStatusSupertonic';
  return phoneVoiceKey('voiceStatusPhone');
}
