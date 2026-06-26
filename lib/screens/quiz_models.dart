class PlayerResult {
  final String username;
  int score;
  int lastChange;
  final String colorAvatar; // ← baru
  final int lobbyPosition;
  int finalRank; // +1 naik rank, -1 turun, 0 sama

  PlayerResult({
    required this.username,
    required this.score,
    required this.lastChange,
    this.colorAvatar = '#FFB4B4',
    this.lobbyPosition = 0,
    this.finalRank = 999,
  });

  /// Konversi ke PlayerFinalScore untuk FinalScoreScreen
  PlayerFinalScore toFinalScore() => PlayerFinalScore(
    username: username,
    score: score,
    colorAvatar: colorAvatar,
    lobbyPosition: lobbyPosition,
  );
}

// ── PlayerFinalScore ──────────────────────────────────────────
// Dipakai di FinalScoreScreen (podium, ranking list)
class PlayerFinalScore {
  final String username;
  final int score;
  final String colorAvatar;
  final int lobbyPosition;

  PlayerFinalScore({
    required this.username,
    required this.score,
    this.colorAvatar = '#FFB4B4',
    this.lobbyPosition = 0,
  });
}

// ── GameResultData ────────────────────────────────────────────
// Data yang dikirim GameScreen → FinalScoreScreen via pushReplacement
class GameResultData {
  final List<PlayerResult> players;
  final bool isHost;
  final int myCorrectAnswers;
  final int totalQuestions;
  final String myUsername;
  final String roomCode;
  final int myPlayerId;

  const GameResultData({
    required this.players,
    required this.isHost,
    required this.myCorrectAnswers,
    required this.totalQuestions,
    required this.myUsername,
    required this.roomCode,
    this.myPlayerId = 0,
  });

 List<PlayerResult> get sorted =>
    List<PlayerResult>.from(players)
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;
        return a.finalRank.compareTo(b.finalRank); 
      });
}
