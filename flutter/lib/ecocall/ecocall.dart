// Ecocall fork: technician login gate + privacy notice (PDPA).
// The notice text is fetched from our server so it can change without a new build;
// the copy below is only a fallback for when the server cannot be reached.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/http_service.dart' as http;

const _kServer = 'https://helpdesk.ecocall.net';
const _kAccepted = 'ecocall-notice-accepted'; // notice version the user accepted
const _kReported = 'ecocall-notice-reported'; // notice version the server has a record of

/// Technicians must be logged in before connecting out, so the customer sees who is
/// connecting and the audit log names the technician.
Future<bool> ecocallRequireLogin() async {
  if (gFFI.userModel.isLogin) return true;
  // Remote/file-transfer windows never load the user, so their userModel is empty even
  // when the technician is logged in; the saved token is what counts there.
  if (bind.mainGetLocalOption(key: 'access_token').isNotEmpty) return true;
  final ok = await loginDialog();
  return ok == true && gFFI.userModel.isLogin;
}

/// Local option read by the Rust side (`ecocall_brand::no_record`): "Y" while the
/// signed-in technician's work is not recorded.
const _kNoRecord = 'ecocall-no-record';

/// Run by `connect()` before every outgoing session: login gate, then ask our server
/// whether this technician's work is recorded (set per technician account by an Ecocall
/// admin). The account token identifies the technician; no answer = recorded.
/// A token the server refuses (account disabled or deleted, or password reset by an
/// admin) signs the technician out, so they must sign in again before connecting.
Future<bool> ecocallBeforeConnect(String id) async {
  if (!await ecocallRequireLogin()) return false;
  var record = await _recordPolicy();
  if (record == null) {
    await gFFI.userModel.reset(resetOther: true);
    if (!await ecocallRequireLogin()) return false;
    record = await _recordPolicy() ?? true;
  }
  await bind.mainSetLocalOption(key: _kNoRecord, value: record ? '' : 'Y');
  return true;
}

/// Whether the signed-in technician's work is recorded; null when the server refuses
/// the sign-in. Recorded when the server cannot be reached.
Future<bool?> _recordPolicy() async {
  try {
    final token = bind.mainGetLocalOption(key: 'access_token');
    final r = await http.get(Uri.parse('$_kServer/ecocall/record-policy'),
        headers: {'Authorization': 'Bearer $token'}).timeout(const Duration(seconds: 3));
    if (r.statusCode == 401) return null;
    if (r.statusCode == 200) {
      return jsonDecode(utf8.decode(r.bodyBytes))['record'] != false;
    }
  } catch (_) {}
  return true;
}

class _Notice {
  final String version, title, body, agree, accept, decline, fullUrl;
  const _Notice(this.version, this.title, this.body, this.agree, this.accept,
      this.decline, this.fullUrl);

  factory _Notice.fromJson(Map<String, dynamic> j) => _Notice(
        j['version'] ?? _fallback.version,
        j['title'] ?? _fallback.title,
        j['body'] ?? _fallback.body,
        j['agree'] ?? _fallback.agree,
        j['accept'] ?? _fallback.accept,
        j['decline'] ?? _fallback.decline,
        j['full_url'] ?? _fallback.fullUrl,
      );
}

const _fallback = _Notice(
  'fallback-1',
  'ประกาศความเป็นส่วนตัว',
  'เพื่อให้บริการช่วยเหลือจากระยะไกล Ecocom Co., Ltd. จะเก็บภาพหน้าจอและวิดีโอการทำงาน (ไม่มีเสียง) '
      'ข้อมูลเครื่อง ชื่อผู้ใช้ Windows หมายเลข IP และผลการตรวจระบบที่เกี่ยวกับการโทร '
      'เพื่อแก้ไขปัญหาและเป็นหลักฐานการทำงาน รายละเอียดอ่านได้ที่ฉบับเต็ม',
  'ข้าพเจ้าได้อ่านและยินยอมตามประกาศนี้',
  'ยินยอม',
  'ไม่ยินยอม (ปิดโปรแกรม)',
  'https://download.ecocall.net/privacy',
);

Future<_Notice> _loadNotice() async {
  try {
    final r = await http
        .get(Uri.parse('$_kServer/notice.json'))
        .timeout(const Duration(seconds: 5));
    if (r.statusCode == 200) {
      return _Notice.fromJson(jsonDecode(utf8.decode(r.bodyBytes)));
    }
  } catch (_) {}
  return _fallback;
}

Future<bool> _report(_Notice n, bool accepted) async {
  try {
    final ips = <String>[];
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        if (!a.isLoopback) ips.add('${i.name}=${a.address}');
      }
    }
    final body = jsonEncode({
      'event': accepted ? 'notice-accept' : 'notice-decline',
      'notice_version': n.version,
      'id': await bind.mainGetMyId(),
      'hostname': Platform.localHostname,
      'windows_user': Platform.environment['USERNAME'] ?? '',
      'local_ips': ips,
      'app_version': await bind.mainGetVersion(),
      'client_time': DateTime.now().toIso8601String(),
    });
    final r = await http
        .post(Uri.parse('$_kServer/ecocall/consent'),
            headers: {'Content-Type': 'application/json'}, body: body)
        .timeout(const Duration(seconds: 8));
    return r.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// Shows the privacy notice until the current version is accepted. Declining closes the app.
/// Also re-sends an acceptance the server never received (e.g. the machine was offline).
Future<void> ecocallShowNoticeIfNeeded(BuildContext context) async {
  final n = await _loadNotice();
  if (bind.mainGetLocalOption(key: _kAccepted) == n.version) {
    if (bind.mainGetLocalOption(key: _kReported) != n.version &&
        await _report(n, true)) {
      await bind.mainSetLocalOption(key: _kReported, value: n.version);
    }
    return;
  }
  if (!context.mounted) return;
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _NoticeDialog(n),
  );
  if (accepted == true) {
    await bind.mainSetLocalOption(key: _kAccepted, value: n.version);
    if (await _report(n, true)) {
      await bind.mainSetLocalOption(key: _kReported, value: n.version);
    }
  } else {
    await _report(n, false);
    exit(0);
  }
}

class _NoticeDialog extends StatefulWidget {
  final _Notice n;
  const _NoticeDialog(this.n);
  @override
  State<_NoticeDialog> createState() => _NoticeDialogState();
}

class _NoticeDialogState extends State<_NoticeDialog> {
  bool _agree = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final small = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      title: Text(n.title),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The scrollbar always shows, so a customer sees the notice goes on below (rights and contact are last).
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: Scrollbar(
                controller: _scroll,
                thumbVisibility: true,
                child: SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(n.body, style: small)),
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => launchUrl(Uri.parse(n.fullUrl)),
              child: Text(n.fullUrl,
                  style: small?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      decoration: TextDecoration.underline)),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _agree,
              onChanged: (v) => setState(() => _agree = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(n.agree),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(n.decline)),
        ElevatedButton(
            onPressed: _agree ? () => Navigator.of(context).pop(true) : null,
            child: Text(n.accept)),
      ],
    );
  }
}
