import 'dart:math';

import 'bot_truco_strategy.dart';
import 'game_state_simulator.dart';
import 'hand_rules.dart';
import 'legal_actions.dart';
import 'observable_game_state.dart';
import 'possible_deal_sampler.dart';
import 'round_result.dart';
import 'spanish_card.dart';
import 'truco_rules.dart';
import 'zapiti_deck.dart';
import 'zapiti_rules.dart';

class HandEvaluation {
  final double winProbability;
  final double expectedHandValue;
  final double confidence;
  final double? lossProbability;

  const HandEvaluation({
    required this.winProbability,
    required this.expectedHandValue,
    required this.confidence,
    this.lossProbability,
  });
}

class BotBetValueEvaluator {
  const BotBetValueEvaluator();

  HandEvaluation evaluatePosition({
    required ObservableGameState state,
    required HandEvaluation fallback,
    required int samples,
    required int handValue,
  }) {
    final bot =
        state.players.firstWhere((player) => player.id == state.botPlayerId);
    final played = state.playedCards;
    final highest = ZapitiRules.winnerCard(ZapitiDeck.fullDeck());
    final topPlay = played.where((play) => play.card == highest).firstOrNull;
    if (topPlay != null) {
      final result = HandRules.resolve([
        ...state.completedTricks,
        RoundResult(winner: topPlay, playedCards: played),
      ]);
      final winningTeam = result.winningTeamId;
      if (winningTeam != null) {
        final wins = winningTeam == bot.teamId ? 1.0 : 0.0;
        return HandEvaluation(
          winProbability: wins,
          lossProbability: 1 - wins,
          expectedHandValue: wins * handValue - (1 - wins) * handValue,
          confidence: 1,
        );
      }
    }
    if (samples <= 0) return fallback;

    final turnIndex = state.players
        .indexWhere((player) => player.id == state.currentPlayerId);
    final leadIndex =
        state.players.indexWhere((player) => player.id == state.trickLeaderId);
    final random = Random(0);
    const sampler = UniformPossibleDealSampler();
    const simulator = GameStateSimulator();
    var wins = 0;
    var losses = 0;
    for (var i = 0; i < samples; i++) {
      final deal = sampler.sample(state, random);
      final result = simulator.simulateToEnd(
        SimulatedHandSnapshot(
          players: state.players,
          hands: deal.handsByPlayerId,
          playedCards: played,
          roundHistory: state.completedTricks,
          roundWins: state.roundWins,
          turnIndex: turnIndex,
          leadIndex: leadIndex,
          handValue: handValue,
        ),
        difficulty: 2,
      );
      if (result.winningTeamId == bot.teamId) {
        wins++;
      } else if (result.winningTeamId != null) {
        losses++;
      }
    }
    return HandEvaluation(
      winProbability: wins / samples,
      lossProbability: losses / samples,
      expectedHandValue: (wins - losses) * handValue / samples,
      confidence: fallback.confidence,
    );
  }

  static double openingMarginForDifficulty(int difficulty) =>
      switch (difficulty) {
        >= 5 => 2.1,
        4 => 1.25,
        3 => 1.0,
        _ => 1.0,
      };

  // Empirical monotonic calibration against complete, greedy-played hands.
  static const _calibration = <(double, double)>[
    (0.0, 0.02),
    (0.25, 0.04),
    (0.35, 0.19),
    (0.45, 0.236),
    (0.55, 0.331),
    (0.65, 0.473),
    (0.74, 0.584),
    (0.825, 0.817),
    (1.0, 0.98),
  ];

  static double calibrateWinProbability(double probability) {
    final p = probability.clamp(0.0, 1.0);
    for (var i = 1; i < _calibration.length; i++) {
      final (x1, y1) = _calibration[i];
      if (p <= x1) {
        final (x0, y0) = _calibration[i - 1];
        return y0 + (p - x0) / (x1 - x0) * (y1 - y0);
      }
    }
    return _calibration.last.$2;
  }

  HandEvaluation evaluateHand({
    required Iterable<SpanishCard> ownHand,
    required int cardsOnTable,
    required int teamRoundWins,
    required int opponentRoundWins,
    bool hasStrongSignal = false,
    bool opponentHasStrongSignal = false,
  }) {
    var probability = 0.12 +
        BotTrucoStrategy.evaluateHandStrength(ownHand) * 0.76 +
        (teamRoundWins - opponentRoundWins) * 0.12 +
        (cardsOnTable.clamp(0, 3) * 0.025) +
        (hasStrongSignal ? 0.06 : 0) -
        (opponentHasStrongSignal ? 0.07 : 0);
    probability = calibrateWinProbability(
      probability.clamp(0.05, 0.95).toDouble(),
    );
    return HandEvaluation(
      winProbability: probability,
      expectedHandValue: probability * 3 - (1 - probability),
      confidence: (0.35 + cardsOnTable * 0.12).clamp(0.35, 0.71).toDouble(),
    );
  }

