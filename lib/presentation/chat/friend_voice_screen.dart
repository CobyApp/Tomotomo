import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/learning/speaker.dart';
import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../data/voice/friend_voice.dart';
import '../../data/voice/voice_pack.dart';
import '../../domain/entities/character.dart';
import '../locale/l10n_context.dart';
import '../settings/voice_settings_screen.dart';

/// Picks how one friend sounds: a voice from the language's pack, optionally
/// blended with a second one, and a speaking speed. Saved as it changes.
class FriendVoiceScreen extends StatefulWidget {
  const FriendVoiceScreen({super.key, required this.character});

  final Character character;

  @override
  State<FriendVoiceScreen> createState() => _FriendVoiceScreenState();
}

/// A line each language's preview reads.
const _samples = {
  'ja': 'こんにちは！今日も話せてうれしいな。',
  'ko': '안녕! 오늘도 이야기할 수 있어서 기뻐.',
  'en': "Hi! I'm so glad we get to talk today.",
  'zh': '你好！今天能和你聊天，我很开心。',
};

class _FriendVoiceScreenState extends State<FriendVoiceScreen> {
  late FriendVoice _voice;

  String get _lang => widget.character.friendLanguage;

  @override
  void initState() {
    super.initState();
    _voice = Speaker.instance.voiceFor(widget.character.id, _lang);
  }

  Future<void> _set(FriendVoice v, {bool preview = true}) async {
    setState(() => _voice = v);
    await Speaker.instance.friendVoices?.set(widget.character.id, v);
    if (preview) _preview();
  }

  void _preview() => Speaker.instance.speak(
    _samples[_lang] ?? _samples['en']!,
    _lang,
    voice: _voice,
  );

  Future<void> _reset() async {
    await Speaker.instance.friendVoices?.remove(widget.character.id);
    setState(
      () => _voice = Speaker.instance.voiceFor(widget.character.id, _lang),
    );
    _preview();
  }

  @override
  void dispose() {
    Speaker.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final packs = context.watch<VoicePacks>();
    final ready = packs.of(VoiceCatalog.modelFor(_lang)).isReady;
    return PaperScaffold(
      title: context.tr(
        'friendVoiceTitle',
        params: {'name': widget.character.name},
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.pageTop,
          AppSpacing.pageH,
          AppSpacing.pageBottom,
        ),
        children: ready
            ? _editor(context)
            : [_NeedsPack(onOpen: () => _openVoiceSettings(context))],
      ),
    );
  }

  void _openVoiceSettings(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const VoiceSettingsScreen()));

  List<Widget> _editor(BuildContext context) {
    final p = context.paper;
    final ids = VoiceCatalog.forLanguage(_lang);
    final blend = _voice.isBlended ? _voice.blend : null;
    return [
      PaperButton(
        icon: Icons.volume_up_rounded,
        label: context.tr('friendVoiceTry'),
        onPressed: _preview,
      ),
      const SizedBox(height: 20),
      PaperSectionLabel(context.tr('friendVoicePick')),
      PaperCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: _VoiceChoices(
          ids: ids,
          selected: _voice.main,
          onPick: (id) =>
              _set(_voice.copyWith(main: id, clearBlend: id == _voice.blend)),
        ),
      ),
      const SizedBox(height: 20),
      PaperSectionLabel(context.tr('friendVoiceBlend')),
      PaperCard(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('friendVoiceBlendBody'),
                    style: TextStyle(
                      color: p.inkSoft,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ),
                Switch.adaptive(
                  value: blend != null,
                  activeTrackColor: p.coralDeep,
                  onChanged: (on) => _set(
                    on
                        ? _voice.copyWith(
                            blend: ids.firstWhere((v) => v != _voice.main),
                          )
                        : _voice.copyWith(clearBlend: true),
                  ),
                ),
              ],
            ),
            if (blend != null) ...[
              const SizedBox(height: 8),
              Text(
                context.tr('friendVoiceBlendWith'),
                style: TextStyle(
                  color: p.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _VoiceChoices(
                  ids: [
                    for (final v in ids)
                      if (v != _voice.main) v,
                  ],
                  selected: blend,
                  onPick: (id) => _set(_voice.copyWith(blend: id)),
                ),
              ),
              const SizedBox(height: 8),
              _LabeledSlider(
                title: context.tr('friendVoiceMix'),
                left: _label(context, _voice.main),
                right: _label(context, blend),
                value: _voice.mixStep / 10,
                min: 0.1,
                max: 0.9,
                divisions: 8,
                valueText:
                    '${100 - _voice.mixStep * 10} : ${_voice.mixStep * 10}',
                onChanged: (v) =>
                    setState(() => _voice = _voice.copyWith(mix: v)),
                onChangeEnd: (v) => _set(_voice.copyWith(mix: v)),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 20),
      PaperSectionLabel(context.tr('friendVoiceSpeed')),
      PaperCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: _LabeledSlider(
          left: context.tr('friendVoiceSlower'),
          right: context.tr('friendVoiceFaster'),
          value: _voice.speed,
          min: FriendVoice.minSpeed,
          max: FriendVoice.maxSpeed,
          divisions: 8,
          valueText: '${_voice.speed.toStringAsFixed(2)}×',
          onChanged: (v) => setState(() => _voice = _voice.copyWith(speed: v)),
          onChangeEnd: (v) => _set(_voice.copyWith(speed: v)),
        ),
      ),
      const SizedBox(height: 12),
      Center(
        child: TextButton(
          onPressed: _reset,
          child: Text(
            context.tr('friendVoiceReset'),
            style: TextStyle(color: p.inkSoft),
          ),
        ),
      ),
    ];
  }
}

