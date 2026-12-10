import 'dart:io';
import 'dart:math';

import 'package:zapiti_app/domain/bet_state.dart';
import 'package:zapiti_app/domain/bot_bet_value_evaluator.dart';
import 'package:zapiti_app/domain/legal_actions.dart';
import 'package:zapiti_app/domain/monte_carlo_card_selector.dart';
import 'package:zapiti_app/domain/monte_carlo_difficulty_config.dart';
import 'package:zapiti_app/domain/observable_game_state.dart';
import 'package:zapiti_app/domain/played_card.dart';
import 'package:zapiti_app/domain/player.dart';
import 'package:zapiti_app/domain/signal_context.dart';
import 'package:zapiti_app/domain/spanish_card.dart';
import 'package:zapiti_app/domain/suit.dart';
import 'package:zapiti_app/domain/zapiti_deck.dart';

void main() {
  const players = [
    Player(id: 'bot', name: 'Bot', teamId: 1),
    Player(id: 'rival-a', name: 'Rival A', teamId: 2),
    Player(id: 'mate', name: 'Mate', teamId: 1),
    Player(id: 'rival-b', name: 'Rival B', teamId: 2),
  ];
  const state = ObservableGameState(
    botPlayerId: 'bot',
    players: players,
    botHand: [
      SpanishCard(value: 4, suit: Suit.bastos),
      SpanishCard(value: 2, suit: Suit.copas),
      SpanishCard(value: 12, suit: Suit.oros),
    ],
    playedCards: [],
    cardsRemainingByPlayerId: {'bot': 3, 'rival-a': 3, 'mate': 3, 'rival-b': 3},
    publiclyKnownCardsByPlayerId: {},
    currentPlayerId: 'bot',
    trickLeaderId: 'bot',
    betState: BetState(
      acceptedLevel: BetLevel.none,
      proposedLevel: null,
      proposingTeam: null,
      respondingTeam: null,
      lastRaisingTeam: null,
      responsePending: false,
    ),
    score: {1: 0, 2: 0},
    roundWins: {1: 0, 2: 0},
    visibleSignals: [],
    signalContext: SignalContext.empty,
  );
  final selector = MonteCarloCardSelector();
  compareCompanionPlans(selector);
  compareGeneratedLeads(selector, players, state.betState);
  const betEvaluator = BotBetValueEvaluator();

  for (final entry in [
    ('Hard', MonteCarloDifficultyConfigs.hard),
    ('Expert', MonteCarloDifficultyConfigs.expert),
  ]) {
    for (var warmup = 0; warmup < 2; warmup++) {
      selector.selectCard(
        botPlayerId: state.botPlayerId,
        state: state,
        config: entry.$2,
      );
    }

    final times = <int>[];
    for (var sample = 0; sample < 20; sample++) {
      final watch = Stopwatch()..start();
      selector.selectCard(
        botPlayerId: state.botPlayerId,
        state: state,
        config: entry.$2,
      );
      watch.stop();
      times.add(watch.elapsedMicroseconds);
    }
    times.sort();
    final mean = times.reduce((a, b) => a + b) / times.length;
    final median = percentile(times, 0.50);
    stdout.writeln(
      '${entry.$1} cards: mean=${mean.round()}us p50=${median}us '
      'p95=${percentile(times, 0.95)}us max=${times.last}us n=${times.length}',
    );

    const hand = HandEvaluation(
      winProbability: 0.91,
      expectedHandValue: 2.64,
      confidence: 0.7,
    );
    const legalBetActions = [
      BetAction.accept(),
      BetAction.pass(),
      BetAction.call(6),
    ];
    for (var warmup = 0; warmup < 10; warmup++) {
      betEvaluator.chooseAction(
        legalActions: legalBetActions,
        hand: hand,
        teamScore: 12,
        opponentScore: 9,
        targetScore: 30,
        acceptedValue: 1,
        pendingValue: 3,
        difficulty: entry.$1 == 'Hard' ? 4 : 5,
      );
    }
    final betTimes = <int>[];
    for (var sample = 0; sample < 100; sample++) {
      final watch = Stopwatch()..start();
      betEvaluator.chooseAction(
        legalActions: legalBetActions,
        hand: hand,
        teamScore: 12,
        opponentScore: 9,
        targetScore: 30,
        acceptedValue: 1,
        pendingValue: 3,
        difficulty: entry.$1 == 'Hard' ? 4 : 5,
      );
      watch.stop();
      betTimes.add(watch.elapsedMicroseconds);
    }
    betTimes.sort();
    final betMean = betTimes.reduce((a, b) => a + b) / betTimes.length;
    stdout.writeln(
      '${entry.$1} bets: mean=${betMean.round()}us '
      'p50=${percentile(betTimes, 0.50)}us '
      'p95=${percentile(betTimes, 0.95)}us '
      'max=${betTimes.last}us n=${betTimes.length}',
    );
  }
}

