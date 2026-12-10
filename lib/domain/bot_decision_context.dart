import 'bet_state.dart';
import 'played_card.dart';
import 'player.dart';
import 'round_result.dart';
import 'signal_context.dart';
import 'spanish_card.dart';

class BotDecisionContext {
  final int difficulty;
  final Player bot;
  final List<Player> players;
  final List<SpanishCard> hand;
  final Map<String, List<SpanishCard>> hands;
  final Map<String, List<SpanishCard>> publiclyKnownCardsByPlayerId;
  final Map<String, List<SpanishCard>> teammateCardsByPlayerId;
  final List<PlayedCard> playedCards;
  final int teamRoundWins;
  final int opponentRoundWins;
  final bool preserveStrongCards;
  final bool teammateHasStrongSignal;
  final bool opponentHasStrongSignal;
  final bool forceWinIfPossible;
  final bool prioritizeFirstTrick;
  final bool teammateStillToPlay;
  final bool opponentStillToPlay;
  final SignalContext signalContext;
  final int handVersion;
  final int trickIndex;
  final BetState betState;
  final Map<int, int> score;
  final int targetScore;
  final bool playingAlVer;
  final List<RoundResult> roundHistory;

  const BotDecisionContext({
    required this.difficulty,
    required this.bot,
    required this.players,
    required this.hand,
    required this.hands,
    this.publiclyKnownCardsByPlayerId = const {},
    this.teammateCardsByPlayerId = const {},
    required this.playedCards,
    required this.teamRoundWins,
    required this.opponentRoundWins,
    required this.preserveStrongCards,
    required this.teammateHasStrongSignal,
    required this.opponentHasStrongSignal,
    required this.forceWinIfPossible,
    this.prioritizeFirstTrick = false,
    required this.teammateStillToPlay,
    required this.opponentStillToPlay,
    this.signalContext = SignalContext.empty,
    this.handVersion = 0,
    this.trickIndex = 0,
    this.betState = const BetState(
      acceptedLevel: BetLevel.none,
      proposedLevel: null,
      proposingTeam: null,
      respondingTeam: null,
      lastRaisingTeam: null,
      responsePending: false,
    ),
    this.score = const {1: 0, 2: 0},
    this.targetScore = 30,
    this.playingAlVer = false,
    this.roundHistory = const <RoundResult>[],
  });
}