/// "Heart", "Emma · UK", or "Voice 3" for Supertonic's numbered voices.
String _label(BuildContext context, String id) {
  if (VoiceCatalog.supertonic.contains(id)) {
    return context.tr('friendVoiceNumber', params: {'n': id.substring(1)});
  }
  final name = VoiceCatalog.displayName(id);
  return VoiceCatalog.isBritish(id)
      ? '$name · ${context.tr('friendVoiceUK')}'
      : name;
}

/// The voices in two rows: women, then men.
class _VoiceChoices extends StatelessWidget {
  const _VoiceChoices({
    required this.ids,
    required this.selected,
    required this.onPick,
  });

  final List<String> ids;
  final String? selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    Widget group(String title, Iterable<String> voices) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            title,
            style: TextStyle(color: p.inkSoft, fontSize: 12.5),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final id in voices)
              PaperChip(
                label: _label(context, id),
                selected: id == selected,
                onTap: () => onPick(id),
              ),
          ],
        ),
      ],
    );
    final women = ids.where((v) => !VoiceCatalog.isMale(v));
    final men = ids.where(VoiceCatalog.isMale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (women.isNotEmpty) group(context.tr('friendVoiceFemale'), women),
        if (men.isNotEmpty) group(context.tr('friendVoiceMale'), men),
      ],
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    this.title,
    required this.left,
    required this.right,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueText,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final String? title;
  final String left, right, valueText;
  final double value, min, max;
  final int divisions;
  final ValueChanged<double> onChanged, onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final small = TextStyle(color: p.inkSoft, fontSize: 12.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title ?? '',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.coralDeep,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: p.coralDeep,
            inactiveTrackColor: p.cardEdge,
            thumbColor: p.coralDeep,
            overlayColor: p.coralDeep.withValues(alpha: 0.15),
            trackHeight: 5,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
        Row(
          children: [
            Expanded(child: Text(left, style: small)),
            Text(right, style: small),
          ],
        ),
      ],
    );
  }
}

class _NeedsPack extends StatelessWidget {
  const _NeedsPack({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return PaperCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('friendVoiceNeedsPack'),
            style: TextStyle(color: p.inkSoft, fontSize: 14, height: 1.45),
          ),
          const SizedBox(height: 14),
          PaperButton(
            icon: Icons.download_rounded,
            label: context.tr('friendVoiceGetPack'),
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}
