// Ecocall fork: our home page. Customers see only their ID; technicians log in
// ("สำหรับเจ้าหน้าที่") and get the connect page. The upstream home page is left
// in place, unused, so upstream merges do not conflict.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/http_service.dart' as http;
import 'ecocall.dart';
import 'texts.dart';
import 'update_check.dart';

const kEcocallGreen = Color(0xFF0E7A4F);
const _kSite = 'https://www.ecocall.net';
const _kPrivacy = 'https://download.ecocall.net/privacy';
const _kDownload = 'https://download.ecocall.net/';
// Points at the public repository; kept on our domain so it can move.
const _kSource = 'https://download.ecocall.net/source';
const _kAppInfo = 'https://helpdesk.ecocall.net/app.json';

/// Text that can change without a new build (contact line, and the signed "texts" of
/// texts.dart), from our server.
final _contact = ''.obs;
bool _appInfoLoaded = false;

/// Our update channel (the stock RustDesk updater is off): app.json
/// "latest" = {build, msi, sha256, notes}; offered when its build is newer
/// than the ecocall-build.txt the build pipeline puts next to the exe.
final _update = Rxn<Map<String, dynamic>>();
final _updating = false.obs;

int _localBuild() {
  try {
    final dir = File(Platform.resolvedExecutable).parent.path;
    return int.parse(File('$dir\\ecocall-build.txt').readAsStringSync().trim());
  } catch (_) {
    return 0;
  }
}

Future<void> _loadAppInfo() async {
  if (_appInfoLoaded) return;
  _appInfoLoaded = true;
  try {
    final r = await http
        .get(Uri.parse(_kAppInfo))
        .timeout(const Duration(seconds: 5));
    if (r.statusCode == 200) {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      _contact.value = (j['contact'] ?? '').toString();
      await _useServerTexts(j['texts'], j['texts_sig']);
      final latest = j['latest'];
      if (latest is Map<String, dynamic> &&
          (latest['build'] is int) &&
          latest['build'] > _localBuild() &&
          await ecocallUpdateTrusted(latest)) {
        _update.value = latest;
      }
    }
  } catch (_) {}
}

/// Signed texts replace the defaults and are kept for offline starts; no texts in app.json
/// = back to the defaults. Texts with a bad signature are ignored (the last good ones stay).
Future<void> _useServerTexts(Object? texts, Object? sig) async {
  if (texts == null) {
    await bind.mainSetLocalOption(key: kEcocallTextsOption, value: '');
    ecocallUseTexts('');
    return;
  }
  if (texts is String && sig is String && await ecocallTextsTrusted(texts, sig)) {
    await bind.mainSetLocalOption(key: kEcocallTextsOption, value: texts);
    ecocallUseTexts(texts);
  }
}

/// Installed copies download the MSI, check its SHA-256 against the signed "latest" and
/// hand it to msiexec (which asks for admin rights itself). Portable copies
/// are sent to the download page.
Future<void> _runUpdate(Map<String, dynamic> info) async {
  if (!await ecocallUpdateTrusted(info)) return;
  if (!bind.mainIsInstalled()) {
    _open(_kDownload);
    return;
  }
  if (_updating.value) return;
  _updating.value = true;
  try {
    final r = await http
        .get(Uri.parse(info['msi'].toString()))
        .timeout(const Duration(minutes: 10));
    if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
    final dir = await Directory.systemTemp.createTemp('ecocall-update');
    final msi = File('${dir.path}\\EcocallHelpdesk-update.msi');
    await msi.writeAsBytes(r.bodyBytes, flush: true);
    final hash = await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      "(Get-FileHash -Algorithm SHA256 -LiteralPath '${msi.path}').Hash"
    ]);
    if (hash.stdout.toString().trim().toLowerCase() !=
        info['sha256'].toString().toLowerCase()) {
      throw et('update.mismatch');
    }
    await Process.start('msiexec', ['/i', msi.path, '/passive', '/norestart'],
        mode: ProcessStartMode.detached);
  } catch (e) {
    showToast(et('update.failed', {'error': '$e'}));
  } finally {
    _updating.value = false;
  }
}

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final info = _update.value;
      if (info == null) return const SizedBox.shrink();
      final notes = (info['notes'] ?? '').toString();
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: kEcocallGreen.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.system_update_alt_rounded,
                color: kEcocallGreen, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                notes.isEmpty
                    ? et('update.available')
                    : et('update.available_notes', {'notes': notes}),
                style: const TextStyle(fontSize: 14),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kEcocallGreen),
              onPressed: _updating.value ? null : () => _runUpdate(info),
              child: Text(_updating.value ? et('update.downloading') : et('update.button'),
                  style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    });
  }
}

