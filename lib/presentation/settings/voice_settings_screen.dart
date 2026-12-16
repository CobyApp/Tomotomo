import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/learning/speaker.dart';
import '../../core/learning/system_voices.dart';
import '../../core/network/network_kind.dart';
import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_dialog.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../core/widgets/on_app_resumed_mixin.dart';
import '../../data/voice/voice_pack.dart';
import '../locale/l10n_context.dart';

/// How friends sound. Each language can use a downloadable voice pack:
/// Kokoro for English and Chinese, Supertonic for Japanese and Korean.
/// Without one, the best voice the iPhone has, which the user can upgrade
/// in iOS Settings.
class VoiceSettingsScreen extends StatefulWidget {
  const VoiceSettingsScreen({super.key});

  @override
  State<VoiceSettingsScreen> createState() => _VoiceSettingsScreenState();
}

class _VoiceSettingsScreenState extends State<VoiceSettingsScreen>
    with WidgetsBindingObserver, OnAppResumedMixin {
  final Map<String, SystemVoice?> _phoneVoices = {};

  @override
  void initState() {
    super.initState();
    _loadPhoneVoices();
  }

  /// Back from iOS Settings, maybe with a new voice downloaded.
  @override
  void onAppResumed() => _loadPhoneVoices();

  Future<void> _loadPhoneVoices() async {
    for (final lang in const ['ja', 'ko', 'en', 'zh']) {
      final voice = await Speaker.instance.phoneVoiceFor(lang);
      if (!mounted) return;
      setState(() => _phoneVoices[lang] = voice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final voices = context.watch<VoicePacks>();
    // Languages no downloaded pack speaks yet keep the phone's voice.
    final phoneLangs = [
      for (final lang in const ['ja', 'ko', 'en', 'zh'])
        if (!voices.packs.any(
          (p) => p.isReady && p.info.languages.contains(lang),
        ))
          lang,
    ];
    // Laid out like the chat engine screen: what this is, then one card per
    // model that holds everything about it.
    return PaperScaffold(
      title: context.tr('voiceTitle'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.pageTop,
          AppSpacing.pageH,
          AppSpacing.pageBottom,
        ),
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: p.stampBlue,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.record_voice_over_rounded,
                size: 30,
                color: p.coralDeep,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('voiceHeadline'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('voiceLead'),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.inkSoft, height: 1.5),
          ),
          const SizedBox(height: 22),
          // Japanese and Korean first: most friends speak one of them.
          for (final model in const [VoiceModel.supertonic, VoiceModel.kokoro])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PackCard(pack: voices.of(model)),
            ),
          if (phoneLangs.isNotEmpty) ...[
            const SizedBox(height: 14),
            PaperSectionLabel(context.tr(phoneVoiceKey('voicePhoneSection'))),
            _PhoneVoicesCard(voices: _phoneVoices, languages: phoneLangs),
          ],
        ],
      ),
    );
  }
}

/// A line each language's preview reads.
const _samples = {
  'ja': 'こんにちは！今日も話せてうれしいな。',
  'ko': '안녕! 오늘도 이야기할 수 있어서 기뻐.',
  'en': "Hi! I'm so glad we get to talk today.",
  'zh': '你好！今天能和你聊天，我很开心。',
};

class _PackCard extends StatelessWidget {
  const _PackCard({required this.pack});

  final VoicePack pack;

  String get _key => pack.info.model.name;
  VoicePackPhase get _phase => pack.phase;

  List<String> get _langs => switch (pack.info.model) {
    VoiceModel.supertonic => const ['ja', 'ko'],
    VoiceModel.kokoro => const ['en', 'zh'],
  };

  /// The card's tap: get it (asking first on mobile data), or try again.
  Future<void> _onTap(BuildContext context) async {
    if (_phase != VoicePackPhase.notInstalled &&
        _phase != VoicePackPhase.error) {
      return;
    }
    final title = context.tr('modelDlCellularTitle');
    final message = context.tr(
      'voicePackCellularBody',
      params: {'size': pack.info.sizeMb},
    );
    final confirm = context.tr('modelDlCellularConfirm');
    final later = context.tr('modelDlCellularLater');
    if (await NetworkKind.isOnMobileData()) {
      if (!context.mounted) return;
      final ok = await showPaperConfirm(
        context,
        title: title,
        message: message,
        confirmLabel: confirm,
        cancelLabel: later,
      );
      if (!ok) return;
    }
    unawaited(pack.install());
  }

  Future<void> _confirmCancel(BuildContext context) async {
    final ok = await showPaperConfirm(
      context,
      title: context.tr('modelDlCancelTitle'),
      message: context.tr('voicePackCancelBody'),
      confirmLabel: context.tr('modelDlCancelConfirm'),
    );
    if (ok) pack.cancel();
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final ok = await showPaperConfirm(
      context,
      title: context.tr('voicePackDeleteTitle'),
      message: context.tr(phoneVoiceKey('voicePackDeleteBody')),
      confirmLabel: context.tr('voicePackDelete'),
      destructive: true,
    );
    if (ok) {
      Speaker.instance.resetVoicePack(pack.info.model);
      await pack.delete();
    }
    return false; // The card stays; it goes back to "not downloaded".
  }

