import 'package:flutter_test/flutter_test.dart';
import 'package:zapiti_app/domain/bet_state.dart';
import 'package:zapiti_app/domain/observable_game_state.dart';
import 'package:zapiti_app/domain/possible_deal_sampler.dart';
import 'package:zapiti_app/domain/played_card.dart';
import 'package:zapiti_app/domain/round_result.dart';
import 'package:zapiti_app/domain/round_rules.dart';
import 'package:zapiti_app/domain/simulation_events.dart';
import 'package:zapiti_app/domain/simulation_game_engine.dart';
import 'package:zapiti_app/domain/simulation_state_factory.dart';
import 'package:zapiti_app/domain/spanish_card.dart';
import 'package:zapiti_app/domain/suit.dart';
import 'package:zapiti_app/domain/zapiti_game_controller.dart';
import 'package:zapiti_app/domain/zapiti_players.dart';

void main() {
  const engine = DefaultSimulationGameEngine();
  const factory = DefaultSimulationStateFactory();

  ObservableGameState observable({
    int teamScore = 0,
    BetLevel acceptedLevel = BetLevel.none,
    bool playingAlVer = false,
    List<RoundResult> completedTricks = const [],
  }) {
    return ObservableGameState(
      botPlayerId: ZapitiPlayers.human.id,
      players: ZapitiPlayers.tableOrder,
      botHand: const [SpanishCard(value: 1, suit: Suit.espadas)],
      playedCards: const [],
      cardsRemainingByPlayerId: const {'p1': 1, 'p2': 1, 'p3': 1, 'p4': 1},
      publiclyKnownCardsByPlayerId: const {},
      currentPlayerId: ZapitiPlayers.human.id,
      trickLeaderId: ZapitiPlayers.human.id,
      betState: BetState(
        acceptedLevel: acceptedLevel,
        proposedLevel: null,
        proposingTeam: null,
        respondingTeam: null,
        lastRaisingTeam: null,
        responsePending: false,
      ),
      score: {1: teamScore, 2: 0},
      playingAlVer: playingAlVer,
      roundWins: const {1: 0, 2: 0},
      completedTricks: completedTricks,
      visibleSignals: const [],
    );
  }

  test('simula el límite a 29 y el cierre de partida al ver', () {
    const deal = PossibleDeal({
      'p1': [SpanishCard(value: 1, suit: Suit.espadas)],
      'p2': [SpanishCard(value: 3, suit: Suit.copas)],
      'p3': [SpanishCard(value: 4, suit: Suit.bastos)],
      'p4': [SpanishCard(value: 7, suit: Suit.oros)],
    });
    const firstWinner = PlayedCard(
      player: ZapitiPlayers.human,
      card: SpanishCard(value: 3, suit: Suit.espadas),
    );

    for (final (initial, level, alVer, expected) in [
      (0, BetLevel.truco, false, 3),
      (27, BetLevel.truco, false, 29),
      (29, BetLevel.none, true, 30),
    ]) {
      var state = factory.create(
        observableState: observable(
          teamScore: initial,
          acceptedLevel: level,
          playingAlVer: alVer,
          completedTricks: const [
            RoundResult(winner: firstWinner, playedCards: [firstWinner]),
          ],
        ),
        possibleDeal: deal,
      );
      for (final player in ZapitiPlayers.tableOrder) {
        state = engine
            .playCard(state, player.id, deal.handsByPlayerId[player.id]!.single)
            .nextState;
      }

      expect(state.isHandFinished, isTrue);
      expect(state.score[1], expected);
    }
  });

  test('construye estado simulado valido', () {
    const deal = PossibleDeal({
      'p1': [SpanishCard(value: 1, suit: Suit.espadas)],
      'p2': [SpanishCard(value: 3, suit: Suit.copas)],
      'p3': [SpanishCard(value: 4, suit: Suit.bastos)],
      'p4': [SpanishCard(value: 7, suit: Suit.oros)],
    });
    final state = factory.create(
      observableState: observable(),
      possibleDeal: deal,
    );

    expect(state.players, hasLength(4));
    expect(state.playerState('p1').hand, hasLength(1));
  });

  test('playCard no muta el estado anterior y avanza el turno', () {
    const deal = PossibleDeal({
      'p1': [SpanishCard(value: 1, suit: Suit.espadas)],
      'p2': [SpanishCard(value: 3, suit: Suit.copas)],
      'p3': [SpanishCard(value: 4, suit: Suit.bastos)],
      'p4': [SpanishCard(value: 7, suit: Suit.oros)],
    });
    final state = factory.create(
      observableState: observable(),
      possibleDeal: deal,
    );
    final transition = engine.playCard(
      state,
      ZapitiPlayers.human.id,
      const SpanishCard(value: 1, suit: Suit.espadas),
    );

    expect(state.playerState('p1').hand, hasLength(1));
    expect(transition.nextState.playerState('p1').hand, isEmpty);
    expect(transition.nextState.currentPlayerId, ZapitiPlayers.rightRival.id);
    expect(transition.events.first, isA<CardPlayedEvent>());
  });

  test('una baza completa usa RoundRules.resolveRound', () {
    final controller = ZapitiGameController(
      autoStart: false,
    );
    controller.startNewHand(fixedHands: const {
      'p1': [SpanishCard(value: 1, suit: Suit.espadas)],
      'p2': [SpanishCard(value: 3, suit: Suit.copas)],
      'p3': [SpanishCard(value: 4, suit: Suit.bastos)],
      'p4': [SpanishCard(value: 7, suit: Suit.oros)],
    });
    controller.turnIndex = 0;
    controller.leadIndex = 0;
    controller.playCard(
      ZapitiPlayers.human,
      const SpanishCard(value: 1, suit: Suit.espadas),
    );
    controller.playCard(
      ZapitiPlayers.rightRival,
      const SpanishCard(value: 3, suit: Suit.copas),
    );
    controller.playCard(
      ZapitiPlayers.companion,
      const SpanishCard(value: 4, suit: Suit.bastos),
    );
    final roundCompleted = controller.playCard(
      ZapitiPlayers.leftRival,
      const SpanishCard(value: 7, suit: Suit.oros),
    );
    expect(roundCompleted, isTrue);
    controller.resolveRound();

    final result = RoundRules.resolveRound([
      const PlayedCard(
        player: ZapitiPlayers.human,
        card: SpanishCard(value: 1, suit: Suit.espadas),
      ),
      const PlayedCard(
        player: ZapitiPlayers.rightRival,
        card: SpanishCard(value: 3, suit: Suit.copas),
      ),
      const PlayedCard(
        player: ZapitiPlayers.companion,
        card: SpanishCard(value: 4, suit: Suit.bastos),
      ),
      const PlayedCard(
        player: ZapitiPlayers.leftRival,
        card: SpanishCard(value: 7, suit: Suit.oros),
      ),
    ]);

    expect(result.winningTeamId, isNotNull);
  });
}
