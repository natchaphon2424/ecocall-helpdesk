// Ecocall fork: technician login gate + privacy notice (PDPA).
// The notice text is fetched from our server so it can change without a new build;
// the copy below is only a fallback for when the server cannot be reached.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import '../utils/http_service.dart' as http;
import 'notice.dart';

const _kServer = 'https://helpdesk.ecocall.net';
const _kAccepted = 'ecocall-notice-accepted'; // notice version the user accepted
const _kReported = 'ecocall-notice-reported'; // notice version the server has a record of
const _kNoticeCache = 'ecocall-notice-cache'; // last notice fetched, used while offline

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

/// The server's notice, else the last one fetched (so an offline start does not ask again
/// for a version already accepted), else the built-in fallback.
Future<EcocallNotice> _loadNotice() async {
  try {
    final r = await http
        .get(Uri.parse('$_kServer/notice.json'))
        .timeout(const Duration(seconds: 5));
    if (r.statusCode == 200) {
      final n = EcocallNotice.fromJson(jsonDecode(utf8.decode(r.bodyBytes)));
      await bind.mainSetLocalOption(
          key: _kNoticeCache, value: jsonEncode(n.toJson()));
      return n;
    }
  } catch (_) {}
  try {
    final c = bind.mainGetLocalOption(key: _kNoticeCache);
    if (c.isNotEmpty) return EcocallNotice.fromJson(jsonDecode(c));
  } catch (_) {}
  return kEcocallFallbackNotice;
}

Future<bool> _report(EcocallNotice n, bool accepted) async {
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
    builder: (ctx) => EcocallNoticeDialog(n),
  );
  if (accepted == true) {
    await bind.mainSetLocalOption(key: _kAccepted, value: n.version);
    if (await _report(n, true)) {
      await bind.mainSetLocalOption(key: _kReported, value: n.version);
    }
  } else if (accepted == false) {
    await _report(n, false);
    exit(0);
  }
}