  @override
  Widget build(BuildContext context) {
    final card = _card(context);
    // As with chat engines: swipe a downloaded one left to delete it. A
    // failed one swipes away too, taking the half-downloaded file with it.
    final failed = pack.phase == VoicePackPhase.error;
    if (!pack.isReady && !failed) return card;
    final error = Theme.of(context).colorScheme.error;
    return Dismissible(
      key: ValueKey('voice_$_key'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        if (!failed) return _confirmDelete(context);
        pack.cancel();
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(PaperRadii.card),
        ),
        child: Icon(Icons.delete_outline_rounded, color: error, size: 26),
      ),
      child: card,
    );
  }

  Widget _card(BuildContext context) {
    final p = context.paper;
    final radius = BorderRadius.circular(PaperRadii.card);
    final ready = pack.isReady;
    final pct = (pack.progress.clamp(0.0, 1.0) * 100).round();

    final String? tag = switch (_phase) {
      VoicePackPhase.ready => context.tr('modelOptInUse'),
      VoicePackPhase.downloading =>
        '${context.tr('modelOptDownloading')} $pct%',
      VoicePackPhase.extracting => context.tr('voicePackUnpacking'),
      _ => null,
    };

    final Widget? status = switch (_phase) {
      VoicePackPhase.notInstalled => _ActionLine(
        icon: Icons.download_rounded,
        color: p.coralDeep,
        text: context.tr('modelNotDownloadedYet'),
        action: context.tr('modelDlStartShort'),
      ),
      VoicePackPhase.error => _ActionLine(
        icon: Icons.error_outline_rounded,
        color: Theme.of(context).colorScheme.error,
        text: context.tr('voicePackFailed'),
        action: context.tr('retry'),
      ),
      VoicePackPhase.downloading => _Progress(
        pack: pack,
        onCancel: () => _confirmCancel(context),
      ),
      VoicePackPhase.extracting => const PaperProgressBar(value: null),
      VoicePackPhase.checking => null,
      VoicePackPhase.ready => Row(
        children: [
          for (final (i, lang) in _langs.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: PaperButton(
                secondary: true,
                icon: Icons.volume_up_rounded,
                label: context.tr('voiceTry_$lang'),
                onPressed: () => Speaker.instance.speak(_samples[lang]!, lang),
              ),
            ),
          ],
        ],
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: radius,
        border: Border.all(
          color: ready ? p.coralDeep : p.cardEdge,
          width: ready ? 2 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => _onTap(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      pack.info.displayName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      context.tr(
                        'voicePackSize',
                        params: {'size': pack.info.sizeMb},
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.inkSoft,
                      ),
                    ),
                    if (tag != null) _Tag(tag),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr('voicePackDesc_$_key'),
                  style: TextStyle(fontSize: 13, height: 1.4, color: p.inkSoft),
                ),
                if (status != null) ...[const SizedBox(height: 12), status],
                const SizedBox(height: 10),
                // Credit the model and its license, as the license asks.
                Text(
                  context.tr('voicePackCredit_$_key'),
                  style: TextStyle(color: p.inkSoft, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bytes so far and a cancel, under a bar. Each pack has its own, so two
/// downloads at once each show where they are.
class _Progress extends StatelessWidget {
  const _Progress({required this.pack, required this.onCancel});

  final VoicePack pack;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final mb = (pack.receivedBytes / (1024 * 1024)).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperProgressBar(value: pack.progress.clamp(0.0, 1.0)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                '${mb}MB / ${pack.info.sizeMb}',
                style: TextStyle(
                  color: p.inkSoft,
                  fontSize: 12.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            GestureDetector(
              onTap: onCancel,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: p.stampBlue,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  context.tr('cancel'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.coralDeep,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: p.stampBlue,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: p.coralDeep,
        ),
      ),
    );
  }
}

/// A state with the action the card's tap performs, as on the engine cards.
class _ActionLine extends StatelessWidget {
  const _ActionLine({
    required this.icon,
    required this.color,
    required this.text,
    required this.action,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String action;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, height: 1.35, color: p.inkSoft),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.coralDeep,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            action,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: paperOnAccent(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _PhoneVoicesCard extends StatelessWidget {
  const _PhoneVoicesCard({required this.voices, required this.languages});

  final Map<String, SystemVoice?> voices;
  final List<String> languages;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final lang in languages)
            _PhoneVoiceRow(
              language: context.tr('voiceLang_$lang'),
              voice: voices[lang],
              onPlay: () => Speaker.instance.speak(_samples[lang]!, lang),
            ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              context.tr(phoneVoiceKey('voicePhoneHint')),
              style: TextStyle(color: p.inkSoft, fontSize: 13, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneVoiceRow extends StatelessWidget {
  const _PhoneVoiceRow({
    required this.language,
    required this.voice,
    required this.onPlay,
  });

  final String language;
  final SystemVoice? voice;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final v = voice;
    final quality = v == null
        ? context.tr('voiceQualityNone')
        : context.tr('voiceQuality_${v.rank}');
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(
            language,
            style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: Text(
            v == null ? quality : '${v.name} · $quality',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: v != null && v.rank > 0 ? p.ink : p.inkSoft,
              fontSize: 13.5,
            ),
          ),
        ),
        IconButton(
          tooltip: context.tr('chatListen'),
          onPressed: onPlay,
          icon: Icon(Icons.volume_up_rounded, color: p.coralDeep, size: 20),
        ),
      ],
    );
  }
}
