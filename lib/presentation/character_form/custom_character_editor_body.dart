import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/entities/character.dart';
import '../chat/friend_voice_screen.dart';
import '../../core/learning/speaker.dart';
import '../../data/voice/voice_traits.dart';
import '../../core/image/image_crop.dart';
import '../../core/locale/languages.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../domain/points/point_costs.dart';

import '../../../core/di/injection.dart';
import '../../../core/ui/app_tokens.dart';
import '../../../core/ui/paper/paper_theme.dart';
import '../../../core/ui/paper/friend_avatar.dart';
import '../../../core/ui/paper/paper_tokens.dart';
import '../../../core/ui/paper/paper_loading.dart';
import '../../../core/ui/paper/paper_widgets.dart';
import '../../../core/x_profile/x_profile_reader.dart';
import '../../../data/celebrity_persona/celebrity_persona_suggester.dart';
import '../../../data/on_device/on_device_model_manager.dart';
import '../on_device/model_required_notice.dart';
import '../../../domain/entities/character_record.dart';
import '../../../domain/repositories/character_record_repository.dart';
import '../../../domain/repositories/points_repository.dart';
import '../locale/friend_language_notifier.dart';
import '../locale/l10n_context.dart';
import '../locale/locale_notifier.dart';
import '../points/points_topup_prompt.dart';
import '../../core/storage/app_image_path.dart';

/// True if [value] looks like a remote http(s) URL rather than a local file path.
bool _isNetworkImagePath(String value) {
  final v = value.trim();
  return v.startsWith('http://') || v.startsWith('https://');
}

/// Image provider for either a remote http(s) URL or a local file path.
ImageProvider _avatarImageProvider(String value) {
  if (_isNetworkImagePath(value)) return NetworkImage(value);
  // Built-in friends carry a bundled asset path.
  if (value.startsWith('assets/')) return AssetImage(value);
  return FileImage(File(AppImagePath.resolve(value)));
}

/// Copies a picked image [src] into the app documents dir, returns the stored path.
Future<String> _copyAvatarToAppDir(File src) async {
  final dir = await getApplicationDocumentsDirectory();
  final avatarsDir = Directory('${dir.path}/avatars');
  if (!await avatarsDir.exists()) {
    await avatarsDir.create(recursive: true);
  }
  final ext = src.path.contains('.') ? src.path.split('.').last : 'jpg';
  final dest =
      '${avatarsDir.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
  await src.copy(dest);
  return dest;
}

Future<String> _cacheRemoteAvatarToAppDir(String url) async {
  final uri = Uri.parse(url);
  final response = await http.get(uri).timeout(const Duration(seconds: 20));
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw HttpException('Avatar HTTP ${response.statusCode}', uri: uri);
  }
  if (response.bodyBytes.isEmpty ||
      response.bodyBytes.length > 8 * 1024 * 1024) {
    throw const FormatException('Invalid avatar image size');
  }
  final contentType = response.headers['content-type']?.toLowerCase() ?? '';
  final ext = contentType.contains('png')
      ? 'png'
      : contentType.contains('webp')
      ? 'webp'
      : 'jpg';
  final dir = await getApplicationDocumentsDirectory();
  final avatarsDir = Directory('${dir.path}/avatars');
  if (!await avatarsDir.exists()) {
    await avatarsDir.create(recursive: true);
  }
  final file = File(
    '${avatarsDir.path}/x_avatar_${DateTime.now().millisecondsSinceEpoch}.$ext',
  );
  await file.writeAsBytes(response.bodyBytes, flush: true);
  return file.path;
}

/// Which surface the new-friend create flow is showing:
/// [xImport] is the default (scrape an X profile to build a friend),
/// [summary] reviews the auto-filled result before saving, and
/// [manual] is the de-emphasized "type everything myself" path.
enum _CreatePhase { xImport, summary, manual }

/// Shared form for [CreateCharacterScreen] and [EditCharacterScreen].
class CustomCharacterEditorBody extends StatefulWidget {
  const CustomCharacterEditorBody({super.key, this.existing});

  /// `null` creates a character; otherwise edits the local record.
  final CharacterRecord? existing;

