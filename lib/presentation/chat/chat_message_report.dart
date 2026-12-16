import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../core/report/report_outbox.dart';
import '../../core/ui/paper/paper_bottom_sheet.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../domain/entities/character.dart';
import '../../domain/entities/chat_message.dart';
import '../locale/l10n_context.dart';
import '../locale/locale_notifier.dart';

/// Why a reply is being reported. The id is what reaches the report sheet;
/// the label is shown in the app language.
const List<(String, String)> _reasons = [
  ('offensive', 'reportReasonOffensive'),
  ('harmful', 'reportReasonHarmful'),
  ('sexual', 'reportReasonSexual'),
  ('wrong', 'reportReasonWrong'),
  ('other', 'reportReasonOther'),
];

/// Long-press on a friend's message: report that one reply.
Future<void> reportChatMessage(
  BuildContext context, {
  required ChatMessage message,
  required Character character,
}) => _showReportSheet(context, character: character, message: message);

/// Chat menu → Report: report the conversation as a whole.
Future<void> reportChatRoom(
  BuildContext context, {
  required Character character,
  String? chatRoomId,
}) => _showReportSheet(context, character: character, chatRoomId: chatRoomId);

Future<void> _showReportSheet(
  BuildContext context, {
  required Character character,
  ChatMessage? message,
  String? chatRoomId,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await showPaperSheet<ReportResult>(
    context,
    builder: (_) => _ReportSheet(
      character: character,
      message: message,
      chatRoomId: chatRoomId,
    ),
  );
  if (result == null || !context.mounted) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        context.tr(result == ReportResult.sent ? 'reportSent' : 'reportQueued'),
      ),
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.character, this.message, this.chatRoomId});

  final Character character;
  final ChatMessage? message;
  final String? chatRoomId;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _note = TextEditingController();
  String? _reason;
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() => _sending = true);
    final navigator = Navigator.of(context);
    final appLanguage = context.read<LocaleNotifier>().languageCode;
    String version = '';
    try {
      final info = await PackageInfo.fromPlatform();
      version = '${info.version}+${info.buildNumber}';
    } catch (_) {}
    final c = widget.character;
    final result = await ReportOutbox().submit({
      'kind': widget.message == null ? 'chat' : 'message',
      'reason': reason,
      'note': _note.text.trim(),
      'message': widget.message?.content,
      'friend_name': c.name,
      'friend_language': c.friendLanguage,
      'friend_level': c.level,
      'room': widget.chatRoomId,
      'app_language': appLanguage,
      'app_version': version,
      'platform': Platform.operatingSystem,
      'reported_at': DateTime.now().toUtc().toIso8601String(),
    });
    if (!mounted) return;
    navigator.pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final message = widget.message;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.tr(
              message == null ? 'reportChatTitle' : 'reportMessageTitle',
            ),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('reportBody'),
            style: TextStyle(fontSize: 14, color: p.inkSoft, height: 1.4),
          ),
          if (message != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.paperBg,
                borderRadius: BorderRadius.circular(PaperRadii.button),
                border: Border.all(color: p.cardEdge),
              ),
              child: Text(
                message.content,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: p.ink, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 16),
          PaperSectionLabel(context.tr('reportReasonLabel')),
          Wrap(
            spacing: 8,
            children: [
              for (final (id, key) in _reasons)
                PaperChip(
                  label: context.tr(key),
                  selected: _reason == id,
                  onTap: () => setState(() => _reason = id),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 3,
            minLines: 2,
            maxLength: 500,
            decoration: paperInputDecoration(
              context,
              hintText: context.tr('reportNoteHint'),
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          PaperButton(
            label: context.tr('reportSend'),
            busy: _sending,
            onPressed: _reason == null ? null : _send,
          ),
        ],
      ),
    );
  }
}
