// Ecocall fork: texts from app.json are signed, checked per key, and fit their screens at
// their longest. Run: flutter test test/ecocall_texts_test.dart
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/ecocall_consent.dart';
import 'package:flutter_hbb/ecocall/texts.dart';
import 'package:flutter_test/flutter_test.dart';

String fill(int n) => List.filled(n, 'ก').join();

/// Every key at its limit, keeping its placeholders.
String longest() => jsonEncode({
      for (final e in kEcocallTextDefaults.entries)
        e.key: () {
          final ph = RegExp(r'\{[a-z_]+\}').allMatches(e.value.$1).map((m) => m.group(0)!).join(' ');
          return ph + fill(e.value.$2 - ph.length);
        }()
    });

void main() {
  tearDown(() => ecocallUseTexts(''));

  test('defaults are within their own limits and have no stray braces', () {
    for (final e in kEcocallTextDefaults.entries) {
      expect(e.value.$1.length, lessThanOrEqualTo(e.value.$2), reason: e.key);
      expect(ecocallCheckTexts(jsonEncode({e.key: e.value.$1})), {e.key: e.value.$1},
          reason: e.key);
    }
  });

  test('each text is checked on its own', () {
    final got = ecocallCheckTexts(jsonEncode({
      'home.copy': 'คัดลอกเลข', // ok
      'home.close': fill(21), // too long
      'about.version': 'รุ่น', // lost {version}
      'ask.title': 'ช่าง {name} {extra}', // unknown placeholder
      'no.such.key': 'x', // unknown key
      'home.hint': '   ', // empty
      'tech.label': 5, // not text
    }));
    expect(got, {'home.copy': 'คัดลอกเลข'});
  });

  test('et fills placeholders and falls back per key', () {
    ecocallUseTexts(jsonEncode({'about.version': 'Version {version}', 'home.close': fill(99)}));
    expect(et('about.version', {'version': '1.5.5'}), 'Version 1.5.5');
    expect(et('home.close'), kEcocallTextDefaults['home.close']!.$1);
    ecocallUseTexts('');
    expect(et('about.version', {'version': '1'}), 'รุ่น 1');
    expect(ecocallCheckTexts('not json'), isEmpty);
  });

  test('signature from sign-texts.sh (real key) is accepted, any change is not', () async {
    const json = '{"home.copy":"คัดลอกเลข"}';
    const sig =
        '2wRFDMHJw0TAMpDIProVTBQG4yXLo2TsabAzdNOb3EyzMQXrpi5baccsTl7ktjPFwU954/h+KXpIYO7dv5LzCQ==';
    expect(await ecocallTextsTrusted(json, sig), isTrue);
    expect(await ecocallTextsTrusted('{"home.copy":"อื่น"}', sig), isFalse);
    expect(await ecocallTextsTrusted(json, 'x'), isFalse);
  });

  test('an update signature is not a texts signature', () async {
    final pair = await Ed25519().newKeyPair();
    final pub = base64.encode((await pair.extractPublicKey()).bytes);
    const json = '{}';
    final raw = await Ed25519().sign(utf8.encode(json), keyPair: pair);
    expect(await ecocallTextsTrusted(json, base64.encode(raw.bytes), key: pub), isFalse);
    final good = await Ed25519().sign(ecocallTextsMessage(json), keyPair: pair);
    expect(await ecocallTextsTrusted(json, base64.encode(good.bytes), key: pub), isTrue);
  });

  testWidgets('request card fits 300x620 with the longest texts and name', (t) async {
    t.view.physicalSize = const Size(300, 620);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    ecocallUseTexts(longest());
    expect(et('ask.body').length, kEcocallTextDefaults['ask.body']!.$2);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            EcocallConsentNotice(name: fill(60)),
            const Spacer(),
            ElevatedButton(onPressed: () {}, child: const Text('Accept')),
          ]),
        ),
      ),
    ));
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(EcocallConsentNotice)).height, lessThan(260));
  });
}
