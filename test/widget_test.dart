import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:zapiti_app/domain/spanish_card.dart';
import 'package:zapiti_app/domain/played_card.dart';
import 'package:zapiti_app/domain/round_result.dart';
import 'package:zapiti_app/domain/suit.dart';
import 'package:zapiti_app/domain/zapiti_game_controller.dart';
import 'package:zapiti_app/domain/zapiti_players.dart';
import 'package:zapiti_app/domain/team_rules.dart';
import 'package:zapiti_app/l10n/zapiti_localizations.dart';
import 'package:zapiti_app/main.dart';
import 'package:zapiti_app/screens/game_screen.dart';
import 'package:zapiti_app/services/app_version_check_service.dart';

void main() {
  const musicChannel = MethodChannel('zapiti/music');
  const companionOrderWindow = Duration(seconds: 3);
  const beforeCompanionOrderWindow = Duration(milliseconds: 2999);
  const oneMillisecond = Duration(milliseconds: 1);
  const companionSignalResponseDelay = Duration(milliseconds: 400);
  const beforeCompanionSignalResponse = Duration(milliseconds: 399);
  const postOrderVisualDelay = Duration(milliseconds: 220);
  // Let the rival show its signal and think within the 3-second order window.
  const rivalBotUnaffectedProbe = Duration(milliseconds: 2600);
  const finishAutoBotFlow = Duration(seconds: 9);
  const incomingBetCardPreviewDuration = Duration(milliseconds: 700);
  const incomingBetCardPreviewFadeDuration = Duration(milliseconds: 90);

  setUp(() async {
    await ZapitiI18n.load();
    GameScreen.versionCheckService = AppVersionCheckService(
      manifestUri: null,
      installedVersionProvider: () async => '0.1.0',
    );
  });

  Future<void> startGame(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    expect(find.text('JUGAR'), findsOneWidget);
    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();

    expect(find.text('Elige tu personaje'), findsOneWidget);
    final startButton = find.text('EMPEZAR PARTIDA');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pumpAndSettle();

    expect(find.text('Elige dificultad'), findsOneWidget);
    final playButton = find.text('JUGAR');
    await tester.ensureVisible(playButton);
    await tester.tap(playButton);
    await tester.pumpAndSettle();
  }

  Future<void> pumpTimersInSlices(
    WidgetTester tester,
    Duration duration,
  ) async {
    var remainingMs = duration.inMilliseconds;
    while (remainingMs > 0) {
      final sliceMs = remainingMs < 100 ? remainingMs : 100;
      await tester.pump(Duration(milliseconds: sliceMs));
      remainingMs -= sliceMs;
    }
  }

  Future<dynamic> showIncomingTrucoResponseOverlay(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareIncomingTrucoResponseForTesting();
    await tester.pump();

    expect(find.text('Te cantan 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('truco-response-panel-opacity')),
        findsOneWidget);
    return gameState;
  }

  Future<void> openTutorialAlVerStep(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('TUTORIAL'));
    await tester.pumpAndSettle();

    for (var index = 0; index < 7; index += 1) {
      await tester.ensureVisible(find.byType(ChoiceChip).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ChoiceChip).first);
      await tester.pump();
      await tester.ensureVisible(find.byTooltip('Siguiente').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Siguiente').last);
      await tester.pumpAndSettle();
    }

    expect(find.text('Al ver y final'), findsOneWidget);
  }

  double trucoResponsePanelOpacity(WidgetTester tester) {
    return tester
        .widget<AnimatedOpacity>(
          find.byKey(const ValueKey('truco-response-panel-opacity')),
        )
        .opacity;
  }

  testWidgets('muestra selector de personajes antes de jugar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    expect(find.text('JUGAR'), findsOneWidget);
    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();

    expect(find.text('Elige tu personaje'), findsOneWidget);
    expect(find.text('Tu personaje'), findsOneWidget);
    expect(find.text('Jugador 1'), findsAtLeastNWidgets(1));
    expect(find.text('Jugador 2'), findsOneWidget);
    expect(find.text('Jugador 3'), findsOneWidget);
    expect(find.text('Jugador 4'), findsOneWidget);
  });

  testWidgets(
      'puede iniciar partida local tras un estado multijugador cancelado',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.simulateStaleMultiplayerCancellationForTesting();
    await tester.pumpAndSettle();

    expect(gameState.isMultiplayerMatchForTesting, isTrue);
    expect(gameState.multiplayerMatchCanceledForTesting, isTrue);
    expect(find.text('JUGAR'), findsOneWidget);

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();

    expect(gameState.isMultiplayerMatchForTesting, isFalse);
    expect(gameState.multiplayerMatchCanceledForTesting, isFalse);
    expect(find.text('Elige tu personaje'), findsOneWidget);
    expect(find.text('La partida se ha cancelado.'), findsNothing);

    final startButton = find.text('EMPEZAR PARTIDA');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pumpAndSettle();

    expect(find.text('Elige dificultad'), findsOneWidget);

    final playButton = find.text('JUGAR');
    await tester.ensureVisible(playButton);
    await tester.tap(playButton);
    await tester.pumpAndSettle();

    expect(gameState.isMultiplayerMatchForTesting, isFalse);
    expect(gameState.gameController.players.length, 4);
    expect(gameState.gameController.humanPlayerId, 'p1');
  });

  testWidgets(
      'multijugador remoto al salir no contamina manos de la partida offline',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.simulateActiveRemoteMultiplayerMatchForTesting();
    await tester.pumpAndSettle();

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EMPEZAR PARTIDA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['isMultiplayerMatch'], isFalse);
    expect(snapshot['players'], ['p1', 'p2', 'p3', 'p4']);
    expect(snapshot['controllerPlayers'], ['p1', 'p2', 'p3', 'p4']);
    expect(snapshot['humanPlayerId'], 'p1');
    expect(snapshot['roomId'], isNull);
    expect(snapshot['localGamePlayerId'], isNull);
    expect(snapshot['hasSocket'], isFalse);
    expect(snapshot['controlledPlayerIds'], ['p1']);
    expect(snapshot['activeSignals'], 0);
    expect(snapshot['pendingOrders'], 0);
    expect(snapshot['cardsRemaining'], {
      'p1': 3,
      'p2': 3,
      'p3': 3,
      'p4': 3,
    });
    expect(
      (snapshot['hands'] as Map).keys.any(
            (key) => key.toString().startsWith('player_remote_'),
          ),
      isFalse,
    );
  });

  testWidgets('pedir senas multijugador es privado y repetible',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareMultiplayerSignalRequestScenarioForTesting(
      localPlayerId: 'player_b',
    );
    await tester.pump();

    for (var i = 1; i <= 5; i += 1) {
      final requestId = 'req_$i';
      gameState.simulateIncomingSignalRequestForTesting(
        senderPlayerId: 'player_a',
        receiverPlayerId: 'player_b',
        requestId: requestId,
      );
      await tester.pump();

      expect(gameState.companionPrivateSignalStatusForTesting,
          'Jugador A te pide seña');
      expect(gameState.companionPrivateSignalRequestIdForTesting, requestId);

      await tester.pump(const Duration(seconds: 2));
      expect(gameState.companionPrivateSignalStatusForTesting, isNull);
    }

    gameState.prepareMultiplayerSignalRequestScenarioForTesting(
      localPlayerId: 'player_a',
    );
    gameState.simulateIncomingSignalRequestForTesting(
      senderPlayerId: 'player_a',
      receiverPlayerId: 'player_b',
      requestId: 'sender_should_ignore',
    );
    await tester.pump();
    expect(gameState.companionPrivateSignalStatusForTesting, isNull);

    gameState.prepareMultiplayerSignalRequestScenarioForTesting(
      localPlayerId: 'player_c',
    );
    gameState.simulateIncomingSignalRequestForTesting(
      senderPlayerId: 'player_a',
      receiverPlayerId: 'player_b',
      requestId: 'rival_should_ignore',
    );
    await tester.pump();
    expect(gameState.companionPrivateSignalStatusForTesting, isNull);
  });

  testWidgets('menu principal abre tutorial y opciones', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    expect(find.text('JUGAR'), findsOneWidget);
    expect(find.text('TUTORIAL'), findsOneWidget);
    expect(find.text('MULTIJUGADOR'), findsOneWidget);
    expect(find.text('OPCIONES'), findsOneWidget);

    await tester.tap(find.text('TUTORIAL'));
    await tester.pumpAndSettle();

    expect(find.text('TUTORIAL'), findsOneWidget);
    expect(
      find.textContaining('Juegas con tu pareja contra dos rivales.'),
      findsOneWidget,
    );
    expect(find.text('VOLVER'), findsOneWidget);

    await tester.tap(find.text('PRÁCTICA'));
    await tester.pumpAndSettle();

    expect(find.text('Guarda la fuerte'), findsOneWidget);
    expect(find.text('Elige la mejor jugada'), findsOneWidget);
    await tester.tap(find.text('Tirar 4 Copas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('guardas el As de Espadas'), findsOneWidget);

    await tester.tap(find.text('MESA'));
    await tester.pumpAndSettle();

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    expect(find.text('Guarda la fuerte'), findsOneWidget);
    expect(find.textContaining('conserva el As de Espadas'), findsOneWidget);
    expect(gameState.gameController.playedCards.length, 3);
    expect(gameState.gameController.currentPlayer.id, 'p1');

    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(4);
    });
    await tester.pumpAndSettle();
    expect(find.text('PEDIR SEÑA'), findsOneWidget);
    await tester.tap(find.text('PEDIR SEÑA'));
    await tester.pump(companionSignalResponseDelay);
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(5);
    });
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('4 de Bastos'));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(6);
    });
    await tester.pumpAndSettle();
    expect(find.text('CANTAR TRUCO'), findsOneWidget);
    await tester.tap(find.text('CANTAR TRUCO'));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(6);
    });
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Vas pobre, pero los rivales ya ven mesa dudosa. Canta truco como farol.',
      ),
      findsOneWidget,
    );
    expect(find.text('PEDIR SEÑA'), findsOneWidget);
    await tester.tap(find.text('PEDIR SEÑA'));
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Vas pobre, pero los rivales ya ven mesa dudosa. Canta truco como farol.',
      ),
      findsOneWidget,
    );
    expect(find.text('Pasa truco malo'), findsNothing);

    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(7);
    });
    await tester.pumpAndSettle();
    expect(find.text('Pasa truco malo'), findsOneWidget);
    expect(find.text('Te cantan 3'), findsOneWidget);
    await tester.tap(find.text('RECHAZAR'));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Tutorial completado'),
      findsOneWidget,
    );
    await tester.tap(find.text('OPCIONES').first);
    await tester.pumpAndSettle();
    expect(find.text('Opciones'), findsNothing);
    await tester.tap(find.text('AYUDA SEÑAS').first);
    await tester.pumpAndSettle();
    expect(find.text('Orden y señas'), findsNothing);

    await tester.tap(find.text('VOLVER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SALIR').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();

    expect(find.text('OPCIONES'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Mostrar ayuda'), findsNothing);
    expect(find.text('Permitir pasar mano'), findsNothing);
  });

  testWidgets('tutorial de mesa mantiene el paso tras una respuesta incorrecta',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(0);
    });
    await tester.pumpAndSettle();

    final wrongAction = gameState.playGuidedTutorialCardForTesting(
      const SpanishCard(value: 1, suit: Suit.espadas),
    );
    await tester.pump();

    expect(gameState.guidedTutorialStatusForTesting, contains('Casi'));

    await tester.pump(const Duration(milliseconds: 1300));
    await wrongAction;

    expect(gameState.guidedTutorialScenarioIndexForTesting, 0);
    expect(gameState.guidedTutorialCompletedForTesting, isFalse);
  });

  testWidgets('tutorial de mesa permite reintentar y avanzar una vez',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(0);
    });
    await tester.pumpAndSettle();

    final wrongAction = gameState.playGuidedTutorialCardForTesting(
      const SpanishCard(value: 1, suit: Suit.espadas),
    );
    await tester.pump(const Duration(milliseconds: 1300));
    await wrongAction;

    final correctAction = gameState.playGuidedTutorialCardForTesting(
      const SpanishCard(value: 4, suit: Suit.copas),
    );
    await tester.pump();
    expect(gameState.guidedTutorialScenarioIndexForTesting, 0);

    await tester.pump(const Duration(milliseconds: 1300));
    await correctAction;

    expect(gameState.guidedTutorialScenarioIndexForTesting, 1);
    expect(gameState.guidedTutorialCompletedForTesting, isFalse);
  });

  testWidgets('tutorial de mesa ignora varios errores consecutivos',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(0);
    });
    await tester.pumpAndSettle();

    for (var attempt = 0; attempt < 3; attempt += 1) {
      final wrongAction = gameState.playGuidedTutorialCardForTesting(
        const SpanishCard(value: 1, suit: Suit.espadas),
      );
      await tester.pump(const Duration(milliseconds: 1300));
      await wrongAction;
      expect(gameState.guidedTutorialScenarioIndexForTesting, 0);
    }
  });

  testWidgets('tutorial de mesa no avanza dos veces por una accion correcta',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(0);
    });
    await tester.pumpAndSettle();

    final firstAction = gameState.playGuidedTutorialCardForTesting(
      const SpanishCard(value: 4, suit: Suit.copas),
    );
    final secondAction = gameState.playGuidedTutorialCardForTesting(
      const SpanishCard(value: 4, suit: Suit.copas),
    );

    await tester.pump(const Duration(milliseconds: 1300));
    await firstAction;
    await secondAction;

    expect(gameState.guidedTutorialScenarioIndexForTesting, 1);
  });

  testWidgets('tutorial valida tipos interactivos compartidos', (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setState(() {
      gameState.loadGuidedTutorialScenarioForTesting(3);
    });
    await tester.pumpAndSettle();
    gameState.giveGuidedTutorialSignalForTesting('4 Bastos');
    await tester.pump(const Duration(milliseconds: 1300));
    expect(gameState.guidedTutorialScenarioIndexForTesting, 3);

    final requestSignal = gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump(companionSignalResponseDelay);
    await tester.pump(const Duration(milliseconds: 1300));
    await requestSignal;
    expect(gameState.guidedTutorialScenarioIndexForTesting, 4);

    gameState.giveGuidedTutorialSignalForTesting('7 Copas');
    await tester.pump(const Duration(milliseconds: 1300));
    expect(gameState.guidedTutorialScenarioIndexForTesting, 4);

    gameState.giveGuidedTutorialSignalForTesting('4 Bastos');
    await tester.pump(const Duration(milliseconds: 1300));
    expect(gameState.guidedTutorialScenarioIndexForTesting, 5);

    final wrongCard = gameState.playGuidedTutorialCardForTesting(
      const SpanishCard(value: 4, suit: Suit.bastos),
    );
    await tester.pump(const Duration(milliseconds: 1300));
    await wrongCard;
    expect(gameState.guidedTutorialScenarioIndexForTesting, 5);

    gameState.callGuidedTutorialTrucoForTesting();
    await tester.pump(const Duration(milliseconds: 1300));
    expect(gameState.guidedTutorialScenarioIndexForTesting, 6);

    gameState.callGuidedTutorialTrucoForTesting();
    await tester.pump(const Duration(milliseconds: 1300));
    expect(gameState.guidedTutorialScenarioIndexForTesting, 7);

    gameState.passGuidedTutorialTrucoForTesting();
    await tester.pump(const Duration(milliseconds: 1300));
    expect(gameState.guidedTutorialCompletedForTesting, isTrue);
  });

  testWidgets('tutorial informativo no avanza con respuesta incorrecta',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1200));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('TUTORIAL'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Gastar alta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gastar alta'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Casi'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Siguiente').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Siguiente').last);
    await tester.pumpAndSettle();

    expect(find.text('Guardar fuerza'), findsOneWidget);
    expect(find.text('Gastar alta'), findsOneWidget);

    await tester.ensureVisible(find.text('Guardar fuerza'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar fuerza'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Siguiente').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Siguiente').last);
    await tester.pumpAndSettle();

    expect(find.text('Salvar reparto'), findsOneWidget);
    expect(find.text('Probar suerte'), findsOneWidget);
  });

  testWidgets('tutorial al ver explica 2 chinos y bloqueo de truco',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1200));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await openTutorialAlVerStep(tester);

    expect(find.textContaining('2 chinos'), findsWidgets);
    expect(find.textContaining('juega por 2'), findsOneWidget);
    expect(find.textContaining('No se puede cantar Truco'), findsOneWidget);
  });

  testWidgets('tutorial al ver con respuesta incorrecta no avanza',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1200));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await openTutorialAlVerStep(tester);

    await tester.tap(find.text('Perder partida'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Casi'), findsOneWidget);

    await tester.tap(find.byTooltip('Siguiente').last);
    await tester.pumpAndSettle();

    expect(find.text('Al ver y final'), findsOneWidget);
    expect(find.text('Conceder 2'), findsOneWidget);
    expect(find.text('Perder partida'), findsOneWidget);
  });

  testWidgets('tutorial al ver con respuesta correcta avanza un paso',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1200));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await openTutorialAlVerStep(tester);

    await tester.tap(find.text('Conceder 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Siguiente').last);
    await tester.pumpAndSettle();

    expect(find.text('Objetivo'), findsOneWidget);
    expect(find.text('Guardar fuerza'), findsOneWidget);
  });

  testWidgets('tutorial al ver renderiza bien en movil pequeno',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await openTutorialAlVerStep(tester);

    expect(find.text('Al ver y final'), findsOneWidget);
    expect(
      find.textContaining('irte a casa regala 2 chinos'),
      findsOneWidget,
    );
    expect(
      find.textContaining('No se puede cantar Truco ni subir'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('tutorial al ver sigue cargando textos en ingles',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1200));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('TUTORIAL'));
    await tester.pumpAndSettle();

    for (var index = 0; index < 7; index += 1) {
      await tester.ensureVisible(find.byType(ChoiceChip).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ChoiceChip).first);
      await tester.pump();
      await tester.ensureVisible(find.byTooltip('Siguiente').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Siguiente').last);
      await tester.pumpAndSettle();
    }

    expect(find.text('Al ver and endgame'), findsOneWidget);
    expect(
      find.textContaining('going home gives away 2 points'),
      findsOneWidget,
    );
    expect(
      find.textContaining('You cannot call truco or raise'),
      findsOneWidget,
    );
  });

  testWidgets('practica del tutorial no avanza hasta acertar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1200));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('TUTORIAL'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.touch_app_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tirar As Espadas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Casi'), findsOneWidget);

    await tester.tap(find.byTooltip('Siguiente').first);
    await tester.pumpAndSettle();

    expect(find.text('Tirar 4 Copas'), findsOneWidget);
    expect(find.text('Tirar As Espadas'), findsOneWidget);

    await tester.tap(find.text('Tirar 4 Copas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Siguiente').first);
    await tester.pumpAndSettle();

    expect(find.text('Tirar 3 Bastos'), findsOneWidget);
    expect(find.text('Tirar 7 Copas'), findsOneWidget);
  });

  testWidgets('al recibir truco muestra inicialmente las cartas humanas',
      (tester) async {
    await showIncomingTrucoResponseOverlay(tester);

    expect(trucoResponsePanelOpacity(tester), 0.16);
  });

  testWidgets('preview de cartas de truco no desaparece inmediatamente',
      (tester) async {
    await showIncomingTrucoResponseOverlay(tester);

    await tester.pump();
    expect(trucoResponsePanelOpacity(tester), 0.16);

    await tester.pump(incomingBetCardPreviewDuration ~/ 2);
    expect(trucoResponsePanelOpacity(tester), 0.16);
  });

  testWidgets('preview inicial de truco termina tras la duracion configurada',
      (tester) async {
    await showIncomingTrucoResponseOverlay(tester);

    await tester.pump(incomingBetCardPreviewDuration);
    await tester.pump(incomingBetCardPreviewFadeDuration);

    expect(trucoResponsePanelOpacity(tester), 1);
    expect(find.text('Te cantan 3'), findsOneWidget);
  });

  testWidgets('la IA puede cantar truco antes de jugar carta en segunda baza',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareBotBetScenarioForTesting(
      firstRoundTie: true,
      favorable: true,
      markTeamAsAlreadyConsidered: true,
    );
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
    await tester.pump();

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], 3);
    expect(snapshot['botCardSelections'], 0);
  });

  testWidgets('la IA evalua Seis antes de jugar cuando Truco ya fue aceptado',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareBotBetScenarioForTesting(
      firstRoundTie: true,
      acceptedTruco: true,
      favorable: true,
    );
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
    await tester.pump();

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], 6);
    expect(snapshot['botCardSelections'], 0);
  });

  testWidgets('si el mismo equipo fue el ultimo en subir no vuelve a subir',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareBotBetScenarioForTesting(
      firstRoundTie: true,
      acceptedTruco: true,
      botLastRaised: true,
      favorable: true,
    );
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await pumpTimersInSlices(tester, const Duration(seconds: 9));
    await advance;
    await tester.pump();

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], isNull);
    expect(snapshot['botCardSelections'], greaterThan(0));
  });

  testWidgets('el rival acepta truco con primera ganada y Zapiti en segunda',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    final game = gameState.gameController as ZapitiGameController;
    const firstWinner = PlayedCard(
      player: ZapitiPlayers.leftRival,
      card: SpanishCard(value: 3, suit: Suit.oros),
    );
    const zapiti = PlayedCard(
      player: ZapitiPlayers.leftRival,
      card: SpanishCard(value: 4, suit: Suit.bastos),
    );
    game.startNewHand(fixedHands: const {
      'p1': [SpanishCard(value: 5, suit: Suit.copas)],
      'p2': [SpanishCard(value: 4, suit: Suit.copas)],
      'p3': [SpanishCard(value: 5, suit: Suit.oros)],
      'p4': [SpanishCard(value: 6, suit: Suit.oros)],
    });
    game.roundHistory.add(const RoundResult(
      winner: firstWinner,
      playedCards: [firstWinner],
    ));
    game.roundWins[TeamRules.teamTwo] = 1;
    game.leadIndex = 3;
    game.turnIndex = 0;
    game.playedCards.add(zapiti);
    game.callTruco(ZapitiPlayers.human, value: 3);

    final response = gameState.resolveBotTrucoResponseForTesting();
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await response;

    expect(game.handValue, 3);
    expect(game.pendingTrucoValue, isNull);
    expect(game.handFinished, isFalse);
  });

  testWidgets('BET-FLOW-001 aceptar Seis sigue a carta sin reabrir Nueve',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareBotCounterRaiseResponseForTesting();
    final response = gameState.resolveBotTrucoResponseForTesting();
    await pumpTimersInSlices(tester, const Duration(seconds: 9));
    await response;
    await tester.pump();

    final controller = gameState.gameController as ZapitiGameController;
    expect(controller.handValue, 6);
    expect(controller.pendingTrucoValue, isNull);
    expect(controller.playedCards, hasLength(1));
    expect(controller.playedCards.single.player, ZapitiPlayers.leftRival);
    expect(
        gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'], 1);
  });

  testWidgets('BET-FLOW-004 aceptar Doce sigue a carta sin reabrir Quince',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareBotCounterRaiseResponseForTesting(pendingValue: 12);
    final response = gameState.resolveBotTrucoResponseForTesting();
    await pumpTimersInSlices(tester, const Duration(seconds: 9));
    await response;
    await tester.pump();

    final controller = gameState.gameController as ZapitiGameController;
    expect(controller.handValue, 12);
    expect(controller.pendingTrucoValue, isNull);
    expect(controller.playedCards, hasLength(1));
    expect(controller.playedCards.single.player, ZapitiPlayers.leftRival);
    expect(
        gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'], 1);
  });

  testWidgets('truca tu hace que el companero evalue truco antes de jugar',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareCompanionBotTrucaTuScenarioForTesting();
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(const Duration(milliseconds: 100));
    gameState.sendTrucaTuForTesting();
    await tester.pump(postOrderVisualDelay);

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], 3);
    expect(snapshot['pendingOrders'], 0);
    expect(snapshot['botCardSelections'], 0);
    expect(gameState.gameController.playedCards, isEmpty);
    await tester.pump(const Duration(milliseconds: 180));
    await advance;
    await tester.pump(const Duration(milliseconds: 180));
  });

  testWidgets('truca tu ejecuta la apuesta legal aunque la mano sea floja',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareCompanionBotTrucaTuScenarioForTesting(favorable: false);
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(const Duration(milliseconds: 100));
    gameState.sendTrucaTuForTesting();
    await tester.pump(postOrderVisualDelay);

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], 3);
    expect(snapshot['pendingOrders'], 0);
    expect(gameState.gameController.playedCards, isEmpty);
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('truca tu evalua seis y nunca vuelve a truco', (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareCompanionBotTrucaTuScenarioForTesting(acceptedTruco: true);
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(const Duration(milliseconds: 100));
    gameState.sendTrucaTuForTesting();
    await tester.pump(postOrderVisualDelay);

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], 6);
    expect(snapshot['botCardSelections'], 0);
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
    await tester.pump(const Duration(milliseconds: 180));
  });

  testWidgets('truca tu respeta alternancia y no re-sube tras propia subida',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareCompanionBotTrucaTuScenarioForTesting(
      acceptedTruco: true,
      botLastRaised: true,
    );
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(const Duration(milliseconds: 100));
    gameState.sendTrucaTuForTesting();
    await tester.pump(postOrderVisualDelay);

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], isNull);
    expect(gameState.gameController.playedCards, isNotEmpty);
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('truca tu no produce apuesta ilegal en al ver', (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareCompanionBotTrucaTuScenarioForTesting(alVer: true);
    gameState.sendTrucaTuForTesting();
    await tester.pump();

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(companionOrderWindow);

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], isNull);
    expect(gameState.gameController.playedCards, isEmpty);
    await advance;
  });

  testWidgets('sin truca tu la IA mantiene su politica previa', (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setDifficultyForTesting(4);
    gameState.prepareCompanionBotTrucaTuScenarioForTesting(favorable: false);
    gameState.setBotBetRollForTesting(0.0);

    final advance = gameState.advanceBotsForTesting();
    await tester.pump();
    gameState.sendComeToMeForTesting();
    await tester.pump(postOrderVisualDelay);

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(snapshot['pendingTrucoValue'], isNull);
    expect(gameState.gameController.playedCards, isNotEmpty);
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('el ojo del modal de truco permite volver a ver las cartas',
      (tester) async {
    await showIncomingTrucoResponseOverlay(tester);

    await tester.pump(incomingBetCardPreviewDuration);
    await tester.pump(incomingBetCardPreviewFadeDuration);
    expect(trucoResponsePanelOpacity(tester), 1);

    final gesture = await tester.startGesture(
      tester.getCenter(
          find.byKey(const ValueKey('truco-response-card-peek-button'))),
    );
    await tester.pump(const Duration(milliseconds: 120));

    expect(trucoResponsePanelOpacity(tester), 0.16);

    await gesture.up();
    await tester.pump();
    await tester.pump(incomingBetCardPreviewFadeDuration);

    expect(trucoResponsePanelOpacity(tester), 1);
  });

  testWidgets('soltar el ojo cierra la visualizacion de cartas de truco',
      (tester) async {
    await showIncomingTrucoResponseOverlay(tester);

    await tester.pump(incomingBetCardPreviewDuration);
    await tester.pump(incomingBetCardPreviewFadeDuration);

    final gesture = await tester.startGesture(
      tester.getCenter(
          find.byKey(const ValueKey('truco-response-card-peek-button'))),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(trucoResponsePanelOpacity(tester), 0.16);

    await gesture.up();
    await tester.pump();
    await tester.pump(incomingBetCardPreviewFadeDuration);

    expect(trucoResponsePanelOpacity(tester), 1);
  });

  testWidgets('responder truco no deja cambios tardios por timers',
      (tester) async {
    for (final action in ['ACEPTAR', 'RECHAZAR', 'SUBIR A 6']) {
      await showIncomingTrucoResponseOverlay(tester);

      await tester.tap(find.text(action));
      await tester.pump();
      expect(find.text('Te cantan 3'), findsNothing);

      await tester.pump(incomingBetCardPreviewDuration);
      await tester.pump(incomingBetCardPreviewFadeDuration);

      expect(find.text('Te cantan 3'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('destruir el widget durante el preview de truco cancela el timer',
      (tester) async {
    await showIncomingTrucoResponseOverlay(tester);
    expect(trucoResponsePanelOpacity(tester), 0.16);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(incomingBetCardPreviewDuration);
    await tester.pump(incomingBetCardPreviewFadeDuration);

    expect(tester.takeException(), isNull);
  });

  testWidgets('la UI muestra Ahorrisi como 30 tras Quince', (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareIncomingTrucoResponseForTesting(
      value: 30,
      currentAcceptedValue: 15,
    );
    await tester.pumpAndSettle();

    expect(find.text('Te cantan 30'), findsOneWidget);
    expect(find.text('No hay subida legal disponible'), findsOneWidget);
    expect(find.text('SUBIR A 18'), findsNothing);
  });

  testWidgets('opciones permite cambiar idioma', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();

    expect(find.text('Idioma'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('PLAY'), findsOneWidget);
    expect(find.text('MULTIPLAYER'), findsOneWidget);
    expect(find.text('OPTIONS'), findsOneWidget);
  });

  testWidgets('menu principal abre la seccion acerca de desde portada',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.ensureVisible(find.text('ACERCA DE'));
    await tester.tap(find.text('ACERCA DE'));
    await tester.pumpAndSettle();

    expect(find.text('Zapiti App'), findsOneWidget);
    expect(find.textContaining('Versión'), findsOneWidget);
    expect(find.text('Juan Francisco Gutiérrez Vázquez'), findsWidgets);
    expect(find.text('Miguel Mateos Borrego'), findsOneWidget);
    expect(find.text('Tabares'), findsOneWidget);
    expect(find.text('Saúl Lázaro'), findsOneWidget);
    expect(find.text('Agradecimientos especiales a la Peña el Trompazo.'),
        findsOneWidget);
    expect(find.text('VOLVER'), findsOneWidget);

    await tester.tap(find.text('VOLVER'));
    await tester.pumpAndSettle();

    expect(find.text('JUGAR'), findsOneWidget);
    expect(find.text('ACERCA DE'), findsOneWidget);
  });

  testWidgets('menu principal muestra login multijugador', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pump();

    await tester.tap(find.text('MULTIJUGADOR'));
    await tester.pumpAndSettle();

    expect(find.text('MULTIJUGADOR'), findsOneWidget);
    expect(find.byKey(const ValueKey('multiplayer-login')), findsOneWidget);
    expect(find.text('Usuario'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
    expect(find.text('ENTRAR'), findsOneWidget);
    expect(find.text('CREAR USUARIO'), findsOneWidget);
  });

  testWidgets('crear usuario exige nombre de jugador sin valor por defecto',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pump();

    await tester.tap(find.text('MULTIJUGADOR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CREAR USUARIO'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('multiplayer-create-account')),
        findsOneWidget);
    expect(find.widgetWithText(TextField, 'Nombre de jugador'), findsOneWidget);
    expect(find.text('Jugador'), findsNothing);
    expect(find.text('Escribe tu nombre para continuar.'), findsOneWidget);
  });

  testWidgets('multijugador usa textos traducidos al cambiar idioma',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('MULTIPLAYER'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('User'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });

  testWidgets('menu principal bloquea multijugador si requiere actualizar',
      (tester) async {
    GameScreen.versionCheckService = AppVersionCheckService(
      manifestUri: Uri.parse('https://example.test/version.json'),
      installedVersionProvider: () async => '0.1.0',
      fetchManifest: (_) async => '''
{
  "latestVersion": "0.2.0",
  "minimumMultiplayerVersion": "0.2.0",
  "message": "Actualiza Zapiti para jugar online."
}
''',
    );
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pump();

    expect(find.text('MULTIJUGADOR'), findsOneWidget);
    expect(find.text('Actualiza Zapiti para jugar online.'), findsNothing);

    await tester.tap(find.text('MULTIJUGADOR'));
    await tester.pumpAndSettle();

    expect(find.text('MULTIJUGADOR'), findsOneWidget);
    expect(find.text('Multijugador no disponible'), findsOneWidget);
    expect(find.text('Actualiza Zapiti para jugar online.'), findsOneWidget);
    expect(find.byKey(const ValueKey('multiplayer-login')), findsNothing);
  });

  testWidgets('multijugador muestra espera mientras comprueba version',
      (tester) async {
    final completer = Completer<String>();
    GameScreen.versionCheckService = AppVersionCheckService(
      manifestUri: Uri.parse('https://example.test/version.json'),
      installedVersionProvider: () async => '0.1.0',
      fetchManifest: (_) => completer.future,
    );
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pump();

    await tester.tap(find.text('MULTIJUGADOR'));
    await tester.pump();

    expect(find.text('MULTIJUGADOR'), findsOneWidget);
    expect(find.text('Comprobando multijugador'), findsOneWidget);
    expect(
      find.textContaining('El servicio puede tardar unos segundos'),
      findsOneWidget,
    );

    completer.complete('''
{
  "latestVersion": "0.1.0",
  "minimumMultiplayerVersion": "0.1.0"
}
''');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('multiplayer-login')), findsOneWidget);
  });

  testWidgets('multijugador no recupera el usuario al reabrir', (tester) async {
    SharedPreferences.setMockInitialValues({
      'multiplayer_username': 'juan',
    });
    await tester.pumpWidget(const ZapitiApp());
    await tester.pump();

    await tester.tap(find.text('MULTIJUGADOR'));
    await tester.pumpAndSettle();

    expect(find.text('juan'), findsNothing);
    expect(find.byKey(const ValueKey('multiplayer-login')), findsOneWidget);
  });

  testWidgets('multijugador no desborda en movil horizontal', (tester) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pump();

    await tester.tap(find.text('MULTIJUGADOR'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('multiplayer-login')), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu principal guarda la opcion de audio', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Audio'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('audio_enabled'), isFalse);
  });

  testWidgets('la musica se para al bloquear o minimizar la app',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final musicCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(musicChannel, (call) async {
      musicCalls.add(call.method);
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(musicChannel, null);
    });

    await tester.pumpWidget(const ZapitiApp());
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(musicCalls, contains('stop'));
  });

  testWidgets('menu principal guarda el volumen de audio', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();

    final slider = find.byType(Slider);
    expect(slider, findsOneWidget);
    await tester.drag(slider, const Offset(-120, 0));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('audio_volume'), isNotNull);
    expect(prefs.getDouble('audio_volume')!, lessThan(0.65));
  });

  testWidgets('menu principal guarda confirmacion y velocidad', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();

    expect(find.text('Mostrar ayuda'), findsNothing);
    await tester.tap(find.text('Confirmar jugada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rápida'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('confirm_card_play'), isTrue);
    expect(prefs.getString('bot_speed'), 'fast');
  });

  testWidgets('muestra selector de dificultad antes de jugar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();

    final startButton = find.text('EMPEZAR PARTIDA');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pumpAndSettle();

    expect(find.text('Elige dificultad'), findsOneWidget);
    expect(find.text('Nivel 3/5'), findsOneWidget);
    expect(
      find.text('IA equilibrada para partidas normales.'),
      findsOneWidget,
    );
    expect(
      find.text('Usa truco y subidas con riesgo razonable.'),
      findsOneWidget,
    );
    expect(find.text('Muy fácil'), findsOneWidget);
    expect(find.text('Experto'), findsOneWidget);
    expect(find.text('Bots distraídos, errores claros y trucos precipitados.'),
        findsNothing);
    expect(find.text('Juegan aceptable, pero se precipitan.'), findsNothing);
  });

  testWidgets('permite volver atras en el flujo de un jugador', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();

    expect(find.text('Elige tu personaje'), findsOneWidget);

    final backButton = find.text('VOLVER');
    await tester.ensureVisible(backButton);
    await tester.tap(backButton);
    await tester.pumpAndSettle();

    expect(find.text('JUGAR'), findsOneWidget);

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EMPEZAR PARTIDA'));
    await tester.pumpAndSettle();

    expect(find.text('Elige dificultad'), findsOneWidget);

    final difficultyBackButton = find.text('VOLVER');
    await tester.ensureVisible(difficultyBackButton);
    await tester.tap(difficultyBackButton);
    await tester.pumpAndSettle();

    expect(find.text('Elige tu personaje'), findsOneWidget);
  });

  testWidgets('setup no desborda en movil pequeno vertical', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();
    expect(find.text('Elige tu personaje'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('EMPEZAR PARTIDA'));
    await tester.pumpAndSettle();
    expect(find.text('Elige dificultad'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('setup no desborda en movil horizontal', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();
    expect(find.text('Elige tu personaje'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('EMPEZAR PARTIDA'));
    await tester.pumpAndSettle();
    expect(find.text('Elige dificultad'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recuerda el personaje guardado y entra a la mesa',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'selected_human_character_id': 'p2',
      'selected_difficulty': 4,
    });

    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('JUGAR'));
    await tester.pumpAndSettle();

    final startButton = find.text('EMPEZAR PARTIDA');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pumpAndSettle();

    expect(find.text('Elige dificultad'), findsOneWidget);
    final playButton = find.text('JUGAR');
    await tester.ensureVisible(playButton);
    await tester.tap(playButton);
    await tester.pumpAndSettle();

    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
  });

  testWidgets('muestra la mesa inicial de Zapiti', (tester) async {
    await startGame(tester);

    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
    expect(find.text('Yo'), findsOneWidget);
    expect(find.text('Compañero'), findsOneWidget);
    expect(find.text('Jugador rival 1'), findsOneWidget);
    expect(find.text('Jugador rival 2'), findsOneWidget);
    expect(find.text('Eq1'), findsOneWidget);
    expect(find.text('Eq2'), findsOneWidget);
    expect(find.text('Rondas'), findsOneWidget);
    expect(find.text('0 - 0'), findsOneWidget);
    expect(find.text('Señas'), findsNothing);
    expect(find.text('PEDIR SEÑA'), findsOneWidget);
    expect(find.text('DEV'), findsNothing);
    expect(find.text('Manos prefijadas'), findsNothing);
  });

  testWidgets('ayuda de señas muestra orden de cartas y señales',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    await tester.tap(find.text('AYUDA SEÑAS'));
    await tester.pumpAndSettle();

    expect(find.text('Orden y señas'), findsOneWidget);
    expect(find.text('4 de Bastos'), findsOneWidget);
    expect(find.text('7 de Copas'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('As de Espadas'),
      80,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('As de Espadas'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Mala'),
      80,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Mala'), findsOneWidget);
    expect(find.text('Orden Numérico de Valor'), findsNothing);

    await tester.tap(find.text('CERRAR'));
    await tester.pumpAndSettle();

    expect(find.text('Orden y señas'), findsNothing);
  });

  testWidgets('ayuda de señas se traduce al cambiar idioma', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('PLAY'), findsOneWidget);
    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();

    expect(find.text('Choose your character'), findsOneWidget);
    final startButton = find.text('START MATCH');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pumpAndSettle();

    expect(find.text('Choose difficulty'), findsOneWidget);
    final playButton = find.text('PLAY');
    await tester.ensureVisible(playButton);
    await tester.tap(playButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('SIGNALS HELP'));
    await tester.pumpAndSettle();

    expect(find.text('Order and signals'), findsOneWidget);
    expect(find.text('4 of Clubs'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Ace of Swords'),
      80,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Ace of Swords'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Bad hand'),
      80,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Bad hand'), findsOneWidget);
  });

  testWidgets('la mesa no desborda en movil vertical', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
  });

  testWidgets('la mesa no desborda en movil pequeno', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
  });

  testWidgets('la mesa no desborda en movil grande', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
  });
  testWidgets('la mesa no desborda en movil 412x915', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
  });

  testWidgets('la mesa no desborda en tablet pequena vertical', (tester) async {
    tester.view.physicalSize = const Size(600, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
  });

  testWidgets('la mesa no desborda en movil horizontal', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
  });

  for (final size in <Size>[
    const Size(800, 360),
    const Size(854, 393),
    const Size(896, 414),
    const Size(932, 430),
    const Size(960, 432),
    const Size(1080, 480),
    const Size(1280, 600),
  ]) {
    testWidgets('la mesa no desborda en landscape ${size.width}x${size.height}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await startGame(tester);

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Ronda 1/3'), findsOneWidget);
      expect(find.text('Rondas'), findsOneWidget);
      expect(find.text('CANTAR TRUCO'), findsOneWidget);
    });
  }

  testWidgets('pedir señal muestra respuesta en landscape', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    await tester.tap(find.text('PEDIR SEÑA'));
    await tester.pump();

    expect(find.text('Compa mira...'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('si no es el turno humano aparecen ven a mi y mata',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.turnIndex = 1;
    });
    await tester.pump();

    expect(find.textContaining('VEN A'), findsOneWidget);
    expect(find.text('MATA'), findsOneWidget);
    expect(find.textContaining('TRUCA'), findsOneWidget);
    expect(find.text('VOY A TI'), findsNothing);
  });

  testWidgets('la UI refleja la legalidad de truco del dominio en 27 28 y 29',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;

    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 27;
    });
    await tester.pump();
    expect(gameState.canHumanCallTrucoForTesting, isTrue);

    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 28;
    });
    await tester.pump();
    expect(gameState.canHumanCallTrucoForTesting, isTrue);

    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 29;
    });
    await tester.pump();
    expect(gameState.canHumanCallTrucoForTesting, isFalse);
  });

  testWidgets('permite cantar Truco contra el rival tras jugar al Ver',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 24;
      gameState.gameController.score[TeamRules.teamTwo] = 29;
      gameState.gameController.startNewHand();
      gameState.gameController.turnIndex = 0;
      gameState.gameController.chooseAlVerDecision(
        teamId: TeamRules.teamTwo,
        play: true,
      );
      gameState.gameController.turnIndex = 0;
    });
    await tester.pump();

    expect(gameState.canHumanCallTrucoForTesting, isTrue);
    gameState.callGuidedTutorialTrucoForTesting();
    expect(gameState.gameController.pendingTrucoValue, 3);
  });

  testWidgets('ven a mi hace que el bot conserve el Zapiti en segunda baza',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareComeToMeScenarioForTesting();
    await tester.pump();

    final chosenCard = gameState.chooseCurrentBotCardForTesting();
    expect(chosenCard, const SpanishCard(value: 5, suit: Suit.espadas));
    expect(gameState.offlineRuntimeSnapshotForTesting()['pendingOrders'], 0);
  });

  testWidgets('VOY A TI gana la mesa exacta de tres cincos con carta minima',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareVoyATiThreeFivesScenarioForTesting();

    expect(
      gameState.chooseCurrentBotCardForTesting(),
      const SpanishCard(value: 6, suit: Suit.copas),
    );
    expect(gameState.offlineRuntimeSnapshotForTesting()['pendingOrders'], 0);
  });

  testWidgets('VOY A TI juega la mejor ganadora cuando ninguna queda a salvo',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    final game = gameState.gameController as ZapitiGameController;
    const humanCard = SpanishCard(value: 5, suit: Suit.oros);
    const rivalCard = SpanishCard(value: 12, suit: Suit.oros);
    const strongerCard = SpanishCard(value: 2, suit: Suit.copas);
    gameState.setState(() {
      game.startNewHand(fixedHands: const {
        'p1': [humanCard],
        'p2': [rivalCard],
        'p3': [
          SpanishCard(value: 5, suit: Suit.copas),
          SpanishCard(value: 1, suit: Suit.copas),
          strongerCard,
        ],
        'p4': [SpanishCard(value: 4, suit: Suit.bastos)],
      });
      game.leadIndex = 0;
      game.turnIndex = 0;
    });
    await tester.pump();
    await tester.tap(find.text('¡VOY A TI!'));
    await tester.pump();
    expect(gameState.offlineRuntimeSnapshotForTesting()['pendingOrders'], 1);

    game.playCard(game.players[0], humanCard);
    game.playCard(game.players[1], rivalCard);

    expect(gameState.chooseCurrentBotCardForTesting(), strongerCard);
    expect(gameState.offlineRuntimeSnapshotForTesting()['pendingOrders'], 0);
  });

  testWidgets('el bot que pide VOY A TI al humano guarda su carta ganadora',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    final game = gameState.gameController as ZapitiGameController;
    const rivalLead = SpanishCard(value: 1, suit: Suit.copas);
    const zapiti = SpanishCard(value: 4, suit: Suit.bastos);
    const lowCard = SpanishCard(value: 12, suit: Suit.oros);
    game.startNewHand(fixedHands: const {
      'p1': [
        SpanishCard(value: 2, suit: Suit.copas),
        SpanishCard(value: 11, suit: Suit.espadas),
      ],
      'p2': [rivalLead],
      'p3': [lowCard, zapiti],
      'p4': [
        SpanishCard(value: 12, suit: Suit.copas),
        SpanishCard(value: 10, suit: Suit.espadas),
      ],
    });
    game.leadIndex = 1;
    game.turnIndex = 2;
    game.hands['p2']!.remove(rivalLead);
    game.playedCards.add(PlayedCard(player: game.players[1], card: rivalLead));
    gameState.setBotBetRollForTesting(1.0);

    final advance = gameState.advanceBotsForTesting(voyATiRoll: 0.0);
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;

    final companionPlay =
        game.playedCards.singleWhere((play) => play.player.id == 'p3');
    expect(companionPlay.card, lowCard);
    expect(game.hands['p3'], [zapiti]);
    expect(gameState.offlineRuntimeSnapshotForTesting()['pendingOrders'], 1);
  });

  testWidgets('sin ven a mi el bot sale bajo para dar vision', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareComeToMeScenarioForTesting(issueOrder: false);
    await tester.pump();

    final chosenCard = gameState.chooseCurrentBotCardForTesting();
    expect(chosenCard, const SpanishCard(value: 5, suit: Suit.espadas));
  });

  testWidgets('ven a mi manda tirar bajo en easy normal y hard',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    for (final difficulty in [1, 3, 4]) {
      gameState.setDifficultyForTesting(difficulty);
      gameState.prepareComeToMeScenarioForTesting();
      await tester.pump();

      final chosenCard = gameState.chooseCurrentBotCardForTesting();
      expect(
        chosenCard,
        const SpanishCard(value: 5, suit: Suit.espadas),
        reason: 'difficulty=$difficulty',
      );
    }
  });

  testWidgets('ventana funcional registra ven a mi antes de elegir carta',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareCompanionBotOrderWindowScenarioForTesting();

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      gameState
          .offlineRuntimeSnapshotForTesting()['companionOrderWindowPlayerId'],
      'p3',
    );
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      0,
    );

    gameState.sendComeToMeForTesting();
    await tester.pump(postOrderVisualDelay - oneMillisecond);

    expect(gameState.gameController.playedCards, isEmpty);
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['pendingOrders'],
      1,
    );
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      0,
    );

    await tester.pump(oneMillisecond);

    expect(
      gameState.gameController.playedCards.first.card,
      const SpanishCard(value: 5, suit: Suit.espadas),
    );
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('al salir de mano el bot espera una orden del humano',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareCompanionBotOrderWindowScenarioForTesting();

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(beforeCompanionOrderWindow);

    expect(gameState.gameController.playedCards, isEmpty);
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      0,
    );

    gameState.sendComeToMeForTesting();
    await tester.pump(postOrderVisualDelay);

    expect(gameState.gameController.playedCards, isNotEmpty);
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      1,
    );
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('la mano del companero expira y juega sin interaccion',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareCompanionBotOrderWindowScenarioForTesting();
    gameState.setBotBetRollForTesting(1.0);

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(companionOrderWindow);

    expect(gameState.gameController.playedCards, hasLength(1));
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      1,
    );
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('reserva el Zapiti y no truca sobre el dos del compañero',
      (tester) async {
    await startGame(tester);
    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    final game = gameState.gameController as ZapitiGameController;
    const two = SpanishCard(value: 2, suit: Suit.oros);
    const knight = SpanishCard(value: 11, suit: Suit.espadas);
    const lowCard = SpanishCard(value: 12, suit: Suit.copas);
    const zapiti = SpanishCard(value: 4, suit: Suit.bastos);
    game.startNewHand(fixedHands: const {
      'p1': [
        two,
        SpanishCard(value: 5, suit: Suit.oros),
        SpanishCard(value: 4, suit: Suit.oros),
      ],
      'p2': [
        knight,
        SpanishCard(value: 6, suit: Suit.espadas),
        SpanishCard(value: 5, suit: Suit.espadas),
      ],
      'p3': [zapiti, lowCard, SpanishCard(value: 1, suit: Suit.copas)],
      'p4': [
        SpanishCard(value: 6, suit: Suit.bastos),
        SpanishCard(value: 5, suit: Suit.bastos),
        SpanishCard(value: 4, suit: Suit.copas),
      ],
    });
    game.leadIndex = 0;
    game.turnIndex = 2;
    game.hands['p1']!.remove(two);
    game.hands['p2']!.remove(knight);
    game.playedCards.addAll([
      PlayedCard(player: game.players[0], card: two),
      PlayedCard(player: game.players[1], card: knight),
    ]);

    final advance = gameState.advanceBotsForTesting();
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;

    expect(game.handValue, 1);
    expect(game.hands['p3'], contains(zapiti));
    expect(game.hands['p3'], isNot(contains(lowCard)));
  });

  testWidgets('no abre ventana funcional para un bot rival', (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareRivalBotTurnScenarioForTesting();
    gameState.setBotBetRollForTesting(1.0);

    expect(gameState.shouldOpenCompanionOrderWindowForTesting(), isFalse);
    final advance = gameState.advanceBotsForTesting();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      gameState
          .offlineRuntimeSnapshotForTesting()['companionOrderWindowPlayerId'],
      isNull,
    );
    await pumpTimersInSlices(tester, rivalBotUnaffectedProbe);
    expect(gameState.gameController.playedCards, hasLength(1));
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      1,
    );
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('orden y cierre de ventana no producen doble jugada',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareCompanionBotOrderWindowScenarioForTesting();

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(companionOrderWindow - oneMillisecond);
    gameState.sendComeToMeForTesting();
    await tester.pump(postOrderVisualDelay);

    expect(gameState.gameController.playedCards, hasLength(1));
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      1,
    );
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets(
      'TESTER-D SIGNAL-TIMING-003/007 seña y orden tardía antes de una jugada',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareCompanionBotOrderWindowScenarioForTesting(
      companionPlaysBeforeHuman: true,
    );

    final advance = gameState.advanceBotsForTesting();
    await tester.pump(const Duration(milliseconds: 100));
    expect(gameState.gameController.playedCards, isEmpty);
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      0,
    );

    final signalRequest = gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump(beforeCompanionSignalResponse);
    expect(gameState.companionPrivateSignalStatusForTesting, 'Compa mira...');
    expect(gameState.gameController.playedCards, isEmpty);
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      0,
    );
    await tester.pump(oneMillisecond);
    await signalRequest;
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['activeSignals'],
      greaterThan(0),
    );
    expect(gameState.gameController.playedCards, isEmpty);
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      0,
    );

    await tester.pump(const Duration(milliseconds: 2099));
    expect(gameState.gameController.playedCards, isEmpty);
    gameState.sendComeToMeForTesting();
    await tester.pump(postOrderVisualDelay);

    expect(gameState.gameController.playedCards, hasLength(1));
    expect(
      gameState.gameController.playedCards.single.card,
      const SpanishCard(value: 5, suit: Suit.espadas),
    );
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['botCardSelections'],
      1,
    );
    await pumpTimersInSlices(tester, finishAutoBotFlow);
    await advance;
  });

  testWidgets('ventana funcional opera en primera segunda y tercera baza',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    for (final completedTricks in [0, 1, 2]) {
      gameState.prepareCompanionBotOrderWindowScenarioForTesting(
        completedTricks: completedTricks,
      );
      gameState.setBotBetRollForTesting(1.0);
      final advance = gameState.advanceBotsForTesting();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        gameState
            .offlineRuntimeSnapshotForTesting()['companionOrderWindowPlayerId'],
        'p3',
        reason: 'completedTricks=$completedTricks',
      );
      gameState.sendComeToMeForTesting();
      await tester.pump(postOrderVisualDelay);
      expect(
        gameState.gameController.playedCards.first.card,
        const SpanishCard(value: 5, suit: Suit.espadas),
        reason: 'completedTricks=$completedTricks',
      );
      await pumpTimersInSlices(tester, finishAutoBotFlow);
      await advance;
    }
  });

  testWidgets('ventana funcional existe en easy normal y hard', (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    for (final difficulty in [1, 3, 4]) {
      gameState.setDifficultyForTesting(difficulty);
      gameState.prepareCompanionBotOrderWindowScenarioForTesting(
        companionPlaysBeforeHuman: true,
      );
      final advance = gameState.advanceBotsForTesting();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        gameState
            .offlineRuntimeSnapshotForTesting()['companionOrderWindowPlayerId'],
        'p3',
        reason: 'difficulty=$difficulty',
      );
      gameState.sendComeToMeForTesting();
      await tester.pump(postOrderVisualDelay);
      expect(
        gameState.gameController.playedCards.first.card,
        const SpanishCard(value: 5, suit: Suit.espadas),
        reason: 'difficulty=$difficulty',
      );
      await pumpTimersInSlices(tester, finishAutoBotFlow);
      await advance;
    }
  });

  testWidgets('pasar mano no aparece si la regla esta desactivada',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    expect(find.text('PASAR MANO'), findsNothing);
  });

  testWidgets('pasar mano aparece si la regla esta activada y sale el humano',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.allowPassHand = true;
    });
    await tester.pump();

    expect(find.text('PASAR MANO'), findsOneWidget);
    expect(find.text('CANTAR TRUCO'), findsOneWidget);
  });

  testWidgets('pasar mano no aparece si no sale el humano', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.allowPassHand = true;
      gameState.gameController.turnIndex = 1;
    });
    await tester.pump();

    expect(find.text('PASAR MANO'), findsNothing);
  });

  testWidgets('opciones desde la mesa no muestra ayuda', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();

    expect(find.text('OPCIONES'), findsWidgets);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Mostrar ayuda'), findsNothing);
    expect(find.text('Permitir pasar mano'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('volver desde la mesa regresa al menu principal', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await startGame(tester);

    await tester.tap(find.text('VOLVER'));
    await tester.pumpAndSettle();

    expect(find.text('Salir de la partida'), findsOneWidget);
    expect(find.text('CANCELAR'), findsOneWidget);
    await tester.tap(find.text('CANCELAR'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
    expect(find.text('Salir de la partida'), findsNothing);

    await tester.tap(find.text('VOLVER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SALIR').last);
    await tester.pumpAndSettle();

    expect(find.text('TUTORIAL'), findsOneWidget);
    expect(find.text('OPCIONES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dialogo de salir de partida usa el idioma seleccionado',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZapitiApp());

    await tester.tap(find.text('OPCIONES'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('START MATCH'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('BACK'));
    await tester.pumpAndSettle();

    expect(find.text('Leave match'), findsOneWidget);
    expect(find.text('Salir de la partida'), findsNothing);
    expect(find.text('CANCEL'), findsOneWidget);
    expect(find.text('EXIT'), findsWidgets);
  });

  testWidgets('muestra la decision al ver para el equipo humano',
      (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.gameController.score[TeamRules.teamOne] = 29;
    gameState.gameController.startNewHand();
    gameState.gameController.leadIndex = 0;
    gameState.gameController.turnIndex = 0;

    gameState.showAlVerDecisionDialogForTesting();
    await tester.pumpAndSettle();

    expect(find.text('Estás al ver'), findsOneWidget);
    expect(
      find.text(
        'Tu equipo tiene 29 chinos. Puedes jugar la mano por 2 chinos o irte a casa. Si te vas a casa, el equipo rival suma 2 chinos.',
      ),
      findsOneWidget,
    );
    expect(find.text('JUGAR'), findsWidgets);
    expect(find.text('IRSE A CASA'), findsOneWidget);
    expect(find.text('PEDIR SEÑA'), findsWidgets);

    await tester.tap(find.text('JUGAR').last);
    await tester.pumpAndSettle();

    expect(find.text('Estás al ver'), findsNothing);
    expect(gameState.gameController.alVerState, AlVerState.playing);
  });

  testWidgets('irse a casa concede 2 chinos al rival', (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.gameController.score[TeamRules.teamOne] = 29;
    gameState.gameController.startNewHand();
    gameState.gameController.leadIndex = 0;
    gameState.gameController.turnIndex = 0;

    gameState.showAlVerDecisionDialogForTesting();
    await tester.pumpAndSettle();

    await tester.tap(find.text('IRSE A CASA'));
    await tester.pumpAndSettle();

    expect(find.text('Estás al ver'), findsNothing);
    expect(gameState.gameController.alVerState, AlVerState.conceded);
    expect(gameState.gameController.score[TeamRules.teamTwo], 2);
    expect(gameState.gameController.handFinished, isTrue);
  });

  testWidgets('29-28 no muestra decision de irse a casa', (tester) async {
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.gameController.score[TeamRules.teamOne] = 29;
    gameState.gameController.score[TeamRules.teamTwo] = 28;
    gameState.gameController.startNewHand();

    gameState.showAlVerDecisionDialogForTesting();
    await tester.pumpAndSettle();

    expect(gameState.gameController.alVerState, AlVerState.playing);
    expect(find.text('Estás al ver'), findsNothing);
    expect(find.text('IRSE A CASA'), findsNothing);
    expect(
        gameState.gameController.legalBetActionsForPlayer(
          ZapitiPlayers.human,
        ),
        isEmpty);
  });

  testWidgets('la IA resuelve al ver sin mostrar dialogo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.gameController.score[TeamRules.teamTwo] = 29;
    gameState.gameController.startNewHand(fixedHands: _aiBadAlVerHands());
    gameState.gameController.leadIndex = 0;
    gameState.gameController.turnIndex = 0;
    expect(gameState.gameController.alVerState, AlVerState.awaitingDecision);
    expect(gameState.gameController.alVerTeamId, TeamRules.teamTwo);
    await gameState.resolveAlVerDecisionForTesting();
    await tester.pumpAndSettle();

    expect(find.text('Estás al ver'), findsNothing);
    expect(gameState.gameController.alVerState, AlVerState.conceded);
    expect(gameState.gameController.score[TeamRules.teamOne], 2);
    expect(gameState.gameController.handFinished, isTrue);

    await tester.pumpAndSettle();

    expect(gameState.gameController.score[TeamRules.teamOne], 2);
  });

  testWidgets('la IA fuerte juega al ver y continua la mano', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.gameController.score[TeamRules.teamTwo] = 29;
    gameState.gameController.startNewHand(fixedHands: _aiStrongAlVerHands());
    gameState.gameController.leadIndex = 0;
    gameState.gameController.turnIndex = 0;
    expect(gameState.gameController.alVerState, AlVerState.awaitingDecision);
    expect(gameState.gameController.alVerTeamId, TeamRules.teamTwo);
    await gameState.resolveAlVerDecisionForTesting();
    await tester.pumpAndSettle();

    expect(find.text('Estás al ver'), findsNothing);
    expect(gameState.gameController.alVerState, AlVerState.playing);
    expect(gameState.gameController.handFinished, isFalse);
  });

  testWidgets(
      'snapshot invalido con ambos equipos al ver no deja overlay ni bloqueo',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.gameController.score[TeamRules.teamOne] = 29;
    gameState.gameController.score[TeamRules.teamTwo] = 29;
    gameState.gameController.startNewHand(
      fixedHands: _teamOneWinsTwoRoundsHands(),
    );
    gameState.syncAlVerFromMatchForTesting({
      'alVerTeamIds': [TeamRules.teamOne, TeamRules.teamTwo],
      'alVerState': 'awaitingDecision',
    });
    await tester.pumpAndSettle();

    expect(find.text('EstÃ¡s al ver'), findsNothing);
    expect(gameState.gameController.alVerState, AlVerState.playing);
    expect(gameState.gameController.alVerTeamId, isNull);
    expect(
      gameState.gameController.legalActions
          .legalCardsFor(gameState.gameController.currentPlayer),
      isNotEmpty,
    );
  });

  testWidgets('muestra modal de final de partida con resultado',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 30;
      gameState.gameController.score[TeamRules.teamTwo] = 24;
      gameState.gameController.winningTeamId = TeamRules.teamOne;
      gameState.gameController.handFinished = true;
    });
    await tester.pumpAndSettle();

    expect(find.text('Ganó el Equipo 1'), findsOneWidget);
    expect(find.textContaining('Yo y'), findsOneWidget);
    expect(find.text('Puntuación final: 30 - 24'), findsOneWidget);
    expect(find.text('OTRA PARTIDA'), findsWidgets);
    expect(find.text('SALIR'), findsWidgets);

    await tester.tap(find.text('OTRA PARTIDA').last);
    await tester.pumpAndSettle();

    expect(find.text('Ganó el Equipo 1'), findsNothing);
    expect(gameState.gameController.winningTeamId, isNull);
    expect(gameState.gameController.score[TeamRules.teamOne], 0);
    expect(gameState.gameController.score[TeamRules.teamTwo], 0);
  });

  testWidgets(
      'SIGNAL-TIMING-001/002/004 respuesta natural y gesto de un segundo',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.hands['p3'] = const [
        SpanishCard(value: 7, suit: Suit.copas),
        SpanishCard(value: 5, suit: Suit.espadas),
        SpanishCard(value: 4, suit: Suit.oros),
      ];
    });
    await tester.pump();

    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    expect(gameState.companionPrivateSignalStatusForTesting, 'Compa mira...');

    await tester.pump(beforeCompanionSignalResponse);
    expect(gameState.companionPrivateSignalStatusForTesting, 'Compa mira...');
    await tester.pump(oneMillisecond);
    expect(
        gameState.companionPrivateSignalStatusForTesting, 'Compa: 7 de Copas');

    await tester.pump(const Duration(milliseconds: 999));
    expect(
        gameState.companionPrivateSignalStatusForTesting, 'Compa: 7 de Copas');

    await tester.pump(const Duration(milliseconds: 1));
    expect(gameState.companionPrivateSignalStatusForTesting, isNull);
  });

  testWidgets('SIGNAL-TIMING-005 pedidos repetidos mantienen latencia estable',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.hands['p3'] = const [
        SpanishCard(value: 7, suit: Suit.copas),
        SpanishCard(value: 5, suit: Suit.espadas),
        SpanishCard(value: 4, suit: Suit.oros),
      ];
    });
    await tester.pump();

    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    await tester.pump(companionSignalResponseDelay);
    expect(
        gameState.companionPrivateSignalStatusForTesting, 'Compa: 7 de Copas');

    await tester.pump(const Duration(seconds: 1));
    expect(gameState.companionPrivateSignalStatusForTesting, isNull);

    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    expect(gameState.companionPrivateSignalStatusForTesting, 'Compa mira...');
    await tester.pump(companionSignalResponseDelay);
    expect(
        gameState.companionPrivateSignalStatusForTesting, 'Compa: 7 de Copas');
  });

  testWidgets('SIGNAL-TIMING-005 respuestas repetidas no acumulan timers',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.hands['p3'] = const [
        SpanishCard(value: 7, suit: Suit.copas),
        SpanishCard(value: 5, suit: Suit.espadas),
        SpanishCard(value: 4, suit: Suit.oros),
      ];
    });
    await tester.pump();

    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    await tester.pump(companionSignalResponseDelay);
    final firstRequestId = gameState.companionPrivateSignalRequestIdForTesting;
    expect(firstRequestId, isNotNull);

    await tester.pump(const Duration(milliseconds: 500));

    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    await tester.pump(companionSignalResponseDelay);
    final secondRequestId = gameState.companionPrivateSignalRequestIdForTesting;

    expect(secondRequestId, isNotNull);
    expect(secondRequestId, isNot(firstRequestId));
    expect(
        gameState.companionPrivateSignalStatusForTesting, 'Compa: 7 de Copas');

    await tester.pump(const Duration(milliseconds: 999));
    expect(
        gameState.companionPrivateSignalStatusForTesting, 'Compa: 7 de Copas');

    await tester.pump(const Duration(milliseconds: 1));
    expect(gameState.companionPrivateSignalStatusForTesting, isNull);
  });

  testWidgets('pedir sena no deja timers activos al cerrar la pantalla',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.hands['p3'] = const [
        SpanishCard(value: 7, suit: Suit.copas),
        SpanishCard(value: 5, suit: Suit.espadas),
        SpanishCard(value: 4, suit: Suit.oros),
      ];
    });
    await tester.pump();

    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    await tester.pump(companionSignalResponseDelay);
    expect(
        gameState.companionPrivateSignalStatusForTesting, 'Compa: 7 de Copas');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('SIGNAL-TIMING-006 salir durante la respuesta cancela el delay',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    final signalRequest = gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    expect(gameState.companionPrivateSignalStatusForTesting, 'Compa mira...');
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['pendingBotDelays'],
      1,
    );

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox.shrink());
    await signalRequest;
    expect(
      gameState.offlineRuntimeSnapshotForTesting()['pendingBotDelays'],
      0,
    );
    expect(gameState.companionPrivateSignalStatusForTesting, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('salir desde partida finalizada vuelve al menu principal',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 30;
      gameState.gameController.score[TeamRules.teamTwo] = 24;
      gameState.gameController.winningTeamId = TeamRules.teamOne;
      gameState.gameController.handFinished = true;
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('SALIR').last);
    await tester.pumpAndSettle();

    expect(find.text('JUGAR'), findsOneWidget);
    expect(find.text('TUTORIAL'), findsOneWidget);
    expect(find.text('GanÃ³ el Equipo 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('salir deja estado limpio al iniciar una nueva partida',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.prepareComeToMeScenarioForTesting();
    gameState.prepareIncomingTrucoResponseForTesting();
    await tester.pump();
    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    await tester.pump(companionSignalResponseDelay);

    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 30;
      gameState.gameController.score[TeamRules.teamTwo] = 24;
      gameState.gameController.winningTeamId = TeamRules.teamOne;
      gameState.gameController.handFinished = true;
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('SALIR').last);
    await tester.pumpAndSettle();

    await startGame(tester);
    final restartedState = tester.state(find.byType(GameScreen)) as dynamic;
    final snapshot = restartedState.offlineRuntimeSnapshotForTesting()
        as Map<String, Object?>;

    expect(restartedState.gameController.score[TeamRules.teamOne], 0);
    expect(restartedState.gameController.score[TeamRules.teamTwo], 0);
    expect(restartedState.gameController.playedCards, isEmpty);
    expect(restartedState.gameController.roundHistory, isEmpty);
    expect(restartedState.gameController.handFinished, isFalse);
    expect(restartedState.gameController.winningTeamId, isNull);
    expect(restartedState.gameController.alVerState, AlVerState.none);
    expect(snapshot['activeSignals'], 0);
    expect(snapshot['pendingOrders'], 0);
    expect(snapshot['pendingTrucoValue'], isNull);
    expect(snapshot['companionOrderWindowPlayerId'], isNull);
    expect(snapshot['companionOrderWindowWaiting'], isFalse);
    expect(restartedState.companionPrivateSignalStatusForTesting, isNull);
    expect(restartedState.companionPrivateSignalRequestIdForTesting, isNull);
    expect(
      restartedState.gameController.legalActions
          .legalCardsFor(restartedState.gameController.currentPlayer),
      isNotEmpty,
    );
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
    expect(find.text('GanÃ³ el Equipo 1'), findsNothing);
  });

  testWidgets('salir cancela timers pendientes de la partida finalizada',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    final gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.requestGuidedTutorialSignalForTesting();
    await tester.pump();
    await tester.pump(companionSignalResponseDelay);
    expect(gameState.companionPrivateSignalStatusForTesting, isNotNull);

    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 30;
      gameState.gameController.score[TeamRules.teamTwo] = 24;
      gameState.gameController.winningTeamId = TeamRules.teamOne;
      gameState.gameController.handFinished = true;
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('SALIR').last);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));

    expect(find.text('JUGAR'), findsOneWidget);
    expect(find.text('Compa mira...'), findsNothing);
    expect(find.textContaining('Compa:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'partida terminar salir nueva partida terminar y otra partida no acumula estado',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await startGame(tester);

    var gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 30;
      gameState.gameController.score[TeamRules.teamTwo] = 24;
      gameState.gameController.winningTeamId = TeamRules.teamOne;
      gameState.gameController.handFinished = true;
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('SALIR').last);
    await tester.pumpAndSettle();

    await startGame(tester);
    gameState = tester.state(find.byType(GameScreen)) as dynamic;
    gameState.setState(() {
      gameState.gameController.score[TeamRules.teamOne] = 30;
      gameState.gameController.score[TeamRules.teamTwo] = 24;
      gameState.gameController.winningTeamId = TeamRules.teamOne;
      gameState.gameController.handFinished = true;
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('OTRA PARTIDA').last);
    await tester.pumpAndSettle();

    final snapshot =
        gameState.offlineRuntimeSnapshotForTesting() as Map<String, Object?>;
    expect(gameState.gameController.score[TeamRules.teamOne], 0);
    expect(gameState.gameController.score[TeamRules.teamTwo], 0);
    expect(gameState.gameController.winningTeamId, isNull);
    expect(gameState.gameController.handFinished, isFalse);
    expect(gameState.gameController.alVerState, AlVerState.none);
    expect(snapshot['activeSignals'], 0);
    expect(snapshot['pendingOrders'], 0);
    expect(snapshot['pendingTrucoValue'], isNull);
    expect(snapshot['companionOrderWindowWaiting'], isFalse);
    expect(find.textContaining('Ronda 1/3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Map<String, List<SpanishCard>> _aiBadAlVerHands() {
  return {
    'p1': const [
      SpanishCard(value: 3, suit: Suit.oros),
      SpanishCard(value: 5, suit: Suit.copas),
      SpanishCard(value: 6, suit: Suit.espadas),
    ],
    'p2': const [
      SpanishCard(value: 4, suit: Suit.oros),
      SpanishCard(value: 5, suit: Suit.bastos),
      SpanishCard(value: 6, suit: Suit.copas),
    ],
    'p3': const [
      SpanishCard(value: 10, suit: Suit.espadas),
      SpanishCard(value: 11, suit: Suit.oros),
      SpanishCard(value: 12, suit: Suit.copas),
    ],
    'p4': const [
      SpanishCard(value: 4, suit: Suit.copas),
      SpanishCard(value: 5, suit: Suit.oros),
      SpanishCard(value: 6, suit: Suit.bastos),
    ],
  };
}

Map<String, List<SpanishCard>> _aiStrongAlVerHands() {
  return {
    'p1': const [
      SpanishCard(value: 3, suit: Suit.oros),
      SpanishCard(value: 5, suit: Suit.copas),
      SpanishCard(value: 6, suit: Suit.espadas),
    ],
    'p2': const [
      SpanishCard(value: 4, suit: Suit.oros),
      SpanishCard(value: 5, suit: Suit.bastos),
      SpanishCard(value: 6, suit: Suit.copas),
    ],
    'p3': const [
      SpanishCard(value: 4, suit: Suit.bastos),
      SpanishCard(value: 7, suit: Suit.copas),
      SpanishCard(value: 1, suit: Suit.espadas),
    ],
    'p4': const [
      SpanishCard(value: 7, suit: Suit.oros),
      SpanishCard(value: 3, suit: Suit.bastos),
      SpanishCard(value: 12, suit: Suit.copas),
    ],
  };
}

Map<String, List<SpanishCard>> _teamOneWinsTwoRoundsHands() {
  return {
    'p1': const [
      SpanishCard(value: 4, suit: Suit.bastos),
      SpanishCard(value: 3, suit: Suit.oros),
      SpanishCard(value: 5, suit: Suit.copas),
    ],
    'p2': const [
      SpanishCard(value: 12, suit: Suit.oros),
      SpanishCard(value: 11, suit: Suit.oros),
      SpanishCard(value: 5, suit: Suit.oros),
    ],
    'p3': const [
      SpanishCard(value: 10, suit: Suit.bastos),
      SpanishCard(value: 10, suit: Suit.copas),
      SpanishCard(value: 6, suit: Suit.bastos),
    ],
    'p4': const [
      SpanishCard(value: 4, suit: Suit.espadas),
      SpanishCard(value: 5, suit: Suit.espadas),
      SpanishCard(value: 6, suit: Suit.espadas),
    ],
  };
}
