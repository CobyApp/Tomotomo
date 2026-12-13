import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ui/paper/paper_status_views.dart';
import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../domain/entities/profile.dart';
import '../../domain/repositories/profile_repository.dart';
import '../locale/l10n_context.dart';

/// Single local user id (no auth).
const String _localUserId = 'local';

/// Quiet paper-card field decoration shared by every text input on this form.
InputDecoration _paperFieldDecoration(
  BuildContext context, {
  String? labelText,
  String? hintText,
}) {
  final p = context.paper;
  final radius = BorderRadius.circular(PaperRadii.button);
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    filled: true,
    fillColor: p.card,
    // Empty-field labels in the soft colour: in bold ink they read as typed
    // values.
    labelStyle: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w400),
    floatingLabelStyle: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w600),
    hintStyle: TextStyle(color: p.inkSoft.withValues(alpha: 0.55)),
    border: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: p.cardEdge),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: p.cardEdge),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: p.coralDeep, width: 2),
    ),
  );
}

/// Edit the local profile display name.
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _displayNameController = TextEditingController();

  Profile? _profile;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<ProfileRepository>();
      final p = await repo.getProfile(_localUserId);
      if (!mounted) return;
      if (p == null) {
        setState(() {
          _profile = null;
          _loading = false;
          _error = 'missing';
        });
        return;
      }
      _displayNameController.text = p.displayName ?? '';
      setState(() {
        _profile = p;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      debugPrint('profile_edit_screen failed: $e');
      if (!mounted) return;
      setState(() {
        _profile = null;
        _loading = false;
        _error = context.trRead('commonLoadFailed');
      });
    }
  }

  Future<void> _save() async {
    // The button is guarded by `busy`, but the field's onFieldSubmitted calls
    // this directly — two saves each reached Navigator.pop, and the second one
    // popped Settings as well, behind two stacked "Saved." snackbars.
    if (_saving) return;
    final profile = _profile;
    if (profile == null) return;
    final name = _displayNameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = context.trRead('displayNameRequired'));
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final repo = context.read<ProfileRepository>();
      final updated = Profile(
        id: profile.id,
        displayName: name,
        // The app never displays a user avatar, so the profile is name-only.
        avatarUrl: null,
        appLanguage: profile.appLanguage,
        learningLanguage: profile.learningLanguage,
        createdAt: profile.createdAt,
        updatedAt: profile.updatedAt,
      );
      await repo.updateProfile(updated);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('profileEditSaved'))),
      );
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('profile_edit_screen failed: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = context.trRead('commonSaveFailed');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final Widget body;
    final List<Widget>? actions;

    if (_loading) {
      body = const PaperLoadingBody();
      actions = null;
    } else if (_profile == null) {
      body = PaperErrorBody(
        message: _error == 'missing'
            ? context.tr('profileEditLoadError')
            : (_error ?? context.tr('profileEditLoadError')),
        onRetry: () => unawaited(_load()),
        retryLabel: context.tr('retry'),
      );
      actions = null;
    } else {
      // Save lives under the field as a full-width button, not squeezed into
      // the header next to the back arrow.
      actions = null;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.pageTop,
          AppSpacing.pageH,
          AppSpacing.pageBottom,
        ),
        children: [
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(PaperRadii.card),
              ),
              child: Text(_error!, style: TextStyle(color: p.ink)),
            ),
            const SizedBox(height: 16),
          ],
          const SizedBox(height: 28),
          TextFormField(
            controller: _displayNameController,
            decoration: _paperFieldDecoration(
              context,
              labelText: context.tr('displayNameLabel'),
              hintText: context.tr('displayNameHint'),
            ),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            // Locked while saving: text typed after the save started was
            // snapshotted away and silently discarded.
            enabled: !_saving,
            onFieldSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 24),
          PaperButton(
            icon: Icons.check_rounded,
            label: context.tr('save'),
            busy: _saving,
            onPressed: _save,
          ),
        ],
      );
    }

    return PaperScaffold(
      title: context.tr('profileEditTitle'),
      transparentBackground: false,
      actions: actions,
      body: body,
    );
  }
}