void compareGeneratedLeads(
  MonteCarloCardSelector selector,
  List<Player> players,
  BetState betState,
) {
  const config = MonteCarloDifficultyConfigs.normal;
  const positions = 24;
  const samples = 240;
  final random = Random(90210);
  var shortWins = 0;
  var fullWins = 0;
  var shortPoints = 0;
  var fullPoints = 0;
  var differingChoices = 0;
  for (var index = 0; index < positions; index++) {
    final deck = ZapitiDeck.fullDeck()..shuffle(random);
    final state = ObservableGameState(
      botPlayerId: 'bot',
      players: players,
      botHand: deck.take(3).toList(),
      playedCards: const [],
      cardsRemainingByPlayerId: const {
        'bot': 3,
        'rival-a': 3,
        'mate': 3,
        'rival-b': 3
      },
      publiclyKnownCardsByPlayerId: {'mate': deck.skip(3).take(3).toList()},
      currentPlayerId: 'bot',
      trickLeaderId: 'bot',
      betState: betState,
      score: const {1: 0, 2: 0},
      roundWins: const {1: 0, 2: 0},
      visibleSignals: const [],
      handVersion: index,
    );
    final shortChoice = selector.selectCard(
      botPlayerId: 'bot',
      state: state,
      config: config,
      pickBest: true,
    );
    final fullChoice =
        selector.compareHandPlans(state: state, config: config).first.card;
    if (shortChoice != fullChoice) differingChoices++;
    final holdout = selector.compareHandPlans(
      state: state,
      config: config,
      samples: samples,
      seed: 1301 + index,
    );
    final short = holdout.firstWhere((plan) => plan.card == shortChoice);
    final full = holdout.firstWhere((plan) => plan.card == fullChoice);
    shortWins += short.wins;
    fullWins += full.wins;
    shortPoints += short.netPoints;
    fullPoints += full.netPoints;
  }
  stdout.writeln(
      '$positions salidas reproducibles, $samples repartos por salida:');
  stdout.writeln('  Corto: ganados=$shortWins, chinos netos=$shortPoints');
  stdout.writeln('  Completo: ganados=$fullWins, chinos netos=$fullPoints');
  stdout.writeln('  Cartas distintas en $differingChoices salidas');
}

void compareCompanionPlans(MonteCarloCardSelector selector) {
  const human = Player(id: 'p1', name: 'Humano', teamId: 1);
  const rival = Player(id: 'p2', name: 'Rival', teamId: 2);
  const bot = Player(id: 'p3', name: 'Compañero', teamId: 1);
  const rearRival = Player(id: 'p4', name: 'Último rival', teamId: 2);
  const zapiti = SpanishCard(value: 4, suit: Suit.bastos);
  const humanHand = [
    SpanishCard(value: 5, suit: Suit.oros),
    SpanishCard(value: 6, suit: Suit.copas),
  ];
  const config = MonteCarloDifficultyConfigs.normal;
  const positions = [
    ('Salida con Zápiti', <PlayedCard>[]),
    (
      'El 2 de oros del compañero va ganando',
      [
        PlayedCard(player: human, card: SpanishCard(value: 2, suit: Suit.oros)),
        PlayedCard(
            player: rival, card: SpanishCard(value: 11, suit: Suit.espadas)),
      ],
    ),
  ];

  for (final (label, cardsOnTable) in positions) {
    final lead = cardsOnTable.isEmpty ? bot : human;
    final knownHumanHand = [
      ...humanHand,
      if (cardsOnTable.isEmpty) const SpanishCard(value: 2, suit: Suit.oros),
    ];
    final state = ObservableGameState(
      botPlayerId: bot.id,
      players: const [human, rival, bot, rearRival],
      botHand: const [
        zapiti,
        SpanishCard(value: 12, suit: Suit.bastos),
        SpanishCard(value: 5, suit: Suit.copas),
      ],
      playedCards: cardsOnTable,
      cardsRemainingByPlayerId: {
        human.id: knownHumanHand.length,
        rival.id: cardsOnTable.isEmpty ? 3 : 2,
        bot.id: 3,
        rearRival.id: 3,
      },
      publiclyKnownCardsByPlayerId: {human.id: knownHumanHand},
      currentPlayerId: bot.id,
      trickLeaderId: lead.id,
      betState: const BetState(
        acceptedLevel: BetLevel.none,
        proposedLevel: null,
        proposingTeam: null,
        respondingTeam: null,
        lastRaisingTeam: null,
        responsePending: false,
      ),
      score: const {1: 0, 2: 0},
      roundWins: const {1: 0, 2: 0},
      visibleSignals: const [],
    );

    final timings = <String, List<int>>{'Corto': [], 'Completo': []};
    late SpanishCard shortChoice;
    late SpanishCard fullChoice;
    for (var trial = 0; trial < 6; trial++) {
      final watch = Stopwatch()..start();
      shortChoice = selector.selectCard(
        botPlayerId: bot.id,
        state: state,
        config: config,
        pickBest: true,
      );
      if (trial > 0) timings['Corto']!.add(watch.elapsedMicroseconds);
      watch.reset();
      fullChoice =
          selector.compareHandPlans(state: state, config: config).first.card;
      if (trial > 0) timings['Completo']!.add(watch.elapsedMicroseconds);
    }
    final holdout = selector.compareHandPlans(
      state: state,
      config: config,
      samples: 240,
      seed: 1301,
    );
    stdout.writeln('$label (240 repartos de evaluación):');
    for (final plan in holdout) {
      stdout.writeln(
          '  ${plan.card}: ganados=${plan.wins}, chinos netos=${plan.netPoints}');
    }
    for (final (strategy, card) in [
      ('Corto', shortChoice),
      ('Completo', fullChoice)
    ]) {
      final times = timings[strategy]!..sort();
      stdout.writeln(
          '  $strategy elige $card (${percentile(times, 0.5)} us de mediana)');
    }
  }
}

int percentile(List<int> sorted, double quantile) =>
    sorted[((sorted.length - 1) * quantile).round()];