String _groupId(String id) {
  final s = id.replaceAll(' ', '');
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return b.toString();
}

void _open(String url) => launchUrl(Uri.parse(url));

class EcocallHome extends StatefulWidget {
  const EcocallHome({Key? key}) : super(key: key);

  @override
  State<EcocallHome> createState() => _EcocallHomeState();
}

class _EcocallHomeState extends State<EcocallHome> {
  @override
  void initState() {
    super.initState();
    // the last verified texts, until app.json answers
    ecocallUseTexts(bind.mainGetLocalOption(key: kEcocallTextsOption));
    _loadAppInfo();
  }

  @override
  Widget build(BuildContext context) {
    // New texts rebuild the whole page: its parts are const widgets, which Flutter would
    // otherwise keep as they are until the program is opened again.
    return ValueListenableBuilder<int>(
      valueListenable: ecocallTextsRevision,
      builder: (context, rev, __) => KeyedSubtree(
      key: ValueKey(rev),
      child: Container(
      color: Theme.of(context).colorScheme.background,
      child: Column(
        children: [
          const _UpdateBanner(),
          Expanded(
            child: Obx(() => gFFI.userModel.isLogin
                ? const _TechnicianView()
                : const _CustomerView()),
          ),
          const _Footer(),
        ],
      ),
    ),
    ),
    );
  }
}

/// The program window is the customer's on/off switch (see ecocall_brand.rs): closing it
/// ends any session, so ask first while a technician is connected. Used by the window's
/// close button and by our "ปิดโปรแกรม" button.
Future<bool> ecocallConfirmClose() async {
  if (stateGlobal.videoConnCount.value == 0) return true;
  final ok = await showDialog<bool>(
    context: globalKey.currentContext!,
    builder: (ctx) => AlertDialog(
      title: Text(et('close.title')),
      content: Text(et('close.body')),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(et('close.cancel'))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC0392B)),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(et('close.ok'), style: const TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );
  return ok == true;
}

class _CustomerView extends StatelessWidget {
  const _CustomerView();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.titleLarge?.color ?? Colors.black;
    final muted = text.withOpacity(0.65);
    final model = gFFI.serverModel;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Status(),
              const SizedBox(height: 18),
              Text(et('home.id_label'),
                  style: TextStyle(fontSize: 14, color: muted)),
              const SizedBox(height: 6),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: model.serverId,
                builder: (_, v, __) => Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 10, 10),
                  decoration: BoxDecoration(
                    color: kEcocallGreen.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          v.text.isEmpty ? '...' : _groupId(v.text),
                          style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                              color: text,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ]),
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: kEcocallGreen,
                            shape: const StadiumBorder()),
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: model.serverId.text));
                          showToast(et('home.copied'));
                        },
                        child: Text(et('home.copy'),
                            style: const TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                et('home.hint'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15.5, height: 1.5, color: text),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                      side: BorderSide(color: muted.withOpacity(0.5))),
                  onPressed: () async {
                    if (await ecocallConfirmClose()) windowManager.close();
                  },
                  child: Text(et('home.close'),
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: text)),
                ),
              ),
              const SizedBox(height: 6),
              Text(et('home.closed'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: muted)),
              Obx(() => _contact.value.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(_contact.value,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: muted)),
                    )),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line that tells the customer where things stand. No technical words: the
/// program window is the only switch they need to know about.
class _Status extends StatefulWidget {
  const _Status();

  @override
  State<_Status> createState() => _StatusState();
}

class _StatusState extends State<_Status> {
  Timer? _timer;
  // If remote support is off anyway (e.g. an old installer removed it), set it up again
  // once when the program opens; Windows asks for admin rights.
  bool _repairTried = false;

