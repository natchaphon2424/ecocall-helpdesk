// Ecocall fork: checks our customer-facing widgets at their real sizes with the longest text
// the console allows, without building the app. Run: flutter test test/ecocall_ui_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/desktop/widgets/ecocall_consent.dart';
import 'package:flutter_hbb/ecocall/notice.dart';

// Must match the limits consent.py enforces when a notice is published.
const kMaxTitle = 60, kMaxButton = 30, kMaxAgree = 80;

String fill(int n, [String c = 'ก']) => List.filled(n, c).join();

// Six numbered items, each a long paragraph: far more than the 340 px box holds.
final longBody = List.generate(6, (i) => '${i + 1}. ${fill(400)}').join('\n\n');

final longest = EcocallNotice('9', fill(kMaxTitle), longBody, fill(kMaxAgree),
    fill(kMaxButton, 'ข'), fill(kMaxButton, 'ค'), 'https://download.ecocall.net/privacy');

Future<void> setSize(WidgetTester t, Size s) async {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Opens the notice the way ecocallShowNoticeIfNeeded does; returns a getter for the result.
Future<bool? Function()> openNotice(WidgetTester t, EcocallNotice n) async {
  bool? result;
  var closed = false;
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => TextButton(
        onPressed: () async {
          result = await showDialog<bool>(
              context: ctx,
              barrierDismissible: false,
              builder: (_) => EcocallNoticeDialog(n));
          closed = true;
        },
        child: const Text('open'),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return () => closed ? result : null;
}

void main() {
  group('privacy notice', () {
    // Main window is 800x600 or larger; a dialog must not overflow even on 1024x600 laptops.
    for (final size in const [Size(800, 600), Size(1024, 600), Size(1920, 1080)]) {
      testWidgets('longest text fits at $size', (t) async {
        await setSize(t, size);
        await openNotice(t, longest);
        expect(t.takeException(), isNull);
        expect(find.byType(Scrollbar), findsOneWidget);
        expect(find.text(longest.accept), findsOneWidget);
        expect(find.text(longest.decline), findsOneWidget);
      });
    }

    testWidgets('fallback notice fits', (t) async {
      await setSize(t, const Size(800, 600));
      await openNotice(t, kEcocallFallbackNotice);
      expect(t.takeException(), isNull);
    });

    testWidgets('accept needs the checkbox first', (t) async {
      await setSize(t, const Size(800, 600));
      final result = await openNotice(t, kEcocallFallbackNotice);
      await t.tap(find.text(kEcocallFallbackNotice.accept));
      await t.pumpAndSettle();
      expect(find.byType(EcocallNoticeDialog), findsOneWidget);
      await t.tap(find.byType(Checkbox));
      await t.pump();
      await t.tap(find.text(kEcocallFallbackNotice.accept));
      await t.pumpAndSettle();
      expect(result(), isTrue);
    });

    testWidgets('decline returns false', (t) async {
      await setSize(t, const Size(800, 600));
      final result = await openNotice(t, kEcocallFallbackNotice);
      await t.tap(find.text(kEcocallFallbackNotice.decline));
      await t.pumpAndSettle();
      expect(result(), isFalse);
    });

    testWidgets('Esc and tapping outside do not close it', (t) async {
      await setSize(t, const Size(800, 600));
      await openNotice(t, kEcocallFallbackNotice);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.byType(EcocallNoticeDialog), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    test('cache round trip keeps every field', () {
      final back = EcocallNotice.fromJson(longest.toJson());
      expect(back.toJson(), longest.toJson());
    });

    test('missing fields fall back', () {
      final n = EcocallNotice.fromJson({'version': '3'});
      expect(n.version, '3');
      expect(n.accept, kEcocallFallbackNotice.accept);
    });
  });

  group('connection request card', () {
    // The connection window is 300 wide (kConnectionManagerWindowSizeClosedChat); the card
    // sits in its body with padding, so test it in the narrowest realistic width.
    for (final name in ['', 'tech-test', fill(60), 'a' * 60]) {
      testWidgets('name of ${name.length} chars stays within 3 lines', (t) async {
        await setSize(t, const Size(300, 620));
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                EcocallConsentNotice(name: name),
                const Spacer(),
                ElevatedButton(onPressed: () {}, child: const Text('Accept')),
              ]),
            ),
          ),
        ));
        expect(t.takeException(), isNull);
        final card = t.getSize(find.byType(EcocallConsentNotice));
        expect(card.height, lessThan(200));
        expect(find.text('Accept'), findsOneWidget);
      });
    }
  });
}
