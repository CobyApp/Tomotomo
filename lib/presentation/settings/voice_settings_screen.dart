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
import '../../data/voice/kokoro_voice_pack.dart';
import '../locale/l10n_context.dart';

/// How friends sound. English and Chinese can use the downloadable Kokoro
/// voices; Japanese and Korean use the best voice the iPhone has, which the
/// user can upgrade in iOS Settings.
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
    final pack = context.watch<KokoroVoicePack>();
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
          PaperSectionLabel(context.tr('voiceKokoroSection')),
          _KokoroCard(pack: pack),
          const SizedBox(height: 20),
          PaperSectionLabel(context.tr('voicePhoneSection')),
          _PhoneVoicesCard(voices: _phoneVoices, kokoroReady: pack.isReady),
        ],
      ),
    );
  }
}

class _KokoroCard extends StatelessWidget {
  const _KokoroCard({required this.pack});

  final KokoroVoicePack pack;

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showPaperConfirm(
      context,
      title: context.tr('voiceKokoroDeleteTitle'),
      message: context.tr('voiceKokoroDeleteBody'),
      confirmLabel: context.tr('voiceKokoroDeleteConfirm'),
    );
    if (!ok) return;
    Speaker.instance.resetVoicePack();
    await pack.delete();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final phase = pack.phase;
    final Widget action;
    switch (phase) {
      case VoicePackPhase.ready:
        action = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: PaperButton(
                    secondary: true,
                    icon: Icons.volume_up_rounded,
                    label: context.tr('voiceTryEnglish'),
                    onPressed: () => Speaker.instance.speak(
                      "Hi! I'm so glad we get to talk today.",
                      'en',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: PaperButton(
                    secondary: true,
                    icon: Icons.volume_up_rounded,
                    label: context.tr('voiceTryChinese'),
                    onPressed: () =>
                        Speaker.instance.speak('你好！今天能和你聊天，我很开心。', 'zh'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _confirmDelete(context),
                child: Text(
                  context.tr('voiceKokoroDelete'),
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
                      'voiceKokoroDownloading',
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
          label: context.tr('voiceKokoroPreparing'),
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
                context.tr('voiceKokoroFailed'),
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
                phase == VoicePackPhase.error ? 'retry' : 'voiceKokoroGet',
                params: {'size': KokoroPackInfo.sizeMb},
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
                  context.tr('voiceKokoroTitle'),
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
            context.tr(
              'voiceKokoroBody',
              params: {'size': KokoroPackInfo.sizeMb},
            ),
            style: TextStyle(color: p.inkSoft, fontSize: 13.5, height: 1.45),
          ),
          const SizedBox(height: 14),
          action,
        ],
      ),
    );
  }
}

class _PhoneVoicesCard extends StatelessWidget {
  const _PhoneVoicesCard({required this.voices, required this.kokoroReady});

  final Map<String, SystemVoice?> voices;
  final bool kokoroReady;

  static const _samples = {
    'ja': 'こんにちは！今日も話せてうれしいな。',
    'ko': '안녕! 오늘도 이야기할 수 있어서 기뻐.',
    'en': 'Hi! Nice to talk with you today.',
    'zh': '你好！今天能和你聊天，我很开心。',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // Kokoro covers English and Chinese once it is here.
    final langs = kokoroReady
        ? const ['ja', 'ko']
        : const ['ja', 'ko', 'en', 'zh'];
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final lang in langs)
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
