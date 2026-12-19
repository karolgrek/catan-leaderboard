import 'package:flutter_test/flutter_test.dart';
import 'package:catan_leaderboard/models/session_model.dart';
import 'package:catan_leaderboard/models/user_model.dart';
import 'package:catan_leaderboard/utils/leaderboard_calculator.dart';

void main() {
  final ema = UserModel(uid: 'ema', email: 'ema@test.com', name: 'Ema');
  final smo = UserModel(uid: 'smo', email: 'smo@test.com', name: 'Smo');
  final filip = UserModel(uid: 'filip', email: 'filip@test.com', name: 'Filip');
  final krol = UserModel(uid: 'krol', email: 'krol@test.com', name: 'Krol');
  final dvd = UserModel(uid: 'dvd', email: 'dvd@test.com', name: 'Dvd');
  final members = [ema, smo, filip, krol, dvd];

  List<RoundModel> buildRounds() {
    // Reproduces the group standings:
    // Ema: 1/1, Smo: 3/7, Filip: 2/7, Krol: 1/4, Dvd: 0/7
    final allFour = ['smo', 'filip', 'krol', 'dvd'];
    final three = ['smo', 'filip', 'dvd'];
    return [
      RoundModel(
        id: 'r1',
        players: ['ema', 'g1', 'g2', 'g3', 'g4', 'g5', 'g6'],
        winnerUid: 'ema',
        isActive: false,
      ),
      RoundModel(id: 'r2', players: allFour, winnerUid: 'smo', isActive: false),
      RoundModel(id: 'r3', players: allFour, winnerUid: 'smo', isActive: false),
      RoundModel(id: 'r4', players: allFour, winnerUid: 'smo', isActive: false),
      RoundModel(id: 'r5', players: allFour, winnerUid: 'krol', isActive: false),
      RoundModel(id: 'r6', players: three, winnerUid: 'filip', isActive: false),
      RoundModel(id: 'r7', players: three, winnerUid: 'filip', isActive: false),
      RoundModel(
        id: 'r8',
        players: [...three, 'guest'],
        winnerUid: 'guest',
        isActive: false,
      ),
      // Unfinished / missing winner rounds should be ignored in stats
      RoundModel(id: 'r9', players: ['dvd'], winnerUid: null, isActive: false),
      RoundModel(id: 'r10', players: ['dvd'], winnerUid: 'dvd', isActive: true),
    ];
  }

  final sessions = [
    SessionModel(
      id: 's1',
      groupId: 'g1',
      date: DateTime(2026, 9, 1),
      notes: '',
      selectedPlayers: members.map((m) => m.uid).toList(),
      isActive: false,
      rounds: buildRounds(),
    ),
  ];

  test('objective rating mode ranks consistent winners above 1-game 100% and gives 0-win players activity points', () {
    final newcomer = UserModel(uid: 'new', email: 'new@test.com', name: 'New');
    final board = LeaderboardCalculator.calculateLeaderboard(
      members: [...members, newcomer],
      sessions: sessions,
      sortMode: LeaderboardSortMode.rating,
    );

    expect(
      board.map((e) => (e['user'] as UserModel).name).toList(),
      ['Smo', 'Ema', 'Filip', 'Krol', 'Dvd', 'New'],
    );
    final dvdEntry = board.firstWhere((e) => (e['user'] as UserModel).uid == 'dvd');
    final newEntry = board.firstWhere((e) => (e['user'] as UserModel).uid == 'new');
    expect(dvdEntry['rating'] as double, greaterThan(20.0));
    expect(newEntry['rating'], 0.0);
  });

  test('wins mode sorts strictly by total wins descending', () {
    final board = LeaderboardCalculator.calculateLeaderboard(
      members: members,
      sessions: sessions,
      sortMode: LeaderboardSortMode.wins,
    );

    expect(
      board.map((e) => (e['user'] as UserModel).name).toList(),
      ['Smo', 'Filip', 'Ema', 'Krol', 'Dvd'],
    );
  });

  test('winrate mode sorts by win percentage descending', () {
    final board = LeaderboardCalculator.calculateLeaderboard(
      members: members,
      sessions: sessions,
      sortMode: LeaderboardSortMode.winrate,
    );

    expect(
      board.map((e) => (e['user'] as UserModel).name).toList(),
      ['Ema', 'Smo', 'Filip', 'Krol', 'Dvd'],
    );
  });

  test('calculateRoundMilestones detects first wins, dethrones, and throne reclaims', () {
    final s1 = SessionModel(
      id: 'm1',
      groupId: 'g1',
      date: DateTime(2026, 7, 1),
      notes: '',
      selectedPlayers: ['ema', 'smo', 'filip'],
      isActive: false,
      rounds: [
        RoundModel(id: 'mr1', players: ['ema', 'smo'], winnerUid: 'smo', isActive: false),
        RoundModel(id: 'mr2', players: ['ema', 'smo'], winnerUid: 'smo', isActive: false),
        RoundModel(id: 'mr3', players: ['ema', 'smo'], winnerUid: 'ema', isActive: false),
      ],
    );
    final s2 = SessionModel(
      id: 'm2',
      groupId: 'g1',
      date: DateTime(2026, 8, 1),
      notes: '',
      selectedPlayers: ['ema', 'smo', 'filip'],
      isActive: false,
      rounds: [
        RoundModel(id: 'mr4', players: ['ema', 'smo', 'filip'], winnerUid: 'filip', isActive: false),
        RoundModel(id: 'mr5', players: ['ema', 'smo'], winnerUid: 'ema', isActive: false),
        RoundModel(id: 'mr6', players: ['ema', 'smo'], winnerUid: 'ema', isActive: false),
        RoundModel(id: 'mr7', players: ['ema', 'smo'], winnerUid: 'ema', isActive: false),
        RoundModel(id: 'mr8', players: ['ema', 'smo'], winnerUid: 'smo', isActive: false),
        RoundModel(id: 'mr9', players: ['ema', 'smo'], winnerUid: 'smo', isActive: false),
        RoundModel(id: 'mr10', players: ['ema', 'smo'], winnerUid: 'smo', isActive: false),
      ],
    );

    final milestones = LeaderboardCalculator.calculateRoundMilestones(
      members: members,
      sessions: [s2, s1], // deliberately out of order to test chronological sort
    );

    expect(
      milestones['mr1']?.postGame.map((m) => m.kind).toList(),
      [MilestoneKind.firstWin],
    );
    expect(
      milestones['mr2']?.postGame.map((m) => m.kind).toList(),
      [MilestoneKind.winStreak],
    );
    expect(
      milestones['mr3']?.postGame.map((m) => m.kind).toList(),
      [MilestoneKind.firstWin],
    );
    expect(
      milestones['mr4']?.postGame.map((m) => m.kind).toList(),
      [MilestoneKind.firstWin, MilestoneKind.dethroned],
    );
    expect(
      milestones['mr6']?.postGame.map((m) => m.kind).toList(),
      [MilestoneKind.dethroned, MilestoneKind.winStreak],
    );
    expect(
      milestones['mr7']?.postGame.map((m) => m.kind).toList(),
      [MilestoneKind.winStreak],
    );
    expect(
      milestones['mr10']?.postGame.map((m) => m.kind).toList(),
      [MilestoneKind.reclaimedThrone, MilestoneKind.winStreak],
    );
    expect(
      milestones['mr1']?.preGame.map((m) => m.kind).toList(),
      [MilestoneKind.firstGameEver, MilestoneKind.leftBehind],
    );
  });
}
