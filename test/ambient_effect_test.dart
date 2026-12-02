import 'package:between_us/app/app_controller.dart';
import 'package:between_us/data/local_settings_store.dart';
import 'package:between_us/features/anniversaries/anniversaries_screen.dart';
import 'package:between_us/features/home/home_screen.dart';
import 'package:between_us/features/settings/settings_screen.dart';
import 'package:between_us/features/timeline/timeline_screen.dart';
import 'package:between_us/shared/scenes/romantic_scene_background.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:between_us/shared/widgets/ambient_effect.dart';
import 'package:between_us/shared/widgets/dreamy_scene_backdrop.dart';
import 'package:between_us/shared/widgets/petal_drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// AMB-01 ~ AMB-09 for the four-tab ambient drift, updated for V016-E3.
///
/// Device-only items (perf, emulator install, visual taste) live in the
/// V016-E3 handoff report: a widget test can only answer the mechanics.
void main() {
  const phone = Size(393, 852);
  const smallPhone = Size(320, 568);
  const tablet = Size(800, 1280);

  const presets = <String, AmbientEffectConfig>{
    'home': AmbientPreset.home,
    'calendar': AmbientPreset.calendar,
    'notes': AmbientPreset.notes,
    'us': AmbientPreset.us,
  };

  group('AMB-01 preset contract', () {
    test('the four tabs share one palette but four distinct paint layers', () {
      final keys = presets.values.map((c) => c.overlayKey).toSet();
      expect(keys.length, 4);
      expect(AmbientPreset.home.overlayKey, 'petal-drift-overlay');
      // One shared cream-rose palette; nothing per-page may add a colour.
      expect(ambientTintPalette, petalTintPalette);
      expect(ambientTintPalette.length, 5);
      expect(ambientTintPalette, contains(const Color(0xFFE8B3BF)));
      expect(ambientTintPalette, contains(const Color(0xFFB98190)));
      expect(ambientTintPalette, contains(const Color(0xFFD8BA93)));
    });

    test('presence falls off home > us > notes > calendar', () {
      double weight(AmbientEffectConfig config) {
        final particles = buildAmbientParticles(
          config,
          viewport: phone,
        ).where((p) => p.type != AmbientParticleType.glow);
        return particles.fold<double>(
          0,
          (sum, p) => sum + p.size * p.size * p.opacity,
        );
      }

      final home = weight(AmbientPreset.home);
      final us = weight(AmbientPreset.us);
      final notes = weight(AmbientPreset.notes);
      final calendar = weight(AmbientPreset.calendar);

      expect(home, greaterThan(us));
      expect(us, greaterThan(notes));
      expect(notes, greaterThan(calendar));
    });

    test('home layers near, middle and far petals independently', () {
      const config = AmbientPreset.home;
      expect(config.nearType, AmbientParticleType.rosePetal);
      expect(config.nearCount, 6);
      expect(config.nearSizeMin, 44);
      expect(config.nearSizeMax, 64);
      expect(config.nearOpacityMin, 0.68);
      expect(config.nearOpacityMax, 0.88);
      expect(config.farType, AmbientParticleType.cherryPetal);
      expect(config.farCount, 42);
      expect(config.farSizeMin, 13);
      expect(config.farSizeMax, 19);
      expect(config.farOpacityMin, 0.36);
      expect(config.farOpacityMax, 0.54);
      expect(config.midType, AmbientParticleType.rosePetal);
      expect(config.midCount, 22);
      expect(config.accentType, isNull);

      for (final viewport in <Size>[smallPhone, phone, tablet]) {
        final particles = buildAmbientParticles(config, viewport: viewport);
        // UI 2.3.1 rework: a sky-full drift — 60 spawned petals so that
        // roughly 35–55 stay visible around the page cards on a phone.
        expect(particles.length, 70);
        final near = particles.where((p) => p.depth >= 0.8).toList();
        final mid = particles
            .where((p) => p.depth >= 0.4 && p.depth < 0.8)
            .toList();
        final far = particles.where((p) => p.depth < 0.4).toList();
        expect(near.length, 6);
        expect(mid.length, 22);
        expect(far.length, 42);
        for (final particle in mid) {
          expect(particle.size, inInclusiveRange(22, 36));
          expect(particle.opacity, inInclusiveRange(0.58, 0.74));
          expect(particle.type, AmbientParticleType.rosePetal);
          expect(particle.variant, inInclusiveRange(0, 2));
        }
        for (final particle in near) {
          expect(particle.size, inInclusiveRange(44, 64));
          expect(particle.opacity, inInclusiveRange(0.68, 0.88));
          expect(particle.variant, inInclusiveRange(0, 2));
        }
        for (final particle in far) {
          expect(particle.size, inInclusiveRange(13, 19));
          expect(particle.opacity, inInclusiveRange(0.36, 0.54));
          expect(particle.variant, inInclusiveRange(0, 1));
        }
      }
    });

    test('home petals spread across distinct silhouettes and tints', () {
      final particles = buildAmbientParticles(
        AmbientPreset.home,
        viewport: phone,
      );
      final rosePetals = particles
          .where((p) => p.type == AmbientParticleType.rosePetal)
          .toList();
      // Not every petal is a clone of one template: at least two rose
      // silhouettes (plus the mirrored variants) must coexist.
      expect(
        rosePetals.map((p) => p.variant).toSet().length,
        greaterThanOrEqualTo(2),
      );
      // Mid layer joins the rose tones instead of pale mist only.
      expect(
        rosePetals.map((p) => p.tintIndex).toSet().length,
        greaterThanOrEqualTo(2),
      );
    });

    test('home drift is visibly dense, not a barely-there shimmer', () {
      final particles = buildAmbientParticles(
        AmbientPreset.home,
        viewport: phone,
      );
      final area = phone.width * phone.height;
      final covered = particles.fold<double>(
        0,
        (sum, p) => sum + p.size * p.size * 0.785 * p.opacity,
      );
      // Rough ink budget: the V016-E2 drift covered ~0.07% of the page and
      // read as empty; V016-E3 must clear 0.2%.
      expect(covered / area, greaterThan(0.002));
    });

    test('calendar keeps four slow side petals and at most two glows', () {
      const config = AmbientPreset.calendar;
      expect(config.nearType, AmbientParticleType.cherryPetal);
      expect(config.nearCount, 2);
      expect(config.farType, AmbientParticleType.thinPetal);
      expect(config.farCount, 1);
      expect(config.sideSweep, 1.0);
      expect(config.fallSecondsMin, greaterThanOrEqualTo(30));
      expect(config.accentType, AmbientParticleType.glow);
      expect(config.accentCountMax, 2);

      for (final viewport in <Size>[smallPhone, phone, tablet]) {
        final particles = buildAmbientParticles(config, viewport: viewport);
        final petals = particles
            .where((p) => p.type != AmbientParticleType.glow)
            .toList();
        expect(petals.length, 4);
        expect(
          particles.where((p) => p.type == AmbientParticleType.glow).length,
          inInclusiveRange(1, 2),
        );
        // Side lanes only: never over the readable month grid in the middle.
        for (final petal in petals) {
          final relative = petal.lane / viewport.width;
          expect(
            relative <= 0.10 || relative >= 0.90,
            isTrue,
            reason: 'calendar petal at ${relative.toStringAsFixed(2)}',
          );
        }
      }
    });

    test('notes keeps four slivers and one paper slip in the top half', () {
      const config = AmbientPreset.notes;
      expect(config.nearType, AmbientParticleType.thinPetal);
      expect(config.nearCount, 2);
      expect(config.farCount, 1);
      expect(config.travelFraction, lessThan(1.0));
      expect(config.accentType, AmbientParticleType.paperSlip);
      expect(config.accentCountMax, 1);

      final particles = buildAmbientParticles(config, viewport: phone);
      final petals = particles
          .where((p) => p.type == AmbientParticleType.thinPetal)
          .toList();
      expect(petals.length, 4);
      expect(
        particles.where((p) => p.type == AmbientParticleType.paperSlip).length,
        1,
      );
      for (final particle in petals) {
        final lowest = ambientPosition(
          particle: particle,
          viewport: phone,
          elapsed: particle.fallSeconds * 0.999,
          travelFraction: config.travelFraction,
        ).dy;
        expect(lowest, lessThan(phone.height * 0.62));
      }
    });

    test('us layers rose petals with at most two soft hearts', () {
      const config = AmbientPreset.us;
      expect(config.nearType, AmbientParticleType.rosePetal);
      expect(config.accentType, AmbientParticleType.heart);
      expect(config.accentCountMax, 2);

      for (final viewport in <Size>[smallPhone, phone, tablet]) {
        final particles = buildAmbientParticles(config, viewport: viewport);
        final petals = particles
            .where((p) => p.type != AmbientParticleType.heart)
            .toList();
        expect(petals.length, 6);
        expect(
          particles.where((p) => p.type == AmbientParticleType.heart).length,
          inInclusiveRange(1, 2),
        );
      }
    });

    test(
      'hearts only on us, paper slips only on notes, glow only calendar',
      () {
        for (final entry in presets.entries) {
          final types = buildAmbientParticles(
            entry.value,
            viewport: phone,
          ).map((p) => p.type).toSet();
          expect(
            types.contains(AmbientParticleType.heart) && entry.key != 'us',
            isFalse,
            reason: '${entry.key} must not paint hearts',
          );
          expect(
            types.contains(AmbientParticleType.paperSlip) &&
                entry.key != 'notes',
            isFalse,
            reason: '${entry.key} must not paint paper slips',
          );
          expect(
            types.contains(AmbientParticleType.glow) && entry.key != 'calendar',
            isFalse,
            reason: '${entry.key} must not paint glow dots',
          );
        }
      },
    );

    test('every particle stays inside the cream-rose palette', () {
      for (final config in presets.values) {
        for (final particle in buildAmbientParticles(config, viewport: phone)) {
          expect(ambientTintPalette, contains(particle.color));
        }
      }
    });
  });

  group('particle generation', () {
    test('is deterministic for a seed and honours every range', () {
      for (final config in presets.values) {
        final a = buildAmbientParticles(config, viewport: phone, seed: 7);
        final b = buildAmbientParticles(config, viewport: phone, seed: 7);
        expect(a.length, b.length);
        for (var i = 0; i < a.length; i++) {
          expect(a[i].lane, b[i].lane);
          expect(a[i].size, b[i].size);
          expect(a[i].phase, b[i].phase);
        }
        for (final p in a) {
          final isAccent =
              p.type == AmbientParticleType.heart ||
              p.type == AmbientParticleType.paperSlip ||
              p.type == AmbientParticleType.glow;
          if (isAccent) {
            expect(
              p.size,
              inInclusiveRange(config.accentSizeMin, config.accentSizeMax),
            );
            expect(
              p.opacity,
              inInclusiveRange(
                config.accentOpacityMin,
                config.accentOpacityMax,
              ),
            );
            expect(
              p.fallSeconds,
              lessThanOrEqualTo(config.fallSecondsMax * 1.4),
            );
            continue;
          }
          final near = p.depth >= 0.8;
          final mid = p.depth >= 0.4 && p.depth < 0.8;
          final sizeMin = near
              ? config.nearSizeMin
              : (mid ? config.midSizeMin : config.farSizeMin);
          final sizeMax = near
              ? config.nearSizeMax
              : (mid ? config.midSizeMax : config.farSizeMax);
          final opacityMin = near
              ? config.nearOpacityMin
              : (mid ? config.midOpacityMin : config.farOpacityMin);
          final opacityMax = near
              ? config.nearOpacityMax
              : (mid ? config.midOpacityMax : config.farOpacityMax);
          expect(p.size, inInclusiveRange(sizeMin, sizeMax));
          expect(p.opacity, inInclusiveRange(opacityMin, opacityMax));
          expect(p.fallSeconds, greaterThanOrEqualTo(config.fallSecondsMin));
          expect(p.fallSeconds, lessThanOrEqualTo(config.fallSecondsMax * 1.6));
          expect(p.swayAmplitude, greaterThanOrEqualTo(0));
          expect(p.lane, greaterThan(-phone.width));
          expect(p.lane, lessThan(phone.width * 2));
        }
      }
    });

    test('near petals are larger and clearer than far ones', () {
      for (final config in presets.values) {
        final particles = buildAmbientParticles(config, viewport: phone);
        // Compare the true near and far layers. Accent glimmer sits at
        // depth 0.6 (isNear) on purpose but is not a petal layer; including
        // it in "near" would dilute the comparison the test protects.
        final near = particles.where((p) => p.depth >= 0.9).toList();
        final far = particles.where((p) => p.depth <= 0.3).toList();
        if (near.isEmpty || far.isEmpty) continue;
        double mean(
          List<AmbientParticle> list,
          double Function(AmbientParticle) f,
        ) => list.map(f).reduce((a, b) => a + b) / list.length;
        expect(
          mean(near, (p) => p.size),
          greaterThan(mean(far, (p) => p.size)),
        );
        expect(
          mean(near, (p) => p.opacity),
          greaterThan(mean(far, (p) => p.opacity)),
        );
        expect(
          mean(near, (p) => p.fallSeconds),
          lessThan(mean(far, (p) => p.fallSeconds)),
        );
      }
    });

    test('every preset opens mid-drift instead of from the top edge', () {
      for (final config in presets.values) {
        final particles = buildAmbientParticles(config, viewport: phone);
        final onScreen = particles.where((p) {
          final y = ambientPosition(
            particle: p,
            viewport: phone,
            elapsed: 0,
            travelFraction: config.travelFraction,
          ).dy;
          return y >= 0 && y <= phone.height;
        }).length;
        expect(onScreen, greaterThan(0));
      }
    });
  });

  group('motion maths', () {
    const particle = AmbientParticle(
      type: AmbientParticleType.rosePetal,
      lane: 120,
      size: 10,
      opacity: 0.4,
      fallSeconds: 12,
      swayAmplitude: 12,
      swayCycles: 1,
      spinTurns: 1,
      phase: 0,
      tintIndex: 0,
    );

    test('descends monotonically and wraps back to the top', () {
      var previous = double.negativeInfinity;
      for (var step = 0; step <= 20; step++) {
        final y = ambientPosition(
          particle: particle,
          viewport: phone,
          elapsed: particle.fallSeconds * 0.999 * step / 20,
        ).dy;
        expect(y, greaterThanOrEqualTo(previous));
        previous = y;
      }
      final nearEnd = ambientPosition(
        particle: particle,
        viewport: phone,
        elapsed: particle.fallSeconds * 0.999,
      ).dy;
      final wrapped = ambientPosition(
        particle: particle,
        viewport: phone,
        elapsed: particle.fallSeconds + 0.001,
      ).dy;
      expect(wrapped, lessThan(nearEnd));
    });

    test('a shorter travel fraction keeps particles higher', () {
      final full = ambientPosition(
        particle: particle,
        viewport: phone,
        elapsed: particle.fallSeconds * 0.9,
      ).dy;
      final half = ambientPosition(
        particle: particle,
        viewport: phone,
        elapsed: particle.fallSeconds * 0.9,
        travelFraction: 0.5,
      ).dy;
      expect(half, lessThan(full));
    });

    test('sways in a bounded arc instead of a straight line', () {
      final xs = <double>[];
      for (var step = 0; step <= 40; step++) {
        xs.add(
          ambientPosition(
            particle: particle,
            viewport: phone,
            elapsed: particle.fallSeconds * step / 40,
          ).dx,
        );
      }
      final swing =
          xs.reduce((a, b) => a > b ? a : b) -
          xs.reduce((a, b) => a < b ? a : b);
      expect(swing, greaterThan(4));
      expect(swing, lessThan(240));
    });

    test('flip stays inside the gentle 0.62..1 squash band', () {
      const flipping = AmbientParticle(
        type: AmbientParticleType.rosePetal,
        lane: 100,
        size: 12,
        opacity: 0.5,
        fallSeconds: 12,
        swayAmplitude: 10,
        swayCycles: 1,
        spinTurns: 1,
        phase: 0.2,
        tintIndex: 1,
        flipCycles: 0.8,
      );
      for (var step = 0; step <= 30; step++) {
        final flip = ambientFlip(
          particle: flipping,
          elapsed: flipping.fallSeconds * step / 30,
        );
        expect(flip, inInclusiveRange(0.62, 1.0));
      }
    });
  });

  group('AMB-09 animation gate', () {
    test('system reduced motion wins over the in-app switch', () {
      expect(
        shouldAnimateAmbient(enabled: true, reduceMotion: true, visible: true),
        isFalse,
      );
      expect(
        shouldAnimateAmbient(enabled: true, reduceMotion: false, visible: true),
        isTrue,
      );
      expect(
        shouldAnimateAmbient(
          enabled: false,
          reduceMotion: false,
          visible: true,
        ),
        isFalse,
      );
      expect(
        shouldAnimateAmbient(
          enabled: true,
          reduceMotion: false,
          visible: false,
        ),
        isFalse,
      );
    });

    testWidgets('paints nothing and holds no ticker while switched off', (
      tester,
    ) async {
      _allowMotion(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: AmbientEffectOverlay(
            config: AmbientPreset.home,
            enabled: false,
          ),
        ),
      );

      expect(find.byKey(const ValueKey('petal-drift-overlay')), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('runs exactly one ticker while visible', (tester) async {
      _allowMotion(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: AmbientEffectOverlay(config: AmbientPreset.us, enabled: true),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('ambient-us-overlay')), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 1);
    });

    testWidgets('stops on a hidden tab and restarts when it returns', (
      tester,
    ) async {
      _allowMotion(tester);
      Widget wrap(bool enabled) => MaterialApp(
        home: TickerMode(
          enabled: enabled,
          child: const AmbientEffectOverlay(
            config: AmbientPreset.home,
            enabled: true,
          ),
        ),
      );

      await tester.pumpWidget(wrap(false));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(wrap(true));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 1);
    });

    testWidgets('releases the ticker when unmounted', (tester) async {
      _allowMotion(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: AmbientEffectOverlay(
            config: AmbientPreset.calendar,
            enabled: true,
          ),
        ),
      );
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 1);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    });
  });

  group('AMB-02 gestures and semantics', () {
    testWidgets('the layer never intercepts input', (tester) async {
      _allowMotion(tester);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox.expand(),
              ),
              const Positioned.fill(
                child: AmbientEffectOverlay(
                  config: AmbientPreset.home,
                  enabled: true,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      await tester.tapAt(const Offset(200, 400));
      expect(taps, 1);
    });

    testWidgets('a carousel underneath still swipes (AMB-03 guard)', (
      tester,
    ) async {
      _allowMotion(tester);
      final controller = PageController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              PageView(
                key: const ValueKey('cover-carousel'),
                controller: controller,
                children: const [
                  Center(child: Text('第一张')),
                  Center(child: Text('第二张')),
                ],
              ),
              const Positioned.fill(
                child: AmbientEffectOverlay(
                  config: AmbientPreset.home,
                  enabled: true,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(controller.page?.round() ?? 0, 0);
      final width = tester
          .getSize(find.byKey(const ValueKey('cover-carousel')))
          .width;
      await tester.drag(
        find.byKey(const ValueKey('cover-carousel')),
        Offset(-width * 0.75, 0),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.page?.round(), 1);
    });

    testWidgets('adds no semantics of its own (AMB-07)', (tester) async {
      _allowMotion(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: Stack(
            children: [
              Text('我们'),
              Positioned.fill(
                child: AmbientEffectOverlay(
                  config: AmbientPreset.us,
                  enabled: true,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(AmbientEffectOverlay),
          matching: find.byWidgetPredicate(
            (widget) => widget is Semantics || widget is Text,
          ),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(AmbientEffectOverlay),
          matching: find.byType(IgnorePointer),
        ),
        findsOneWidget,
      );
    });
  });

  group('scene wiring (V016-E4)', () {
    testWidgets('home hosts the rose garden scene', (tester) async {
      await _pumpPage(
        tester,
        HomeScreen(
          onOpenCalendar: () {},
          onOpenPlansNotes: () {},
          onOpenUs: () {},
          onCreatePlan: () {},
          onWriteNote: () {},
        ),
      );

      final scene = tester.widget<DreamySceneBackdrop>(
        find.byType(DreamySceneBackdrop),
      );
      expect(scene.scene, DreamyScene.sunsetMeadow);
    });

    testWidgets('calendar hosts the moon lake scene', (tester) async {
      await _pumpPage(tester, const CalendarScreen());

      final scene = tester.widget<DreamySceneBackdrop>(
        find.byType(DreamySceneBackdrop),
      );
      expect(scene.scene, DreamyScene.moonLake);
    });

    testWidgets(
      'notes hosts the autumn maple scene and pauses for the editor',
      (tester) async {
        await _pumpPage(
          tester,
          const PlansNotesScreen(mode: PlansNotesMode.plan),
        );
        expect(find.byKey(const ValueKey('scene-autumnMaple')), findsOneWidget);

        final navigator = Navigator.of(
          tester.element(find.byType(PlansNotesScreen)),
        );
        await tester.tap(find.byTooltip('加一个计划'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        var scene = tester.widget<RomanticSceneBackground>(
          find.byType(RomanticSceneBackground),
        );
        expect(
          scene.animationEnabled,
          isFalse,
          reason: 'the journal editor owns the screen, so the maple pauses',
        );

        navigator.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        scene = tester.widget<RomanticSceneBackground>(
          find.byType(RomanticSceneBackground),
        );
        expect(scene.animationEnabled, isTrue);
      },
    );

    testWidgets('us hosts the milky way scene', (tester) async {
      await _pumpPage(tester, const UsScreen());

      final scene = tester.widget<RomanticSceneBackground>(
        find.byType(RomanticSceneBackground),
      );
      expect(scene.kind, SceneKind.milkyWay);
      expect(find.byKey(const ValueKey('scene-milkyWay')), findsOneWidget);
    });

    testWidgets('one switch stops the scene animation on all four tabs', (
      tester,
    ) async {
      final pages = <Widget Function()>[
        () => HomeScreen(
          onOpenCalendar: () {},
          onOpenPlansNotes: () {},
          onOpenUs: () {},
          onCreatePlan: () {},
          onWriteNote: () {},
        ),
        () => const CalendarScreen(),
        () => const PlansNotesScreen(mode: PlansNotesMode.plan),
        () => const UsScreen(),
      ];

      bool sceneMotionEnabled(WidgetTester tester) {
        final dreamy = find.byType(DreamySceneBackdrop);
        if (dreamy.evaluate().isNotEmpty) {
          return tester.widget<DreamySceneBackdrop>(dreamy).motionEnabled;
        }
        return tester
            .widget<RomanticSceneBackground>(
              find.byType(RomanticSceneBackground),
            )
            .animationEnabled;
      }

      for (final build in pages) {
        final store = MemoryLocalSettings();
        final controller = _pairedController(settings: store);
        await _pumpPage(tester, build(), controller: controller);
        expect(
          sceneMotionEnabled(tester),
          isTrue,
          reason: 'the scene animates while the switch is on',
        );

        controller.setPetalAnimationEnabled(false);
        await tester.pump();
        expect(
          sceneMotionEnabled(tester),
          isFalse,
          reason: 'the scene must freeze when the switch turns off',
        );
        expect(store.values[petalAnimationSettingKey], isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    test('AMB-08 the switch survives a restart', () async {
      final store = MemoryLocalSettings();
      final first = _pairedController(settings: store);
      first.setPetalAnimationEnabled(false);
      expect(store.values[petalAnimationSettingKey], isFalse);

      final second = _pairedController(settings: store);
      expect(second.petalAnimationEnabled, isTrue);
      await second.loadLocalSettings();
      expect(second.petalAnimationEnabled, isFalse);

      second.setPetalAnimationEnabled(true);
      final third = _pairedController(settings: store);
      await third.loadLocalSettings();
      expect(third.petalAnimationEnabled, isTrue);
    });
  });
}

void _allowMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures();
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

AppController _pairedController({LocalSettingsStore? settings}) {
  final controller = AppController(
    localSettings: settings ?? MemoryLocalSettings(),
  );
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: false,
  );
  controller.debugSeedLoadedProfile(
    userId: 'me',
    displayName: '小A',
    gender: AppController.genderFemale,
    memberCount: 2,
    currentSpaceId: 'space-a',
    partnerDisplayName: '小B',
  );
  return controller;
}

/// Pumps a single main page with motion allowed, so tests use `pump` instead of
/// `pumpAndSettle` — the ambient ticker never settles by design.
Future<void> _pumpPage(
  WidgetTester tester,
  Widget page, {
  AppController? controller,
  Size size = const Size(393, 852),
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  _allowMotion(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final appController = controller ?? _pairedController();
  await tester.pumpWidget(
    AppScope(
      controller: appController,
      child: MaterialApp(
        locale: appController.locale,
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: textScaler),
          child: Scaffold(body: SafeArea(child: page)),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}