  double actionValue({
    required BetAction action,
    required HandEvaluation hand,
    required int teamScore,
    required int opponentScore,
    required int targetScore,
    required int acceptedValue,
    required int pendingValue,
    required int proposedValue,
    required int difficulty,
  }) {
    int points(int score, int nominal) => TrucoRules.awardedPointsForTeam(
          teamScore: score,
          targetScore: targetScore,
          nominalValue: nominal,
        );

    double utility(int score, int award) {
      final resultingScore = score + award;
      final progress = (resultingScore - score).toDouble();
      final terminal = resultingScore >= targetScore ? targetScore * 1.5 : 0.0;
      return progress + terminal;
    }

    final p = hand.winProbability;
    final loss = hand.lossProbability ?? 1 - p;
    switch (action.type) {
      case BetActionType.pass:
        return -utility(opponentScore, points(opponentScore, acceptedValue));
      case BetActionType.accept:
        final riskAversion = switch (difficulty) {
          >= 5 => 0.85,
          4 => 0.75,
          3 => 0.45,
          _ => 0.2,
        };
        final exposure = pendingValue * pendingValue / targetScore;
        return p * utility(teamScore, points(teamScore, pendingValue)) -
            loss * utility(opponentScore, points(opponentScore, pendingValue)) -
            riskAversion * loss * exposure;
      case BetActionType.call:
        final value = action.value ?? proposedValue;
        final current = p *
                utility(teamScore, points(teamScore, acceptedValue)) -
            loss * utility(opponentScore, points(opponentScore, acceptedValue));
        final raised = p * utility(teamScore, points(teamScore, value)) -
            loss * utility(opponentScore, points(opponentScore, value));
        final foldProbability = (0.12 + (p - 0.5) * 0.25).clamp(0.02, 0.24);
        final raiseValue = foldProbability *
                utility(teamScore, points(teamScore, acceptedValue)) +
            (1 - foldProbability) * raised;
        final riskAversion = difficulty >= 5
            ? 0.18
            : difficulty == 4
                ? 0.12
                : difficulty == 3
                    ? 0.06
                    : 0.0;
        if (value > pendingValue) {
          return raiseValue -
              (difficulty >= 5
                      ? 2.2
                      : difficulty == 4
                          ? 2.0
                          : 1.2) *
                  loss *
                  value *
                  value /
                  targetScore;
        }
        return (raiseValue - current) - riskAversion * (value - acceptedValue);
    }
  }

  BetAction? chooseAction({
    required List<BetAction> legalActions,
    required HandEvaluation hand,
    required int teamScore,
    required int opponentScore,
    required int targetScore,
    required int acceptedValue,
    required int pendingValue,
    required int difficulty,
    bool deferOpening = false,
  }) {
    if (legalActions.isEmpty) return null;
    final hasResponse = legalActions.any((a) => a.type == BetActionType.accept);
    if (!hasResponse) {
      final call =
          legalActions.where((a) => a.type == BetActionType.call).firstOrNull;
      if (call == null) return null;
      final value = actionValue(
        action: call,
        hand: hand,
        teamScore: teamScore,
        opponentScore: opponentScore,
        targetScore: targetScore,
        acceptedValue: acceptedValue,
        pendingValue: pendingValue,
        proposedValue: call.value!,
        difficulty: difficulty,
      );
      final isOpening =
          pendingValue == 1 && acceptedValue == 1 && call.value == 3;
      if (isOpening) {
        if (deferOpening) return null;
        final uncertaintyMargin = (1 - hand.confidence).clamp(0.0, 1.0) * 0.5;
        final difficultyMargin = difficulty >= 5 ? 0.15 : 0.05;
        final openingMargin = openingMarginForDifficulty(difficulty);
        final requiredMargin =
            openingMargin + uncertaintyMargin + difficultyMargin;
        return value > requiredMargin ? call : null;
      }
      return value > 0.0 ? call : null;
    }

    final pass = legalActions.firstWhere((a) => a.type == BetActionType.pass);
    final accept =
        legalActions.firstWhere((a) => a.type == BetActionType.accept);
    // Bank the offered points when every continuation favors this team.
    if (hand.winProbability == 1) return accept;
    final acceptValue = actionValue(
      action: accept,
      hand: hand,
      teamScore: teamScore,
      opponentScore: opponentScore,
      targetScore: targetScore,
      acceptedValue: acceptedValue,
      pendingValue: pendingValue,
      proposedValue: pendingValue,
      difficulty: difficulty,
    );
    final passValue = actionValue(
      action: pass,
      hand: hand,
      teamScore: teamScore,
      opponentScore: opponentScore,
      targetScore: targetScore,
      acceptedValue: acceptedValue,
      pendingValue: pendingValue,
      proposedValue: pendingValue,
      difficulty: difficulty,
    );
    final raise =
        legalActions.where((a) => a.type == BetActionType.call).firstOrNull;
    if (raise != null &&
        actionValue(
              action: raise,
              hand: hand,
              teamScore: teamScore,
              opponentScore: opponentScore,
              targetScore: targetScore,
              acceptedValue: pendingValue,
              pendingValue: pendingValue,
              proposedValue: raise.value!,
              difficulty: difficulty,
            ) >
            acceptValue + 0.5 + (raise.value! - pendingValue) * 0.1) {
      return raise;
    }
    return acceptValue > passValue ? accept : pass;
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
