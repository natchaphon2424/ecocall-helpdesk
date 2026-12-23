// Ecocall fork: decides whether app.json's "latest" may be offered and installed.
// app.json alone is not trusted: "latest" must carry an Ed25519 signature made with our
// update key, whose private half never sits on the server that serves app.json.
// Signed by sign-update.sh on the build machine. Kept free of the Rust bridge for `flutter test`.
import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Public half of the update key (raw 32 bytes, base64). A new key needs a new build.
const kEcocallUpdateKey = '6wfoX24VcdGMrlyaDwdFF0+iexku94iPx/Ih4MJ6irY=';

/// The MSI may only come from our own download hosts.
const _kHosts = ['download.ecocall.net', 'helpdesk.ecocall.net'];

/// The exact bytes that are signed; sign-update.sh builds the same string.
String ecocallUpdateMessage(Map<String, dynamic> l) =>
    'ecocall-update-v1\n${l['build']}\n${l['msi']}\n${l['sha256']}\n${l['notes'] ?? ''}';

/// True when [latest] is well formed, points at our host and its signature checks out.
Future<bool> ecocallUpdateTrusted(Map<String, dynamic> latest,
    {String key = kEcocallUpdateKey}) async {
  try {
    if (latest['build'] is! int) return false;
    final msi = Uri.parse(latest['msi'].toString());
    if (msi.scheme != 'https' || !_kHosts.contains(msi.host)) return false;
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(latest['sha256'].toString())) {
      return false;
    }
    final sig = base64.decode(latest['sig'].toString());
    return await Ed25519().verify(
      utf8.encode(ecocallUpdateMessage(latest)),
      signature: Signature(sig,
          publicKey: SimplePublicKey(base64.decode(key), type: KeyPairType.ed25519)),
    );
  } catch (_) {
    return false;
  }
}
