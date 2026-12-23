// Ecocall fork: an update in app.json is only offered when signed with our update key.
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_hbb/ecocall/update_check.dart';
import 'package:flutter_test/flutter_test.dart';

// Signed by sign-update.sh's openssl command with the real key: proves both sides build the
// same message. Harmless: build 0 is never newer than an installed copy and no file has this hash.
final vector = <String, dynamic>{
  'build': 0,
  'msi': 'https://download.ecocall.net/helpdesk-msi',
  'sha256': '0' * 64,
  'notes': 'ทดสอบ',
  'sig':
      'MRSN2HXwfrn2gztdHT+pKiSRpxtX49I8K2+0ceK4gSq7c4Ar9vYXOJANauKJKLEYi93gq3M1Cwju1lmmNHEjDg==',
};

Map<String, dynamic> withField(String k, Object? v) => {...vector, k: v};

void main() {
  test('signature from sign-update.sh is accepted', () async {
    expect(await ecocallUpdateTrusted(vector), isTrue);
  });

  test('any changed field is refused', () async {
    expect(await ecocallUpdateTrusted(withField('build', 1)), isFalse);
    expect(await ecocallUpdateTrusted(withField('sha256', '1' * 64)), isFalse);
    expect(await ecocallUpdateTrusted(withField('notes', 'อื่น')), isFalse);
    expect(
        await ecocallUpdateTrusted(
            withField('msi', 'https://helpdesk.ecocall.net/helpdesk-msi')),
        isFalse);
  });

  test('unsigned or malformed is refused', () async {
    expect(await ecocallUpdateTrusted({...vector}..remove('sig')), isFalse);
    expect(await ecocallUpdateTrusted(withField('sig', 'not base64!')), isFalse);
    expect(await ecocallUpdateTrusted(withField('build', '0')), isFalse);
    expect(await ecocallUpdateTrusted(withField('sha256', 'ABC')), isFalse);
  });

  test('other hosts and plain http are refused even when signed', () async {
    final pair = await Ed25519().newKeyPair();
    final pub = base64.encode((await pair.extractPublicKey()).bytes);
    Future<bool> signedFor(String msi) async {
      final l = {...vector, 'msi': msi};
      final s = await Ed25519().sign(utf8.encode(ecocallUpdateMessage(l)), keyPair: pair);
      return ecocallUpdateTrusted({...l, 'sig': base64.encode(s.bytes)}, key: pub);
    }

    expect(await signedFor('https://download.ecocall.net/helpdesk-msi'), isTrue);
    expect(await signedFor('https://evil.example/helpdesk-msi'), isFalse);
    expect(await signedFor('http://download.ecocall.net/helpdesk-msi'), isFalse);
    expect(await signedFor('https://download.ecocall.net.evil.example/x'), isFalse);
  });

  test('a signature by another key is refused', () async {
    final pair = await Ed25519().newKeyPair();
    final s = await Ed25519().sign(utf8.encode(ecocallUpdateMessage(vector)), keyPair: pair);
    expect(await ecocallUpdateTrusted(withField('sig', base64.encode(s.bytes))), isFalse);
  });
}