  @override
  State<CustomCharacterEditorBody> createState() =>
      _CustomCharacterEditorBodyState();
}

class _CustomCharacterEditorBodyState extends State<CustomCharacterEditorBody> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _taglineController = TextEditingController();
  final _memoController = TextEditingController();
  final _xUrlController = TextEditingController();

  String _language = 'ja';
  String _level = 'intermediate';
  bool _languageInitialized = false;
  bool _saving = false;
  bool _uploadingAvatar = false;
  bool _importUrlBusy = false;
  String? _error;

  /// Who the typed handle or link belongs to. Import waits for it, so points
  /// are never spent on a mistyped handle or the wrong person.
  final _xReader = XProfileReader();
  XProfilePreview? _xPreview;
  bool _xLookingUp = false;
  bool _xNotFound = false;
  Timer? _xDebounce;
  int _xLookupSeq = 0;

  void _onXInputChanged(String value) {
    _xDebounce?.cancel();
    final seq = ++_xLookupSeq;
    final valid = XProfileReader.normalizeXUrl(value) != null;
    setState(() {
      _xPreview = null;
      _xNotFound = false;
      _xLookingUp = valid;
      _error = null;
    });
    if (!valid) return;
    _xDebounce = Timer(const Duration(milliseconds: 600), () async {
      final preview = await _xReader.fetchPreview(value);
      if (!mounted || seq != _xLookupSeq) return;
      setState(() {
        _xPreview = preview;
        _xNotFound = preview == null;
        _xLookingUp = false;
      });
    });
  }

  /// The error banner is the first child of a long ListView while the save
  /// button is the last, so setting it from the bottom of the form put the only
  /// feedback off-screen — tapping Create with an empty name looked like the
  /// button did nothing. Exactly one phase is built at a time, so a single
  /// controller is safe.
  final ScrollController _formScroll = ScrollController();

  /// Sets [_error] and scrolls it into view.
  void _setError(String? message) {
    if (!mounted) return;
    setState(() => _error = message);
    if (message != null) _revealTopOfForm();
  }

  /// Also used when the inline field validators fail: those sit near the top of
  /// the form too, and are just as invisible from the button.
  void _revealTopOfForm() {
    if (!_formScroll.hasClients || _formScroll.offset <= 0) return;
    unawaited(
      _formScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      ),
    );
  }

  String? _avatarUrl;
  _CreatePhase _phase = _CreatePhase.xImport;

  /// The X import was charged; the friend it fills in saves for free.
  bool _importPaid = false;

  CharacterRecord? get _existing => widget.existing;

  @override
  void initState() {
    super.initState();
    final r = _existing;
    if (r != null) {
      _nameController.text = r.name;
      _taglineController.text = r.tagline?.trim() ?? '';
      _memoController.text = r.speechStyle?.trim() ?? '';
      _language = r.language;
      _level = r.level;
      _languageInitialized = true;
      _avatarUrl = (r.avatarUrl != null && r.avatarUrl!.trim().isNotEmpty)
          ? r.avatarUrl
          : null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_languageInitialized) return;
    _language = context.read<FriendLanguageNotifier>().resolve(
      context.read<LocaleNotifier>().languageCode,
    );
    _languageInitialized = true;
  }

  @override
  void dispose() {
    _formScroll.dispose();
    _nameController.dispose();
    _taglineController.dispose();
    _memoController.dispose();
    _xUrlController.dispose();
    _xDebounce?.cancel();
    super.dispose();
  }

  /// The voice impression from an X import, used when the friend is saved.
  VoiceTraits? _voiceTraits;

  Future<void> _applyPersonaSuggestion(CelebrityPersonaSuggestion s) async {
    final remoteAvatar = s.avatarUrl?.trim();
    setState(() {
      _nameController.text = s.name;
      _taglineController.text = s.tagline?.trim() ?? '';
      _memoController.text = s.speechStyle ?? '';
      // Pre-select the auto-detected language + level; the summary shows both
      // so the user can still adjust.
      _language = s.language;
      _level = s.level;
      _voiceTraits = s.voice;
      if (remoteAvatar != null && remoteAvatar.isNotEmpty) {
        _avatarUrl = remoteAvatar;
      }
    });
    if (remoteAvatar == null || remoteAvatar.isEmpty) return;
    try {
      final localAvatar = await _cacheRemoteAvatarToAppDir(remoteAvatar);
      if (!mounted || _avatarUrl != remoteAvatar) return;
      setState(() => _avatarUrl = localAvatar);
    } catch (_) {
      // Keep the remote image as a usable fallback if local caching fails.
    }
  }

  /// Whether the wallet can cover [cost]; shows the top-up sheet when it cannot.
  ///
  /// Separate from taking the points on purpose: the charge now happens only
  /// after the work succeeds. Charging first meant a bad URL, being offline, or a
  /// 28-second timeout still cost 10 points, with no refund and nothing to show
  /// for it — an offline user could empty a 200-point wallet in twenty taps.
  Future<bool> _canAfford(int cost) async {
    final balance = await context.read<PointsRepository>().currentBalance();
    if (balance >= cost) return true;
    if (mounted) {
      _setError(context.tr('pointsInsufficient'));
      await showPointsTopUpPrompt(context);
    }
    return false;
  }

  /// Takes [cost] points for [reason] after the work is already done.
  ///
  /// Updates the app-wide notifier rather than this widget's, so a balance change
  /// is never dropped just because the screen was closed mid-charge.
  Future<void> _chargePoints(int cost, String reason) async {
    final spend = await pointsRepository.spendPoints(cost, reason);
    if (spend.ok) pointsBalanceNotifier?.setBalance(spend.balance);
  }

  Future<void> _importPersonaFromXUrl() async {
    final url = _xUrlController.text.trim();
    if (url.isEmpty) {
      _setError(context.trRead('characterImportFromXUrlRequired'));
      return;
    }
    if (_xPreview == null) return;
    if (!context.read<OnDeviceModelManager>().isReady) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _importUrlBusy = true;
    });
    try {
      if (!await _canAfford(PointCosts.xImport)) return;
      if (!mounted) return;
      final suggester = context.read<CelebrityPersonaSuggester>();
      final s = await suggester.suggestFromXProfileUrl(
        url,
        targetLanguage: _language,
      );
      // Succeeded — now it is fair to charge.
      await _chargePoints(PointCosts.xImport, 'x_profile_import');
      _importPaid = true;
      if (!mounted) return;
      await _applyPersonaSuggestion(s);
      if (!mounted) return;
      // Auto-filled everything: move to the review/summary surface.
      setState(() => _phase = _CreatePhase.summary);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('characterImportFromXDone'))),
      );
    } catch (e) {
      if (!mounted) return;
      // Localized message only: the underlying exceptions carry hardcoded
      // Korean/English text that would otherwise leak into every language.
      debugPrint('X profile import failed: $e');
      _setError(context.trRead('characterImportFromXError'));
    } finally {
      if (mounted) setState(() => _importUrlBusy = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final existing = _existing;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _setError(context.tr('nameRequired'));
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final memo = _memoController.text.trim();
    final tagline = _taglineController.text.trim();
    try {
      final repo = context.read<CharacterRecordRepository>();
      if (existing == null) {
        // A friend from X was paid for at the import; saving it is free.
        final cost = _importPaid ? 0 : PointCosts.createFriend;
        if (!await _canAfford(cost)) {
          if (mounted) setState(() => _saving = false);
          return;
        }
        final record = CharacterRecord.draft(
          name: name,
          tagline: tagline.isEmpty ? null : tagline,
          speechStyle: memo.isEmpty ? null : memo,
          avatarUrl: _avatarUrl,
          language: _language,
          level: _level,
        );
        // The friend exists before the points are taken. The old order charged
        // first and then returned early on `!mounted`, so closing the screen at
        // that moment cost 10 points and produced no friend.
        // The draft has no id yet; the saved record has the real one.
        final created = await repo.createCharacter(record);
        if (mounted) {
          unawaited(
            context.read<FriendLanguageNotifier>().setLanguage(_language),
          );
        }
        // A friend from X gets a voice that suits their profile, in the
        // language they ended up with.
        final traits = _voiceTraits;
        if (traits != null) {
          await Speaker.instance.friendVoices?.set(
            created.id,
            VoiceMatcher.pick(_language, traits, seed: name),
          );
        }
        if (cost > 0) await _chargePoints(cost, 'custom_character_create');
      } else {
        final updated = CharacterRecord(
          id: existing.id,
          name: name,
          tagline: tagline.isEmpty ? null : tagline,
          speechStyle: memo.isEmpty ? null : memo,
          avatarUrl: _avatarUrl,
          language: _language,
          level: _level,
          createdAt: existing.createdAt,
          updatedAt: DateTime.now(),
        );
        await repo.updateCharacter(updated);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              existing == null ? 'characterCreated' : 'characterUpdated',
            ),
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('custom_character_editor_body failed: $e');
      if (!mounted) return;
      setState(() {
        _error = context.trRead('commonSaveFailed');
        _saving = false;
      });
      _revealTopOfForm();
    }
  }

  Future<void> _pickAvatar() async {
    final String? cropped;
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        imageQuality: 85,
      );
      if (x == null || !mounted) return;
      // Let the user crop/resize (square for avatars). Cancel aborts the change.
      cropped = await cropImagePath(x.path);
    } catch (e) {
      // Picking and cropping used to sit outside any try, so a denied Photos
      // permission threw past the handler: no message, no state change, the tap
      // simply did nothing — forever, with no route to Settings.
      debugPrint('Picking an avatar failed: $e');
      if (!mounted) return;
      _setError(context.trRead('photoAccessFailed'));
      return;
    }
    if (cropped == null || !mounted) return;
    setState(() {
      _error = null;
      _uploadingAvatar = true;
    });
    try {
      // No server upload: copy the picked file into the app documents dir.
      final path = await _copyAvatarToAppDir(File(cropped));
      if (!mounted) return;
      setState(() {
        _avatarUrl = path;
        _uploadingAvatar = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('avatarUploadDone'))));
    } catch (e) {
      debugPrint('custom_character_editor_body failed: $e');
      if (!mounted) return;
      setState(() {
        _error = context.trRead('commonSaveFailed');
        _uploadingAvatar = false;
      });
      _revealTopOfForm();
    }
  }

  void _clearAvatar() {
    setState(() => _avatarUrl = null);
  }

  @override
  Widget build(BuildContext context) {
    // Editing an existing friend always uses the manual editable form.
    if (_existing != null) {
      return _buildManualForm(context, isEdit: true);
    }
    switch (_phase) {
      case _CreatePhase.xImport:
        return _buildXImport(context);
      case _CreatePhase.summary:
        return _buildSummary(context);
      case _CreatePhase.manual:
        // The top back arrow returns to the first step, where the user chose
        // to make the friend by hand; it used to need a second Back link
        // under the Create button.
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || _saving) return;
            setState(() {
              _error = null;
              _phase = _CreatePhase.xImport;
            });
          },
          child: _buildManualForm(context, isEdit: false),
        );
    }
  }

  EdgeInsets get _pagePadding => const EdgeInsets.fromLTRB(
    AppSpacing.pageH,
    10,
    AppSpacing.pageH,
    AppSpacing.pageBottom,
  );

  // ── Error banner ─────────────────────────────────────────────
  Widget _errorBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: scheme.onErrorContainer,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error!,
              style: TextStyle(
                color: scheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Primary CTA that swaps to a spinner while saving ──────────
  Widget _primaryButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    int? costPoints,
  }) {
    return PaperButton(
      icon: icon,
      label: label,
      onPressed: onPressed,
      busy: _saving,
      costPoints: costPoints,
    );
  }

  // ── PHASE 1: how to make the friend ───────────────────────────
  // Making one by hand is the main path (free of the import's network call and
  // extra points), so it leads; importing from X is the second option.
  Widget _buildXImport(BuildContext context) {
    final engineReady = context.select<OnDeviceModelManager, bool>(
      (m) => m.isReady,
    );
    final p = context.paper;
    void goManual() => setState(() {
      _error = null;
      _phase = _CreatePhase.manual;
    });
    return ListView(
      padding: _pagePadding,
      children: [
        if (_error != null) _errorBanner(context),
        Text(
          context.tr('createChooseTitle'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: p.ink,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 16),
        _ChoiceCard(
          icon: Icons.edit_rounded,
          title: context.tr('createManualTitle'),
          body: context.tr('createManualBody'),
          onTap: _importUrlBusy ? null : goManual,
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.link_rounded,
          title: context.tr('characterImportFromXTitle'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('characterImportFromXLead'),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.ink, height: 1.45),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _xUrlController,
                enabled: !_importUrlBusy,
                decoration: paperInputDecoration(
                  context,
                  hintText: context.tr('characterImportFromXHint'),
                  prefixIcon: Icon(
                    Icons.alternate_email_rounded,
                    color: p.coralDeep,
                  ),
                ),
                keyboardType: TextInputType.url,
                autocorrect: false,
                onChanged: _onXInputChanged,
                // The keyboard's Return did nothing here, so the only way to
                // submit a pasted URL was to reach for the button.
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _importPersonaFromXUrl(),
              ),
              if (_xLookingUp || _xNotFound || _xPreview != null) ...[
                const SizedBox(height: 12),
                _XPreviewCard(preview: _xPreview, lookingUp: _xLookingUp),
              ],
              // The import is written by the chat engine. While it downloads,
              // say so here instead of letting the button fail when tapped.
              if (!engineReady) ...[
                const SizedBox(height: 12),
                const ModelRequiredNotice(messageKey: 'modelNeededForXImport'),
              ],
              const SizedBox(height: 14),
              PaperButton(
                icon: Icons.auto_fix_high_rounded,
                label: context.tr('characterImportFromXButton'),
                onPressed: _xPreview == null || !engineReady
                    ? null
                    : _importPersonaFromXUrl,
                busy: _importUrlBusy,
                costPoints: PointCosts.xImport,
              ),
              const SizedBox(height: 10),
              Text(
                context.tr('characterImportFromXLegal'),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.inkSoft, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  // ── PHASE 2: review the auto-filled friend, then save ─────────
  Widget _buildSummary(BuildContext context) {
    final p = context.paper;
    final name = _nameController.text.trim();
    final tagline = _taglineController.text.trim();
    final speech = _memoController.text.trim();
    final hasAvatar = _avatarUrl != null && _avatarUrl!.isNotEmpty;
    return ListView(
      padding: _pagePadding,
      children: [
        if (_error != null) _errorBanner(context),
        Text(
          context.tr('createSummaryTitle'),
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: p.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 20),
        if (hasAvatar) ...[
          Center(
            child: PolaroidAvatar(
              size: 132,
              child: Image(
                image: _avatarImageProvider(_avatarUrl!),
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
        Center(
          child: Text(
            name,
            textAlign: TextAlign.center,
            style: cuteDisplay(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: p.ink,
              language: _language,
            ),
          ),
        ),
        if (tagline.isNotEmpty) ...[
          const SizedBox(height: 6),
          Center(
            child: Text(
              tagline,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.inkSoft, height: 1.4),
            ),
          ),
        ],
        const SizedBox(height: 22),
        if (speech.isNotEmpty)
          _SectionCard(
            icon: Icons.auto_awesome_rounded,
            title: context.tr('createSummarySpeechLabel'),
            child: Text(
              speech,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.ink, height: 1.5),
            ),
          ),
        const SizedBox(height: 16),
        _languageSection(context),
        const SizedBox(height: 16),
        _levelSection(context),
        const SizedBox(height: 28),
        _primaryButton(
          context,
          icon: Icons.check_rounded,
          label: context.tr('createSummarySave'),
          costPoints: _importPaid ? null : PointCosts.createFriend,
          onPressed: _save,
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  // ── Speaking-level selector (register + difficulty) ───────────
  Widget _levelSection(BuildContext context) {
    final p = context.paper;
    const levels = [
      ('beginner', 'levelBeginner'),
      ('intermediate', 'levelIntermediate'),
      ('advanced', 'levelAdvanced'),
      ('business', 'levelBusiness'),
    ];
    return _SectionCard(
      icon: Icons.school_rounded,
      title: context.tr('levelSectionTitle'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('levelSectionHint'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.inkSoft, height: 1.4),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, key) in levels)
                PaperChip(
                  label: context.tr(key),
                  selected: _level == value,
                  onTap: () => setState(() => _level = value),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Friend language selector ──────────────────────────────────
  Widget _languageSection(BuildContext context) {
    final p = context.paper;
    const languages = kSupportedLanguageList;
    return _SectionCard(
      icon: Icons.translate_rounded,
      title: context.tr('friendLangSectionTitle'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('friendLangSectionHint'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.inkSoft, height: 1.4),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in languages)
                PaperChip(
                  label: languageEndonym(value),
                  selected: _language == value,
                  onTap: () => setState(() => _language = value),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Voice (editing only: a new friend has no id to save it under) ──
  Widget _voiceSection(BuildContext context) {
    final p = context.paper;
    final existing = _existing!;
    return _SectionCard(
      icon: Icons.record_voice_over_outlined,
      title: context.tr('chatMenuVoice'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('friendVoiceEditHint'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.inkSoft, height: 1.4),
          ),
          const SizedBox(height: 12),
          // A voice is saved the moment it is picked, so it has to be for the
          // language the friend actually speaks: with a new language picked
          // above but not saved yet, it waits for the save.
          if (_language != existing.language) ...[
            Text(
              context.tr('friendVoiceSaveFirst'),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.inkSoft, height: 1.4),
            ),
            const SizedBox(height: 8),
          ],
          PaperButton(
            secondary: true,
            icon: Icons.graphic_eq_rounded,
            label: context.tr('friendVoiceEditButton'),
            onPressed: _language != existing.language
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FriendVoiceScreen(
                        character: Character.fromRecord(
                          CharacterRecord(
                            id: existing.id,
                            name: _nameController.text.trim().isEmpty
                                ? existing.name
                                : _nameController.text.trim(),
                            language: _language,
                            level: _level,
                            avatarUrl: _avatarUrl,
                            createdAt: existing.createdAt,
                            updatedAt: existing.updatedAt,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Manual editable form (secondary create path + editing) ────
  Widget _buildManualForm(BuildContext context, {required bool isEdit}) {
    final p = context.paper;
    return Form(
      key: _formKey,
      child: ListView(
        controller: _formScroll,
        padding: _pagePadding,
        children: [
          if (_error != null) _errorBanner(context),
          _buildAvatarPicker(context),
          _SectionCard(
            icon: Icons.person_outline_rounded,
            title: context.tr('characterEditorProfileSection'),
            child: Column(
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: paperInputDecoration(
                    context,
                    labelText: context.tr('name'),
                    hintText: context.tr('characterNameHint'),
                    prefixIcon: Icon(Icons.badge_rounded, color: p.coralDeep),
                  ),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? context.tr('nameRequired')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _taglineController,
                  decoration: paperInputDecoration(
                    context,
                    labelText: context.tr('characterTaglineLabel'),
                    hintText: context.tr('characterTaglineHint'),
                    prefixIcon: Icon(
                      Icons.format_quote_rounded,
                      color: p.coralDeep,
                    ),
                  ),
                  maxLength: kTaglineMaxChars,
                  textInputAction: TextInputAction.next,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            icon: Icons.auto_awesome_rounded,
            title: context.tr('characterStepPersonalityTitle'),
            child: Column(
              children: [
                Text(
                  context.tr('characterPersonalityGuide'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: p.inkSoft,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _memoController,
                  decoration: paperInputDecoration(
                    context,
                    labelText: context.tr('characterMemo'),
                    hintText: context.tr('characterMemoHint'),
                    alignLabelWithHint: true,
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(bottom: 56),
                      child: Icon(Icons.notes_rounded, color: p.coralDeep),
                    ),
                  ),
                  maxLines: 4,
                  minLines: 3,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _languageSection(context),
          const SizedBox(height: 16),
          _levelSection(context),
          if (isEdit) ...[const SizedBox(height: 16), _voiceSection(context)],
          const SizedBox(height: 28),
          _primaryButton(
            context,
            icon: Icons.check_rounded,
            label: context.tr(isEdit ? 'save' : 'create'),
            costPoints: isEdit || _importPaid ? null : PointCosts.createFriend,
            onPressed: () async {
              if (_formKey.currentState?.validate() ?? false) {
                await _save();
              } else {
                // The rejected field's inline message is up near the top.
                _revealTopOfForm();
              }
            },
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  // ── Avatar picker (centered, large circle) ────────────────────
  Widget _buildAvatarPicker(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = context.paper;
    return Column(
      children: [
        Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              GestureDetector(
                onTap: _uploadingAvatar ? null : _pickAvatar,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (_avatarUrl == null || _avatarUrl!.isEmpty)
                        ? p.stampBlue
                        : null,
                    image: (_avatarUrl != null && _avatarUrl!.isNotEmpty)
                        ? DecorationImage(
                            image: _avatarImageProvider(_avatarUrl!),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: _uploadingAvatar
                      ? const Center(child: PaperLoading(size: 9))
                      : (_avatarUrl == null || _avatarUrl!.isEmpty)
                      // Once there is a name, preview the initial avatar the
                      // friend list will show.
                      ? ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _nameController,
                          builder: (context, value, _) =>
                              value.text.trim().isEmpty
                              ? Center(
                                  child: Icon(
                                    Icons.person_rounded,
                                    size: 52,
                                    color: p.coralDeep,
                                  ),
                                )
                              : FriendAvatar(name: value.text, size: 110),
                        )
                      : null,
                ),
              ),
              // Camera badge to re-open the picker.
              Positioned(
                bottom: 2,
                right: 2,
                child: GestureDetector(
                  onTap: _uploadingAvatar ? null : _pickAvatar,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.coralDeep,
                      border: Border.all(color: p.paperBg, width: 2.5),
                    ),
                    child: Icon(
                      Icons.camera_alt_rounded,
                      size: 16,
                      color: paperOnAccent(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_avatarUrl != null && _avatarUrl!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: _clearAvatar,
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text(context.tr('characterRemoveAvatar')),
              style: TextButton.styleFrom(foregroundColor: scheme.error),
            ),
          ),
        ],
        const SizedBox(height: 28),
      ],
    );
  }
}

// ── Section card ────────────────────────────────────────────────
/// A selectable pill for the speaking-level choice (coral when selected).

/// A big tappable option: icon, title, one line of explanation, chevron.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final on = paperOnAccent(context);
    // Solid accent, like the word book's study card: the main way to go on.
    return Material(
      color: p.coralDeep,
      borderRadius: BorderRadius.circular(PaperRadii.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: on.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 22, color: on),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: on,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      body,
                      style: TextStyle(
                        color: on.withValues(alpha: 0.85),
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_rounded, color: on),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return PaperCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 22, color: p.coralDeep),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyles.sectionLabel(
                    context,
                  ).copyWith(color: p.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// The profile the typed handle points at, or the searching / not-found line.
class _XPreviewCard extends StatelessWidget {
  const _XPreviewCard({required this.preview, required this.lookingUp});

  final XProfilePreview? preview;
  final bool lookingUp;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final x = preview;
    final Widget body;
    if (lookingUp) {
      body = Row(
        children: [
          PaperLoading(size: 7),
          const SizedBox(width: 10),
          Text(
            context.tr('xPreviewSearching'),
            style: TextStyle(color: p.inkSoft, fontSize: 14),
          ),
        ],
      );
    } else if (x == null) {
      body = Row(
        children: [
          Icon(Icons.person_off_outlined, size: 20, color: p.inkSoft),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.tr('xPreviewNotFound'),
              style: TextStyle(color: p.inkSoft, fontSize: 14, height: 1.4),
            ),
          ),
        ],
      );
    } else {
      final name = x.name.isEmpty ? '@${x.handle}' : x.name;
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FriendAvatar(
            name: name,
            size: 52,
            image: x.avatarUrl == null ? null : NetworkImage(x.avatarUrl!),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Text(
                  '@${x.handle}',
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
                if (x.bio.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    x.bio,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, height: 1.4, color: p.ink),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.check_circle_rounded, color: p.coralDeep, size: 22),
        ],
      );
    }
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(PaperRadii.card),
          border: Border.all(
            color: x != null && !lookingUp ? p.coralDeep : p.cardEdge,
          ),
        ),
        child: body,
      ),
    );
  }
}
