class BibleBook {
  const BibleBook({
    required this.id,
    required this.sort,
    required this.testament,
    required this.nameAm,
    required this.nameEn,
    this.chapterCount,
  });

  final String id;
  final int sort;
  final String testament;
  final String nameAm;
  final String nameEn;
  final int? chapterCount;

  bool get isOld => testament == 'old';

  factory BibleBook.fromRow(Map<String, Object?> r) => BibleBook(
        id: r['id']! as String,
        sort: r['sort']! as int,
        testament: r['testament']! as String,
        nameAm: r['name_am']! as String,
        nameEn: r['name_en']! as String,
        chapterCount: r['chapter_count'] as int?,
      );
}

class Verse {
  const Verse({required this.id, required this.bookId, required this.chapter, required this.verse, required this.text});

  final int id;
  final String bookId;
  final int chapter;
  final int verse;
  final String text;

  factory Verse.fromRow(Map<String, Object?> r) => Verse(
        id: r['id']! as int,
        bookId: r['book_id']! as String,
        chapter: r['chapter']! as int,
        verse: r['verse']! as int,
        text: r['text']! as String,
      );
}

class MezmurSeason {
  const MezmurSeason({required this.id, required this.nameAm, required this.nameEn});

  final String id;
  final String nameAm;
  final String nameEn;

  factory MezmurSeason.fromRow(Map<String, Object?> r) =>
      MezmurSeason(id: r['id']! as String, nameAm: r['name_am']! as String, nameEn: r['name_en']! as String);
}

class Mezmur {
  const Mezmur({
    required this.id,
    required this.slug,
    required this.title,
    required this.seasonId,
    required this.tags,
    required this.lyrics,
    this.audioUrl,
  });

  final int id;
  final String slug;
  final String title;
  final String seasonId;
  final List<String> tags;
  final String lyrics;
  final String? audioUrl;

  factory Mezmur.fromRow(Map<String, Object?> r) => Mezmur(
        id: r['id']! as int,
        slug: r['slug']! as String,
        title: r['title']! as String,
        seasonId: r['season_id']! as String,
        tags: (r['tags'] as String? ?? '').split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
        lyrics: r['lyrics']! as String,
        audioUrl: r['audio_url'] as String?,
      );
}

class SinksarEntry {
  const SinksarEntry({required this.month, required this.day, required this.title, required this.summary, required this.isMajorFeast});

  final int month;
  final int day;
  final String title;
  final String summary;
  final bool isMajorFeast;

  bool get isMonthly => month == 0;

  factory SinksarEntry.fromRow(Map<String, Object?> r) => SinksarEntry(
        month: r['month']! as int,
        day: r['day']! as int,
        title: r['title']! as String,
        summary: r['summary']! as String,
        isMajorFeast: (r['is_major_feast'] as int? ?? 0) == 1,
      );
}

class GitsaweReading {
  const GitsaweReading({
    required this.month,
    required this.day,
    this.title,
    this.pauline,
    this.catholic,
    this.acts,
    this.misbak,
    this.gospel,
    this.note,
  });

  final int month;
  final int day;
  final String? title;
  final String? pauline;
  final String? catholic;
  final String? acts;
  final String? misbak;
  final String? gospel;
  final String? note;

  factory GitsaweReading.fromRow(Map<String, Object?> r) => GitsaweReading(
        month: r['month']! as int,
        day: r['day']! as int,
        title: r['title'] as String?,
        pauline: r['pauline'] as String?,
        catholic: r['catholic'] as String?,
        acts: r['acts'] as String?,
        misbak: r['misbak'] as String?,
        gospel: r['gospel'] as String?,
        note: r['note'] as String?,
      );
}

class Topic {
  const Topic({required this.id, required this.title, this.parentId});

  final String id;
  final String title;
  final String? parentId;

  factory Topic.fromRow(Map<String, Object?> r) =>
      Topic(id: r['id']! as String, title: r['title']! as String, parentId: r['parent_id'] as String?);
}

class Lesson {
  const Lesson({required this.id, required this.topicId, required this.title, required this.body});

  final int id;
  final String topicId;
  final String title;
  final String body;

  factory Lesson.fromRow(Map<String, Object?> r) => Lesson(
        id: r['id']! as int,
        topicId: r['topic_id']! as String,
        title: r['title']! as String,
        body: r['body']! as String,
      );
}

class AnswerCategory {
  const AnswerCategory({required this.id, required this.title});

  final String id;
  final String title;

  factory AnswerCategory.fromRow(Map<String, Object?> r) =>
      AnswerCategory(id: r['id']! as String, title: r['title']! as String);
}

class Answer {
  const Answer({required this.id, required this.categoryId, required this.question, required this.answer, required this.refs});

  final int id;
  final String categoryId;
  final String question;
  final String answer;
  final String refs;

  factory Answer.fromRow(Map<String, Object?> r) => Answer(
        id: r['id']! as int,
        categoryId: r['category_id']! as String,
        question: r['question']! as String,
        answer: r['answer']! as String,
        refs: r['refs'] as String? ?? '',
      );
}

class DailyVerse {
  const DailyVerse({required this.ref, required this.text});

  final String ref;
  final String text;
}

class LivingModule {
  const LivingModule({required this.id, required this.category, required this.title, required this.body});

  final int id;
  final String category;
  final String title;
  final String body;

  factory LivingModule.fromRow(Map<String, Object?> r) => LivingModule(
        id: r['id']! as int,
        category: r['category']! as String,
        title: r['title']! as String,
        body: r['body']! as String,
      );
}

class SearchResults {
  const SearchResults({
    this.mezmur = const [],
    this.verses = const [],
    this.lessons = const [],
    this.answers = const [],
  });

  final List<Mezmur> mezmur;
  final List<Verse> verses;
  final List<Lesson> lessons;
  final List<Answer> answers;

  bool get isEmpty => mezmur.isEmpty && verses.isEmpty && lessons.isEmpty && answers.isEmpty;
}
