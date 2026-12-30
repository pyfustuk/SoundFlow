import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_updater.dart';

enum FeedbackCategory {
  review('review', 'Відгук'),
  bug('bug', 'Баг / Помилка'),
  idea('enhancement', 'Ідея / Фіча');

  const FeedbackCategory(this.label, this.displayTitle);
  final String label;
  final String displayTitle;
}

class FeedbackDraft {
  const FeedbackDraft({
    required this.category,
    required this.rating,
    required this.message,
    required this.createdAtMs,
    required this.appVersion,
  });

  final FeedbackCategory category;
  final int rating;
  final String message;
  final int createdAtMs;
  final String appVersion;

  Map<String, Object?> toJson() => {
        'category': category.name,
        'rating': rating,
        'message': message,
        'createdAtMs': createdAtMs,
        'appVersion': appVersion,
      };

  factory FeedbackDraft.fromJson(Map<String, dynamic> map) => FeedbackDraft(
        category: FeedbackCategory.values.firstWhere(
          (e) => e.name == map['category'],
          orElse: () => FeedbackCategory.review,
        ),
        rating: ((map['rating'] as num?)?.toInt() ?? 5).clamp(1, 5),
        message: (map['message'] as String?) ?? '',
        createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
        appVersion: (map['appVersion'] as String?) ?? AppUpdater.fallbackVersion,
      );
}

/// Builds zero-token GitHub Issue URLs so feedback arrives directly in the
/// owner's GitHub notifications without ever embedding private tokens in APKs.
class FeedbackService {
  static const String _kHistory = 'soundflow_feedback_history_v1';
  static const String issuesUrl =
      'https://github.com/${AppUpdater.repoOwner}/${AppUpdater.repoName}/issues';

  static Uri buildGithubIssueUri({
    required FeedbackCategory category,
    required int rating,
    required String message,
    required String appVersion,
    required String deviceModel,
    required int sdkInt,
  }) {
    final stars = List.filled(rating.clamp(1, 5), '★').join();
    final emptyStars = List.filled(5 - rating.clamp(1, 5), '☆').join();
    final cleanMsg = message.trim();
    final snippet = cleanMsg.length > 48
        ? '${cleanMsg.substring(0, 48).replaceAll('\n', ' ')}...'
        : cleanMsg.replaceAll('\n', ' ');
    final title = '[${category.displayTitle}] $snippet';
    final body = [
      '### ${category.displayTitle}',
      '**Оцінка:** $stars$emptyStars ($rating/5)',
      '',
      cleanMsg,
      '',
      '---',
      '**Версія додатку:** SoundFlow v$appVersion',
      '**Пристрій:** $deviceModel (Android API $sdkInt)',
    ].join('\n');

    return Uri.https(
      'github.com',
      '/${AppUpdater.repoOwner}/${AppUpdater.repoName}/issues/new',
      {
        'title': title,
        'body': body,
        'labels': category.label,
      },
    );
  }

  Future<List<FeedbackDraft>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kHistory);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((m) => FeedbackDraft.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveDraft(FeedbackDraft draft) async {
    final existing = await loadHistory();
    final updated = [draft, ...existing].take(20).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kHistory,
      jsonEncode(updated.map((d) => d.toJson()).toList()),
    );
  }
}
