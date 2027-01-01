import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Notice {
  const Notice({required this.title, required this.body, this.linkUrl, this.publishedAt});

  final String title;
  final String body;
  final String? linkUrl;
  final DateTime? publishedAt;
}

class CommunityQuestion {
  const CommunityQuestion({required this.question, required this.answer, this.category});

  final String question;
  final String answer;
  final String? category;
}

class ContentPackInfo {
  const ContentPackInfo({
    required this.version,
    required this.title,
    required this.downloadUrl,
    required this.sha256,
    required this.minAppBuild,
    this.sizeBytes,
  });

  final int version;
  final String title;
  final String downloadUrl;
  final String sha256;
  final int minAppBuild;
  final int? sizeBytes;
}

/// Online-only features backed by Supabase (RLS-protected, anon key).
/// Every call degrades gracefully when offline or not configured.
class RemoteService {
  RemoteService(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  Future<List<Notice>> notices() async {
    final client = _client;
    if (client == null) return const [];
    try {
      final rows = await client
          .from('notices')
          .select('title, body, link_url, published_at')
          .eq('is_published', true)
          .order('published_at', ascending: false)
          .limit(30);
      return [
        for (final r in rows)
          Notice(
            title: r['title'] as String,
            body: r['body'] as String,
            linkUrl: r['link_url'] as String?,
            publishedAt: DateTime.tryParse(r['published_at'] as String? ?? ''),
          ),
      ];
    } on Object catch (e) {
      debugPrint('notices unavailable: $e');
      return const [];
    }
  }

  Future<List<CommunityQuestion>> approvedQuestions() async {
    final client = _client;
    if (client == null) return const [];
    try {
      final rows = await client
          .from('questions')
          .select('question, answer, category')
          .eq('status', 'approved')
          .not('answer', 'is', null)
          .order('answered_at', ascending: false)
          .limit(100);
      return [
        for (final r in rows)
          CommunityQuestion(
            question: r['question'] as String,
            answer: r['answer'] as String,
            category: r['category'] as String?,
          ),
      ];
    } on Object catch (e) {
      debugPrint('questions unavailable: $e');
      return const [];
    }
  }

  /// Submits a question for human moderation. Returns false when offline.
  Future<bool> submitQuestion(String question, {String? name, String? category}) async {
    final client = _client;
    if (client == null) return false;
    try {
      await client.from('questions').insert({
        'question': question.trim(),
        if (name != null && name.trim().isNotEmpty) 'asker_name': name.trim(),
        'category': ?category,
      });
      return true;
    } on Object catch (e) {
      debugPrint('question submit failed: $e');
      return false;
    }
  }

  Future<Map<String, Object?>> publicSettings() async {
    final client = _client;
    if (client == null) return const {};
    try {
      final rows = await client.from('app_settings').select('key, value');
      return {for (final r in rows) r['key'] as String: r['value']};
    } on Object catch (e) {
      debugPrint('settings unavailable: $e');
      return const {};
    }
  }

  Future<ContentPackInfo?> latestContentPack() async {
    final client = _client;
    if (client == null) return null;
    try {
      final rows = await client
          .from('content_packs')
          .select('version, title, download_url, sha256, min_app_build, size_bytes')
          .eq('is_published', true)
          .order('version', ascending: false)
          .limit(1);
      if (rows.isEmpty) return null;
      final r = rows.first;
      return ContentPackInfo(
        version: r['version'] as int,
        title: r['title'] as String,
        downloadUrl: r['download_url'] as String,
        sha256: r['sha256'] as String,
        minAppBuild: r['min_app_build'] as int,
        sizeBytes: r['size_bytes'] as int?,
      );
    } on Object catch (e) {
      debugPrint('content packs unavailable: $e');
      return null;
    }
  }
}
