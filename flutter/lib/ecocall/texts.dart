// Ecocall fork: the words on our screens, changeable from app.json without a new build.
// app.json "texts" is a JSON string {"<key>": "<text>"} and "texts_sig" its Ed25519 signature
// with the update key (sign-texts.sh on .50), so the server alone cannot change what customers
// are told. Each text is checked against its default: known key, not longer than its limit, same
// {placeholders}; a text that fails keeps the default. Remove "texts" from app.json and every
// screen goes back to the defaults below. Kept free of the Rust bridge for `flutter test`.
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'update_check.dart' show kEcocallUpdateKey;

/// Local option holding the last verified texts (as signed), for offline starts and for the
/// connection-request window, which runs in its own engine.
const kEcocallTextsOption = 'ecocall-texts';

/// key -> (default, most characters). The screens are tested at these lengths.
const kEcocallTextDefaults = <String, (String, int)>{
  'home.id_label': ('หมายเลขเครื่องของคุณ', 40),
  'home.copy': ('คัดลอก', 16),
  'home.copied': ('คัดลอกแล้ว', 30),
  'home.hint': ('แจ้งหมายเลขนี้กับเจ้าหน้าที่ Ecocall\nเพื่อรับบริการ Remote Service', 120),
  'home.close': ('ปิดโปรแกรม', 20),
  'home.closed': ('ปิดแล้ว เจ้าหน้าที่จะเชื่อมต่อไม่ได้', 60),
  'status.preparing': ('กำลังเตรียมระบบ', 40),
  'status.preparing.sub': ('ถ้า Windows ถามว่าอนุญาตให้แอปนี้ทำการเปลี่ยนแปลงไหม ให้กด Yes', 120),
  'status.in_session': ('เจ้าหน้าที่กำลังรีโมทเครื่องคุณ', 40),
  'status.in_session.sub': ('หยุดได้ทุกเมื่อที่การ์ดมุมขวาล่าง หรือกดปิดโปรแกรม', 120),
  'status.ready': ('เปิดอยู่ · พร้อมรับการรีโมท', 40),
  'status.ready.sub': ('เจ้าหน้าที่เชื่อมต่อได้เมื่อคุณกด “อนุญาต” เท่านั้น', 120),
  'status.connecting': ('กำลังเชื่อมต่อ…', 40),
  'status.connecting.sub': ('รอสักครู่ ไม่ต้องทำอะไร', 120),
  'status.offline': ('ยังเชื่อมต่อไม่ได้', 40),
  'status.offline.sub': ('ตรวจสอบอินเทอร์เน็ตของเครื่องนี้ แล้วรอสักครู่', 120),
  'status.retry': ('ลองอีกครั้ง', 20),
  'ask.waiting': ('ขอเชื่อมต่อเครื่องของคุณ...', 30),
  'ask.stop': ('หยุดการรีโมท', 16),
  'ask.title': ('เจ้าหน้าที่ Ecocall {name} ขอเชื่อมต่อเครื่องของคุณ', 80),
  'ask.body': (
    'เจ้าหน้าที่จะเห็นและควบคุมหน้าจอเพื่อแก้ปัญหา และรับ-ส่งไฟล์ได้ คุณกด “หยุดการรีโมท” ได้ทุกเมื่อ',
    200
  ),
  'close.title': ('ปิดโปรแกรมและหยุดการรีโมท?', 60),
  'close.body': ('เจ้าหน้าที่กำลังรีโมทอยู่ ถ้าปิดตอนนี้ การเชื่อมต่อจะถูกตัดทันที', 160),
  'close.cancel': ('ยกเลิก', 20),
  'close.ok': ('ปิดโปรแกรม', 20),
  'foot.privacy': ('ความเป็นส่วนตัว', 20),
  'foot.about': ('เกี่ยวกับ', 20),
  'foot.tech': ('สำหรับเจ้าหน้าที่', 20),
  'about.version': ('รุ่น {version}', 30),
  'about.installed': ('ติดตั้งในเครื่องนี้แล้ว ถอดออกได้ที่ Windows Settings › Apps', 240),
  'about.portable': (
    'ตอนนี้เปิดใช้แบบไม่ติดตั้ง ถ้าต้องการให้เจ้าหน้าที่ช่วยได้ครบ '
        '(เช่น หน้าต่างขอสิทธิ์ admin หรือหลังรีสตาร์ทเครื่อง) ให้ติดตั้งในเครื่อง',
    240
  ),
  'about.install': ('ติดตั้งในเครื่องนี้', 30),
  'about.remove': ('ถอดออกจากเครื่องนี้', 30),
  'about.close': ('ปิด', 30),
  'tech.label': ('เจ้าหน้าที่', 20),
  'tech.logout': ('ออกจากระบบ', 20),
  'update.available': ('มีโปรแกรมรุ่นใหม่', 60),
  'update.available_notes': ('มีโปรแกรมรุ่นใหม่: {notes}', 60),
  'update.button': ('อัปเดต', 30),
  'update.downloading': ('กำลังดาวน์โหลด...', 30),
  'update.failed': ('อัปเดตไม่สำเร็จ: {error}', 80),
  'update.mismatch': ('ไฟล์ไม่ตรงกับที่ server ระบุ', 60),
};

final _placeholder = RegExp(r'\{[a-z_]+\}');
Map<String, String> _texts = {};

/// Bumped when new texts are applied, so open screens rebuild.
final ecocallTextsRevision = ValueNotifier<int>(0);

/// The text for [key] with its {placeholders} filled in.
String et(String key, [Map<String, String> vars = const {}]) {
  var s = _texts[key] ?? kEcocallTextDefaults[key]?.$1 ?? key;
  vars.forEach((k, v) => s = s.replaceAll('{$k}', v));
  return s;
}

Set<String> _placeholders(String s) =>
    _placeholder.allMatches(s).map((m) => m.group(0)!).toSet();

/// The texts from a signed JSON string that pass the checks; others keep their default.
Map<String, String> ecocallCheckTexts(String json) {
  final out = <String, String>{};
  try {
    final m = jsonDecode(json);
    if (m is! Map) return out;
    m.forEach((k, v) {
      final d = kEcocallTextDefaults[k];
      if (d == null || v is! String) return;
      final t = v.trim();
      if (t.isEmpty || t.length > d.$2) return;
      if (!setEquals(_placeholders(t), _placeholders(d.$1))) return;
      out[k as String] = t;
    });
  } catch (_) {}
  return out;
}

/// Use these texts from now on ("" = the defaults).
void ecocallUseTexts(String json) {
  _texts = json.isEmpty ? {} : ecocallCheckTexts(json);
  ecocallTextsRevision.value++;
}

/// The message signed for texts; sign-texts.sh signs the same bytes.
List<int> ecocallTextsMessage(String json) => utf8.encode('ecocall-texts-v1\n$json');

Future<bool> ecocallTextsTrusted(String json, String sig,
    {String key = kEcocallUpdateKey}) async {
  try {
    return await Ed25519().verify(
      ecocallTextsMessage(json),
      signature: Signature(base64.decode(sig),
          publicKey: SimplePublicKey(base64.decode(key), type: KeyPairType.ed25519)),
    );
  } catch (_) {
    return false;
  }
}
