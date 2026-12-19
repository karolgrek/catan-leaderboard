import 'dart:math' as math;
import '../constants/app_strings.dart';
import '../models/session_model.dart';
import '../models/user_model.dart';

enum LeaderboardSortMode {
  rating,
  wins,
  winrate,
}

enum MilestoneKind {
  firstGameEver,
  leftBehind,
  epicTable,
  firstWin,
  reclaimedThrone,
  dethroned,
  winStreak,
  comeback,
}

enum MilestoneTiming {
  preGame,
  postGame,
}

class RoundMilestone {
  final MilestoneKind kind;
  final MilestoneTiming timing;
  final String text;

  const RoundMilestone({
    required this.kind,
    required this.timing,
    required this.text,
  });
}

class RoundMilestonesBundle {
  final List<RoundMilestone> preGame;
  final List<RoundMilestone> postGame;

  const RoundMilestonesBundle({
    this.preGame = const [],
    this.postGame = const [],
  });

  bool get isEmpty => preGame.isEmpty && postGame.isEmpty;
}

class LeaderboardCalculator {
  static double computeObjectiveRating({
    required int wins,
    required int games,
    double? weightedWins,
  }) {
    if (games <= 0) return 0.0;
    final double winBonus = weightedWins ?? (wins * 0.75);
    final double winrate = wins / games;
    return 8.0 * math.sqrt(games) + 25.0 * winBonus + 40.0 * winrate;
  }

  static List<Map<String, dynamic>> calculateLeaderboard({
    required List<UserModel> members,
    required List<SessionModel> sessions,
    LeaderboardSortMode sortMode = LeaderboardSortMode.rating,
  }) {
    if (members.isEmpty) return [];

    final Map<String, int> gamesPlayed = {};
    final Map<String, int> winCounts = {};
    final Map<String, double> weightedWins = {};

    for (final member in members) {
      gamesPlayed[member.uid] = 0;
      winCounts[member.uid] = 0;
      weightedWins[member.uid] = 0.0;
    }

    for (final session in sessions) {
      for (final round in session.rounds) {
        if (!round.isActive && round.winnerUid != null) {
          for (final playerId in round.players) {
            if (gamesPlayed.containsKey(playerId)) {
              gamesPlayed[playerId] = gamesPlayed[playerId]! + 1;
            }
          }
          if (winCounts.containsKey(round.winnerUid)) {
            winCounts[round.winnerUid!] = winCounts[round.winnerUid!]! + 1;
            final int tableSize = math.max(1, round.players.length);
            weightedWins[round.winnerUid!] =
                weightedWins[round.winnerUid!]! + (1.0 - (1.0 / tableSize));
          }
        }
      }
    }

    final List<Map<String, dynamic>> leaderboard = members.map((member) {
      final int games = gamesPlayed[member.uid] ?? 0;
      final int wins = winCounts[member.uid] ?? 0;
      final double winrate = games > 0 ? (wins / games) : 0.0;
      final double rating = computeObjectiveRating(
        wins: wins,
        games: games,
        weightedWins: weightedWins[member.uid] ?? 0.0,
      );
      return {
        'user': member,
        'sessionsPlayed': games,
        'wins': wins,
        'winrate': winrate,
        'rating': rating,
      };
    }).toList();

    leaderboard.sort((a, b) {
      final int aGames = a['sessionsPlayed'] as int;
      final int aWins = a['wins'] as int;
      final double aWinrate = a['winrate'] as double;
      final double aRating = a['rating'] as double;

      final int bGames = b['sessionsPlayed'] as int;
      final int bWins = b['wins'] as int;
      final double bWinrate = b['winrate'] as double;
      final double bRating = b['rating'] as double;

      int primary;
      switch (sortMode) {
        case LeaderboardSortMode.wins:
          primary = bWins.compareTo(aWins);
          if (primary != 0) return primary;
          final int wrCmp = bWinrate.compareTo(aWinrate);
          if (wrCmp != 0) return wrCmp;
          return bGames.compareTo(aGames);

        case LeaderboardSortMode.winrate:
          primary = bWinrate.compareTo(aWinrate);
          if (primary != 0) return primary;
          final int wCmp = bWins.compareTo(aWins);
          if (wCmp != 0) return wCmp;
          return bGames.compareTo(aGames);

        case LeaderboardSortMode.rating:
          primary = bRating.compareTo(aRating);
          if (primary != 0) return primary;
          final int wCmp = bWins.compareTo(aWins);
          if (wCmp != 0) return wCmp;
          final int wrCmp = bWinrate.compareTo(aWinrate);
          if (wrCmp != 0) return wrCmp;
          return bGames.compareTo(aGames);
      }
    });

    return leaderboard;
  }

  static UserModel? getTopLeader(List<Map<String, dynamic>> leaderboard) {
    if (leaderboard.isNotEmpty && (leaderboard.first['wins'] as int) > 0) {
      return leaderboard.first['user'] as UserModel;
    }
    return null;
  }

