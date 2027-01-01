class Song {
  Song.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      title = json['title'] as String,
      composer = json['composer'] as String,
      slug = json['slug'] as String? ?? '',
      author = json['author'] as String?;

  final int id;
  final String title;
  final String composer;
  final String slug;
  final String? author;

  bool get isPractice => slug.startsWith('practice-');

  String get group {
    if (author != null) return 'Recorded';
    if (slug.startsWith('own-')) return 'Pop and rock';
    return composer == 'AirMuse original' ? 'AirMuse originals' : 'Classics';
  }
}

class RankingRow {
  RankingRow.fromJson(Map<String, dynamic> json)
    : rank = json['rank'] as int,
      username = json['username'] as String,
      points = json['points'] as int;

  final int rank;
  final String username;
  final int points;
}

class CoachTip {
  CoachTip.fromJson(Map<String, dynamic> json)
    : question = json['question'] as String? ?? '',
      text = json['text'] as String,
      byAgent = json['by_agent'] as bool,
      practice = json['practice'] as Map<String, dynamic>?;

  final String question;
  final String text;
  final bool byAgent;
  final Map<String, dynamic>? practice;
}

class ScoreEntry {
  ScoreEntry.fromJson(Map<String, dynamic> json)
    : song = json['song'] as String,
      mode = json['mode'] as String,
      points = json['points'] as int,
      accuracy = json['accuracy'] as int,
      createdAt = DateTime.parse(json['created_at'] as String).toLocal();

  final String song;
  final String mode;
  final int points;
  final int accuracy;
  final DateTime createdAt;
}
