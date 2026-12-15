import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/learning/speaker.dart';
import '../../core/learning/system_voices.dart';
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
    final voices = context.watch<VoicePacks>();
    // Languages no downloaded pack speaks yet keep the phone's voice.
    final phoneLangs = [
      for (final lang in const ['ja', 'ko', 'en', 'zh'])
        if (!voices.packs.any(
          (p) => p.isReady && p.info.languages.contains(lang),
        ))
          lang,
    ];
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
          // Japanese and Korean first: most friends speak one of them.
          for (final model in const [
            VoiceModel.supertonic,
            VoiceModel.kokoro,
          ]) ...[
            PaperSectionLabel(context.tr('voicePackSection_${model.name}')),
            _PackCard(pack: voices.of(model)),
            const SizedBox(height: 20),
          ],
          if (phoneLangs.isNotEmpty) ...[
            PaperSectionLabel(context.tr('voicePhoneSection')),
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

  List<String> get _langs => switch (pack.info.model) {
    VoiceModel.supertonic => const ['ja', 'ko'],
    VoiceModel.kokoro => const ['en', 'zh'],
  };

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showPaperConfirm(
      context,
      title: context.tr('voicePackDeleteTitle'),
      message: context.tr('voicePackDeleteBody'),
      confirmLabel: context.tr('voicePackDelete'),
    );
    if (!ok) return;
    Speaker.instance.resetVoicePack(pack.info.model);
    await pack.delete();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final phase = pack.phase;
    final size = {'size': pack.info.sizeMb};
    final Widget action;
    switch (phase) {
      case VoicePackPhase.ready:
        action = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final (i, lang) in _langs.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: PaperButton(
                      secondary: true,
                      icon: Icons.volume_up_rounded,
                      label: context.tr('voiceTry_$lang'),
                      onPressed: () =>
                          Speaker.instance.speak(_samples[lang]!, lang),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _confirmDelete(context),
                child: Text(
                  context.tr('voicePackDelete'),
                  style: TextStyle(color: p.inkSoft),
                ),
              ),
            ),
          ],
        );
      case VoicePackPhase.downloading:
        final v = pack.progress.clamp(0.0, 1.0);
        action = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(
                      'voicePackDownloading',
                      params: {'progress': '${(v * 100).round()}'},
                    ),
                    style: TextStyle(color: p.inkSoft, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: pack.cancel,
                  child: Text(
                    context.tr('cancel'),
                    style: TextStyle(color: p.inkSoft),
                  ),
                ),
              ],
            ),
            PaperProgressBar(value: v),
          ],
        );
      case VoicePackPhase.extracting:
      case VoicePackPhase.checking:
        action = PaperButton(
          label: context.tr('voicePackPreparing'),
          busy: true,
          onPressed: null,
        );
      case VoicePackPhase.notInstalled:
      case VoicePackPhase.error:
        action = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (phase == VoicePackPhase.error) ...[
              Text(
                context.tr('voicePackFailed'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
            ],
            PaperButton(
              icon: Icons.download_rounded,
              label: context.tr(
                phase == VoicePackPhase.error ? 'retry' : 'voicePackGet',
                params: size,
              ),
              onPressed: pack.install,
            ),
          ],
        );
    }
    return PaperCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('voicePackTitle_$_key'),
                  style: TextStyle(
                    color: p.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              if (pack.isReady)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: p.stampBlue,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    context.tr('voiceInUse'),
                    style: TextStyle(
                      color: p.coralDeep,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('voicePackBody_$_key', params: size),
            style: TextStyle(color: p.inkSoft, fontSize: 13.5, height: 1.45),
          ),
          const SizedBox(height: 14),
          action,
          const SizedBox(height: 6),
          // Credit the model and its license, as the license asks.
          Text(
            context.tr('voicePackCredit_$_key'),
            style: TextStyle(color: p.inkSoft, fontSize: 11.5),
          ),
        ],
      ),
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
              context.tr('voicePhoneHint'),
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
