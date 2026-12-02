import 'package:between_us/shared/widgets/petal_drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const phone = Size(393, 852);
  const smallPhone = Size(320, 568);
  const tablet = Size(800, 1280);

  group('buildPetals', () {
    test('keeps a sky-full rose drift of 40 to 70 petals', () {
      for (final viewport in <Size>[smallPhone, phone, tablet]) {
        final petals = buildPetals(viewport: viewport);
        expect(petals.length, greaterThanOrEqualTo(40));
        expect(petals.length, lessThanOrEqualTo(70));
      }
    });

    test('gives every petal a 16 to 35 second fall', () {
      for (final petal in buildPetals(viewport: phone)) {
        expect(petal.fallSeconds, greaterThanOrEqualTo(16));
        expect(petal.fallSeconds, lessThanOrEqualTo(35));
      }
    });

    test('keeps near petals readable and far ones soft', () {
      final petals = buildPetals(viewport: phone);
      for (final petal in petals) {
        expect(petal.size, greaterThanOrEqualTo(10));
        expect(petal.size, lessThanOrEqualTo(64));
      }
      expect(petals.any((p) => p.size >= 30), isTrue);
      expect(petals.any((p) => p.size <= 17), isTrue);
    });

    test('keeps opacity between 32% and 90%', () {
      for (final petal in buildPetals(viewport: phone)) {
        expect(petal.opacity, greaterThanOrEqualTo(0.32));
        expect(petal.opacity, lessThanOrEqualTo(0.90));
      }
    });

    test('spreads petals across distinct horizontal lanes', () {
      final petals = buildPetals(viewport: phone);
      final lanes = petals.map((p) => p.lane).toList()..sort();
      // A dense drift cannot give every petal its own rounded x column, but
      // it must not stack either: at least 70% of the petals keep a distinct
      // lane and every sixth of the width holds a healthy share.
      final distinct = lanes.map((l) => l.round()).toSet().length;
      expect(distinct, greaterThanOrEqualTo(petals.length * 0.7));
      const columns = 6;
      final columnWidth = phone.width / columns;
      for (var c = 0; c < columns; c++) {
        final inColumn = petals
            .where((p) =>
                p.lane >= c * columnWidth && p.lane < (c + 1) * columnWidth)
            .length;
        expect(inColumn, greaterThanOrEqualTo(4),
            reason: 'column $c of the drift looks empty');
      }
    });

    test('is deterministic for the same seed', () {
      final a = buildPetals(viewport: phone, seed: 42);
      final b = buildPetals(viewport: phone, seed: 42);
      expect(a.length, b.length);
      for (var i = 0; i < a.length; i++) {
        expect(a[i].fallSeconds, b[i].fallSeconds);
        expect(a[i].lane, b[i].lane);
        expect(a[i].size, b[i].size);
      }
    });
  });

  group('petalPosition', () {
    const petal = PetalParticle(
      lane: 100,
      size: 10,
      opacity: 0.4,
      fallSeconds: 12,
      swayAmplitude: 12,
      swayCycles: 1,
      spinTurns: 1,
      phase: 0,
      tintIndex: 0,
    );

    test('descends monotonically through a full fall', () {
      var previousY = double.negativeInfinity;
      for (var step = 0; step <= 20; step++) {
        final t = petal.fallSeconds * 0.999 * step / 20;
        final y = petalPosition(petal: petal, viewport: phone, elapsed: t).dy;
        expect(y, greaterThanOrEqualTo(previousY));
        previousY = y;
      }
    });

    test('starts above the viewport and ends below it', () {
      final start = petalPosition(petal: petal, viewport: phone, elapsed: 0);
      final end = petalPosition(
        petal: petal,
        viewport: phone,
        elapsed: petal.fallSeconds * 0.999,
      );
      expect(start.dy, lessThan(0));
      expect(end.dy, greaterThan(phone.height));
    });

    test('wraps back to the top after one fall', () {
      final nearEnd = petalPosition(
        petal: petal,
        viewport: phone,
        elapsed: petal.fallSeconds * 0.999,
      );
      final afterWrap = petalPosition(
        petal: petal,
        viewport: phone,
        elapsed: petal.fallSeconds + 0.001,
      );
      expect(afterWrap.dy, lessThan(nearEnd.dy));
    });

    test('sways gently but never leaves the stage', () {
      final xs = <double>[];
      for (var step = 0; step <= 40; step++) {
        final t = petal.fallSeconds * step / 40;
        xs.add(petalPosition(petal: petal, viewport: phone, elapsed: t).dx);
      }
      final swing =
          xs.reduce((a, b) => a > b ? a : b) -
          xs.reduce((a, b) => a < b ? a : b);
      expect(swing, greaterThan(0));
      expect(swing, lessThan(120));
      for (final x in xs) {
        expect(x, greaterThan(-80));
        expect(x, lessThan(phone.width + 80));
      }
    });
  });

  group('shouldAnimatePetals', () {
    test('runs when the user enabled it and motion is allowed', () {
      expect(
        shouldAnimatePetals(enabled: true, reduceMotion: false, visible: true),
        isTrue,
      );
    });

    test('stops when the user switched the effect off', () {
      expect(
        shouldAnimatePetals(enabled: false, reduceMotion: false, visible: true),
        isFalse,
      );
    });

    test('stops when the system asks for reduced motion', () {
      expect(
        shouldAnimatePetals(enabled: true, reduceMotion: true, visible: true),
        isFalse,
      );
    });

    test('stops when the page is not visible', () {
      expect(
        shouldAnimatePetals(enabled: true, reduceMotion: false, visible: false),
        isFalse,
      );
    });
  });

  group('PetalDriftOverlay', () {
    testWidgets('paints nothing while the effect is switched off', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: PetalDriftOverlay(enabled: false)),
      );

      expect(find.byKey(const ValueKey('petal-drift-overlay')), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('animates only while its TickerMode is enabled', (
      tester,
    ) async {
      // Opt out of the suite-wide reduced-motion default for this test.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: TickerMode(
            enabled: false,
            child: PetalDriftOverlay(enabled: true),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('petal-drift-overlay')), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(
        const MaterialApp(
          home: TickerMode(
            enabled: true,
            child: PetalDriftOverlay(enabled: true),
          ),
        ),
      );
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    });

    testWidgets('never intercepts input', (tester) async {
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
              const Positioned.fill(child: PetalDriftOverlay(enabled: true)),
            ],
          ),
        ),
      );

      await tester.tapAt(const Offset(200, 400));
      expect(taps, 1);
    });
  });
}