  @override
  void initState() {
    super.initState();
    // Upstream refreshes the status only from OnlineStatusWidget, which this page
    // does not show, so poll it the same way here.
    _timer = periodic_immediate(const Duration(seconds: 1), () async {
      final status = jsonDecode(await bind.mainGetConnectStatus())
          as Map<String, dynamic>;
      final n = status['status_num'] as int;
      stateGlobal.svcStatus.value = n == 1
          ? SvcStatus.ready
          : n == 0
              ? SvcStatus.connecting
              : SvcStatus.notReady;
      try {
        stateGlobal.videoConnCount.value = status['video_conn_count'] as int;
      } catch (_) {}
      if (!_repairTried && _stopped() && bind.mainIsInstalled()) {
        _repairTried = true;
        start_service(true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _stopped() =>
      Get.isRegistered<RxBool>(tag: 'stop-service') &&
      Get.find<RxBool>(tag: 'stop-service').value;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final status = stateGlobal.svcStatus.value;
      final String title, sub;
      final Color color;
      if (_stopped()) {
        color = const Color(0xFFE29B16);
        title = et('status.preparing');
        sub = et('status.preparing.sub');
      } else if (stateGlobal.videoConnCount.value > 0) {
        color = const Color(0xFF1D59A8);
        title = et('status.in_session');
        sub = et('status.in_session.sub');
      } else if (status == SvcStatus.ready) {
        color = const Color(0xFF13945E);
        title = et('status.ready');
        sub = et('status.ready.sub');
      } else if (status == SvcStatus.connecting) {
        color = const Color(0xFFE29B16);
        title = et('status.connecting');
        sub = et('status.connecting.sub');
      } else {
        color = const Color(0xFFD23A2B);
        title = et('status.offline');
        sub = et('status.offline.sub');
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.only(top: 6, right: 12),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                  if (_stopped())
                    TextButton(
                      onPressed: () => start_service(true),
                      child: Text(et('status.retry')),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _TechnicianView extends StatelessWidget {
  const _TechnicianView();

  @override
  Widget build(BuildContext context) {
    final user = gFFI.userModel;
    return Column(
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: kEcocallGreen.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(et('tech.label'),
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: kEcocallGreen)),
              ),
              const Spacer(),
              CircleAvatar(
                radius: 13,
                backgroundColor: kEcocallGreen,
                child: Obx(() => Text(
                      user.displayNameOrUserName.isEmpty
                          ? '?'
                          : user.displayNameOrUserName[0].toUpperCase(),
                      style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          fontWeight: FontWeight.w600),
                    )),
              ),
              const SizedBox(width: 8),
              Obx(() => Text(user.displayNameOrUserName,
                  style: const TextStyle(fontSize: 14))),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => user.logOut(),
                child: Text(et('tech.logout')),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: ConnectionPage()),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final muted = (Theme.of(context).textTheme.titleLarge?.color ??
            Colors.black)
        .withOpacity(0.65);
    link(String label, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    color: kEcocallGreen,
                    decoration: TextDecoration.underline)),
          ),
        );
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: muted.withOpacity(0.2))),
      ),
      child: Row(
        children: [
          // gives way (ellipsis) rather than push the links off a narrow window
          Flexible(
            child: Text('© 2026 Ecocall. All rights reserved.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: muted)),
          ),
          link('www.ecocall.net', () => _open(_kSite)),
          const Spacer(),
          link(et('foot.privacy'), () => _open(_kPrivacy)),
          link(et('foot.about'), () => showEcocallAbout(context)),
          Obx(() => gFFI.userModel.isLogin
              ? const SizedBox.shrink()
              : link(et('foot.tech'), () => ecocallRequireLogin())),
        ],
      ),
    );
  }
}

/// About: product, version, the AGPL notice and source link, install / remove.
void showEcocallAbout(BuildContext context) async {
  final version = await bind.mainGetVersion();
  final installed = bind.mainIsInstalled();
  if (!context.mounted) return;
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Ecocall Helpdesk Remote'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(et('about.version', {'version': version})),
            const SizedBox(height: 12),
            const Text('© 2026 Ecocall. All rights reserved.'),
            const SizedBox(height: 12),
            // Upstream's About shows only its copyright line, so one short line is
            // enough here; the AGPL notice and source link are on the download page.
            InkWell(
              onTap: () => _open(_kSource),
              child: Text('พัฒนาต่อจาก RustDesk © Purslane Tech Pte. Ltd.',
                  style: TextStyle(
                      fontSize: 12,
                      color: (Theme.of(ctx).textTheme.titleLarge?.color ??
                              Colors.black)
                          .withOpacity(0.6))),
            ),
            const SizedBox(height: 16),
            Text(
                installed ? et('about.installed') : et('about.portable'),
                style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
      actions: [
        if (installed)
          TextButton(
            onPressed: () => _open('ms-settings:appsfeatures'),
            child: Text(et('about.remove')),
          )
        else
          TextButton(
            onPressed: () => _open(_kDownload),
            child: Text(et('about.install')),
          ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(et('about.close')),
        ),
      ],
    ),
  );
}