  static List<SessionModel> buildSessionsWithRoundState({
    required List<SessionModel> sessions,
    required String sessionId,
    required String roundId,
    required RoundModel? replacementRound,
  }) {
    return sessions.map((s) {
      if (s.id != sessionId) return s;
      final List<RoundModel> modifiedRounds = [];
      for (final r in s.rounds) {
        if (r.id == roundId) {
          if (replacementRound != null) {
            modifiedRounds.add(replacementRound);
          }
        } else {
          modifiedRounds.add(r);
        }
      }
      return SessionModel(
        id: s.id,
        groupId: s.groupId,
        date: s.date,
        notes: s.notes,
        selectedPlayers: s.selectedPlayers,
        isActive: s.isActive,
        rounds: modifiedRounds,
      );
    }).toList();
  }

  static List<RoundModel> getChronologicalFinishedRounds(
    List<SessionModel> sessions,
  ) {
    final sortedSessions = List<SessionModel>.from(sessions)
      ..sort((a, b) => a.date.compareTo(b.date));
    final List<RoundModel> result = [];
    for (final s in sortedSessions) {
      for (final r in s.rounds) {
        if (!r.isActive && r.winnerUid != null) {
          result.add(r);
        }
      }
    }
    return result;
  }

  static int countConsecutiveTrailingWins(
    List<RoundModel> finishedRounds,
    String playerUid,
  ) {
    int streak = 0;
    for (int i = finishedRounds.length - 1; i >= 0; i--) {
      if (finishedRounds[i].winnerUid == playerUid) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }

  static int countConsecutiveTrailingLosses(
    List<RoundModel> finishedRounds,
    String playerUid,
  ) {
    int losses = 0;
    for (int i = finishedRounds.length - 1; i >= 0; i--) {
      final r = finishedRounds[i];
      if (r.players.contains(playerUid)) {
        if (r.winnerUid != playerUid) {
          losses++;
        } else {
          break;
        }
      }
    }
    return losses;
  }

  static List<String> getSessionTopWinnerUids(SessionModel session) {
    final Map<String, int> sessionWins = {};
    for (final round in session.rounds) {
      if (!round.isActive && round.winnerUid != null) {
        sessionWins[round.winnerUid!] =
            (sessionWins[round.winnerUid!] ?? 0) + 1;
      }
    }
    if (sessionWins.isEmpty) return [];

    int maxWins = 0;
    for (final w in sessionWins.values) {
      if (w > maxWins) maxWins = w;
    }

    return sessionWins.entries
        .where((e) => e.value == maxWins)
        .map((e) => e.key)
        .toList();
  }

  static Map<String, RoundMilestonesBundle> calculateRoundMilestones({
    required List<UserModel> members,
    required List<SessionModel> sessions,
  }) {
    final Map<String, RoundMilestonesBundle> milestones = {};
    if (members.isEmpty || sessions.isEmpty) return milestones;

    final Map<String, String> nameByUid = {
      for (final m in members) m.uid: m.name,
    };
    final Map<String, int> games = {for (final m in members) m.uid: 0};
    final Map<String, int> wins = {for (final m in members) m.uid: 0};
    final Map<String, double> weightedWins = {
      for (final m in members) m.uid: 0.0,
    };
    final Map<String, int> winStreak = {for (final m in members) m.uid: 0};
    final Map<String, int> lossStreak = {for (final m in members) m.uid: 0};

    final sortedSessions = List<SessionModel>.from(sessions)
      ..sort((a, b) => a.date.compareTo(b.date));

    String? currentLeaderUid;
    final Set<String> formerLeaderUids = {};
    bool firstGameTagged = false;

    for (final session in sortedSessions) {
      final List<String> missingNames = members
          .where((m) => !session.selectedPlayers.contains(m.uid))
          .map((m) => m.name)
          .toList();

      for (int rIdx = 0; rIdx < session.rounds.length; rIdx++) {
        final round = session.rounds[rIdx];
        final List<RoundMilestone> preGame = [];
        final List<RoundMilestone> postGame = [];

        // Pre-game milestones
        if (!firstGameTagged) {
          firstGameTagged = true;
          preGame.add(
            const RoundMilestone(
              kind: MilestoneKind.firstGameEver,
              timing: MilestoneTiming.preGame,
              text: AppStrings.mapFirstGameEverMessage,
            ),
          );
        }
        if (rIdx == 0 && missingNames.isNotEmpty && missingNames.length <= 3) {
          preGame.add(
            RoundMilestone(
              kind: MilestoneKind.leftBehind,
              timing: MilestoneTiming.preGame,
              text: AppStrings.mapLeftBehindMessage(missingNames.join(' & ')),
            ),
          );
        }
        if (round.players.length >= 6) {
          preGame.add(
            RoundMilestone(
              kind: MilestoneKind.epicTable,
              timing: MilestoneTiming.preGame,
              text: AppStrings.mapEpicTableMessage(round.players.length),
            ),
          );
        }

        if (!round.isActive && round.winnerUid != null) {
          final String winnerUid = round.winnerUid!;
          final String winnerName =
              nameByUid[winnerUid] ?? AppStrings.unknownSettler;
          final int prevLosses = lossStreak[winnerUid] ?? 0;

          for (final uid in round.players) {
            if (games.containsKey(uid)) {
              games[uid] = games[uid]! + 1;
            }
            if (uid == winnerUid) {
              winStreak[uid] = (winStreak[uid] ?? 0) + 1;
              lossStreak[uid] = 0;
            } else {
              winStreak[uid] = 0;
              lossStreak[uid] = (lossStreak[uid] ?? 0) + 1;
            }
          }
          if (wins.containsKey(winnerUid)) {
            wins[winnerUid] = wins[winnerUid]! + 1;
            final int tableSize = math.max(1, round.players.length);
            weightedWins[winnerUid] =
                weightedWins[winnerUid]! + (1.0 - (1.0 / tableSize));
          }

          // Determine #1 leader using objective rating
          String? newLeaderUid;
          double bestRating = -1;
          int bestWins = -1;
          double bestWinrate = -1;
          for (final m in members) {
            final int w = wins[m.uid] ?? 0;
            if (w <= 0) continue;
            final int g = games[m.uid] ?? 0;
            final double r = computeObjectiveRating(
              wins: w,
              games: g,
              weightedWins: weightedWins[m.uid] ?? 0.0,
            );
            final double wr = g > 0 ? w / g : 0.0;
            final bool beatsCurrentBest = r > bestRating ||
                (r == bestRating && w > bestWins) ||
                (r == bestRating && w == bestWins && wr > bestWinrate) ||
                (r == bestRating &&
                    w == bestWins &&
                    wr == bestWinrate &&
                    m.uid == currentLeaderUid);
            if (beatsCurrentBest) {
              bestRating = r;
              bestWins = w;
              bestWinrate = wr;
              newLeaderUid = m.uid;
            }
          }

          // Post-game milestones (multiple can occur on the same round!)
          final int totalWinnerWins = wins[winnerUid] ?? 0;
          final int streak = winStreak[winnerUid] ?? 0;

          if (totalWinnerWins == 1) {
            final options = AppStrings.mapFirstWinMessages(winnerName);
            postGame.add(
              RoundMilestone(
                kind: MilestoneKind.firstWin,
                timing: MilestoneTiming.postGame,
                text: options[round.id.hashCode.abs() % options.length],
              ),
            );
          }

          if (currentLeaderUid != null &&
              newLeaderUid != null &&
              newLeaderUid != currentLeaderUid) {
            final newLeaderName =
                nameByUid[newLeaderUid] ?? AppStrings.unknownSettler;
            final oldLeaderName =
                nameByUid[currentLeaderUid] ?? AppStrings.unknownSettler;
            if (formerLeaderUids.contains(newLeaderUid)) {
              postGame.add(
                RoundMilestone(
                  kind: MilestoneKind.reclaimedThrone,
                  timing: MilestoneTiming.postGame,
                  text: AppStrings.mapReclaimedThroneMessage(newLeaderName),
                ),
              );
            } else {
              final dethroneOptions = AppStrings.mapDethronedMessages(
                oldLeaderName,
                newLeaderName,
              );
              postGame.add(
                RoundMilestone(
                  kind: MilestoneKind.dethroned,
                  timing: MilestoneTiming.postGame,
                  text: dethroneOptions[
                      round.id.hashCode.abs() % dethroneOptions.length],
                ),
              );
            }
          }

          if (streak >= 3) {
            postGame.add(
              RoundMilestone(
                kind: MilestoneKind.winStreak,
                timing: MilestoneTiming.postGame,
                text: AppStrings.mapMultiWinStreakMessage(winnerName, streak),
              ),
            );
          } else if (streak == 2) {
            postGame.add(
              RoundMilestone(
                kind: MilestoneKind.winStreak,
                timing: MilestoneTiming.postGame,
                text: AppStrings.mapTwoWinStreakMessage(winnerName),
              ),
            );
          }

          if (prevLosses >= 5) {
            postGame.add(
              RoundMilestone(
                kind: MilestoneKind.comeback,
                timing: MilestoneTiming.postGame,
                text: AppStrings.mapComebackMessage(winnerName, prevLosses),
              ),
            );
          }

          if (currentLeaderUid != null &&
              newLeaderUid != null &&
              newLeaderUid != currentLeaderUid) {
            formerLeaderUids.add(currentLeaderUid);
          }
          if (newLeaderUid != null) {
            currentLeaderUid = newLeaderUid;
          }
        }

        if (preGame.isNotEmpty || postGame.isNotEmpty) {
          milestones[round.id] = RoundMilestonesBundle(
            preGame: preGame,
            postGame: postGame,
          );
        }
      }
    }

    return milestones;
  }
}
