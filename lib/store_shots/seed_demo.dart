import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../core/learning/activity_log.dart';

import '../core/di/injection.dart';
import '../core/local/hive_boxes.dart';
import '../domain/entities/chat_message.dart';
import '../domain/entities/character.dart';
import '../domain/entities/character_record.dart';
import '../domain/entities/saved_expression.dart';
import 'demo_content.dart';

/// Fills the local stores with the demo content a listing should show.
Future<void> seedDemoContent(String lang) async {
  final demo = demoContentFor(lang);
  final now = DateTime(2026, 5, 14, 21, 12);

  await profileRepository.setOnboarded();
  final profile = await profileRepository.getProfile('local');
  if (profile != null) {
    await profileRepository.updateProfile(
      profile.copyWith(
        displayName: demo.learnerName,
        appLanguage: lang,
        learningLanguage: demo.studyLanguage,
      ),
    );
  }
  await profileRepository.setFriendLanguage(demo.studyLanguage);

  // A wallet that looks lived-in rather than freshly seeded, with today's free
  // points already taken: the "+50" notice would sit over every capture.
  await Hive.box(HiveBoxes.points).put('balance', 480);
  await Hive.box(HiveBoxes.points).put(
    'daily_free_date',
    DateFormat('yyyy-MM-dd').format(DateTime.now()),
  );

  // A few days in a row, so Today shows a streak rather than an empty week.
  final today = DateTime.now();
  for (var i = 3; i >= 0; i--) {
    await ActivityLog.recordToday(
      DateTime(today.year, today.month, today.day - i),
    );
  }

  // The list shows newest first, so seed in reverse to keep the intended order
  // — the conversation partner belongs at the top.
  for (final friend in demo.friends.reversed) {
    await characterRecordRepository.createCharacter(
      CharacterRecord(
        id: friend.id,
        name: friend.name,
        tagline: friend.tagline,
        speechStyle: friend.speechStyle,
        language: friend.language,
        level: friend.level,
        avatarUrl: friend.avatarAsset,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  // The conversation shown in the chat screenshot. Saved through the repository
  // so it lands in the same layout the app reads back.
  final lead = demo.friends.first;
  final character = Character.fromRecord(
    CharacterRecord(
      id: lead.id,
      name: lead.name,
      tagline: lead.tagline,
      language: demo.studyLanguage,
      level: lead.level,
      avatarUrl: lead.avatarAsset,
      createdAt: now,
      updatedAt: now,
    ),
  );
  Future<void> writeThread(
    Character who,
    List<DemoTurn> turns,
    DateTime endingAt,
  ) async {
    var stamp = endingAt.subtract(Duration(minutes: turns.length * 2));
    for (final turn in turns) {
      stamp = stamp.add(const Duration(minutes: 2));
      await chatRepository.saveMessage(
        who,
        ChatMessage(
          content: turn.text,
          role: turn.fromLearner ? 'user' : 'assistant',
          timestamp: stamp,
          lineTranslation: turn.translation,
          explanation: turn.explanation,
          vocabulary: turn.vocabulary.isEmpty
              ? null
              : [
                  for (final w in turn.vocabulary)
                    Vocabulary(
                      word: w.term,
                      reading: w.reading,
                      meaning: w.meaning,
                    ),
                ],
        ),
      );
    }
  }

  await writeThread(character, demo.conversation, now);

  // A second thread so the chat list is not one lonely row. Older, so the lead
  // conversation stays on top — that is the one the chat screenshot opens.
  final second = demo.friends[1];
  await writeThread(
    Character.fromRecord(
      CharacterRecord(
        id: second.id,
        name: second.name,
        tagline: second.tagline,
        language: second.language,
        level: second.level,
        avatarUrl: second.avatarAsset,
        createdAt: now,
        updatedAt: now,
      ),
    ),
    demo.secondConversation,
    now.subtract(const Duration(days: 1, hours: 3)),
  );

  for (final word in demo.words) {
    await savedExpressionRepository.add(
      SavedExpressionDraft(
        notebookLang: demo.studyLanguage,
        content: word.term,
        reading: word.reading,
        translation: word.meaning,
        roomId: lead.id,
      ),
    );
  }
}
