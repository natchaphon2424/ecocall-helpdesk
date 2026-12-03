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

import '../utils/http_service.dart' as http;
import 'ecocall.dart';

const kEcocallGreen = Color(0xFF0E7A4F);
const _kSite = 'https://www.ecocall.net';
const _kPrivacy = 'https://download.ecocall.net/privacy';
const _kDownload = 'https://download.ecocall.net/';
// Points at the public repository; kept on our domain so it can move.
const _kSource = 'https://download.ecocall.net/source';
const _kAppInfo = 'https://helpdesk.ecocall.net/app.json';

/// Text that can change without a new build (contact line), from our server.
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
      final latest = j['latest'];
      if (latest is Map<String, dynamic> &&
          (latest['build'] is int) &&
          latest['build'] > _localBuild()) {
        _update.value = latest;
      }
    }
  } catch (_) {}
}

/// Installed copies download the MSI, check its SHA-256 against app.json and
/// hand it to msiexec (which asks for admin rights itself). Portable copies
/// are sent to the download page.
Future<void> _runUpdate(Map<String, dynamic> info) async {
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
      throw 'ไฟล์ไม่ตรงกับที่ server ระบุ';
    }
    await Process.start('msiexec', ['/i', msi.path, '/passive', '/norestart'],
        mode: ProcessStartMode.detached);
  } catch (e) {
    showToast('อัปเดตไม่สำเร็จ: $e');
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
                    ? 'มีโปรแกรมรุ่นใหม่'
                    : 'มีโปรแกรมรุ่นใหม่: $notes',
                style: const TextStyle(fontSize: 14),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kEcocallGreen),
              onPressed: _updating.value ? null : () => _runUpdate(info),
              child: Text(_updating.value ? 'กำลังดาวน์โหลด...' : 'อัปเดต',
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
    _loadAppInfo();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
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
    );
  }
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
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('หมายเลขของเครื่องนี้',
                style: TextStyle(fontSize: 17, color: muted)),
            const SizedBox(height: 18),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: model.serverId,
              builder: (_, v, __) => Container(
                padding: const EdgeInsets.fromLTRB(30, 14, 16, 14),
                decoration: BoxDecoration(
                  color: kEcocallGreen.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SelectableText(
                      v.text.isEmpty ? '...' : _groupId(v.text),
                      style: TextStyle(
                          fontSize: 52,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: text,
                          fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                    const SizedBox(width: 16),
                    Tooltip(
                      message: 'คัดลอกหมายเลข',
                      child: Material(
                        color: kEcocallGreen,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            Clipboard.setData(
                                ClipboardData(text: model.serverId.text));
                            showToast('คัดลอกแล้ว');
                          },
                          child: const SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(Icons.copy_rounded,
                                color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'แจ้งหมายเลขนี้กับเจ้าหน้าที่ Ecocall\nเพื่อรับบริการ Remote Service',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, height: 1.5, color: text),
            ),
            const SizedBox(height: 18),
            const _StatusPill(),
            Obx(() => _contact.value.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(_contact.value,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, color: muted)),
                  )),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatefulWidget {
  const _StatusPill();

  @override
  State<_StatusPill> createState() => _StatusPillState();
}

class _StatusPillState extends State<_StatusPill> {
  Timer? _timer;
  // Opening the program turns remote support on (the window is the on/off switch, see
  // ecocall_brand.rs). If it is off anyway (e.g. an old installer removed it), set it up
  // again once; Windows asks for admin rights.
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
      final stopped = _stopped();
      final status = stateGlobal.svcStatus.value;
      final String label;
      final Color dot;
      if (stopped) {
        label = 'กำลังเตรียมระบบ (ถ้า Windows ถาม ให้กด Yes)';
        dot = Colors.orange;
      } else if (status == SvcStatus.ready) {
        label = 'พร้อมรับการเชื่อมต่อ';
        dot = const Color(0xFF13945E);
      } else if (status == SvcStatus.connecting) {
        label = 'กำลังเชื่อมต่อ server...';
        dot = Colors.amber;
      } else {
        label = 'ยังไม่พร้อม ตรวจสอบอินเทอร์เน็ต';
        dot = Colors.red;
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: dot.withOpacity(0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(label,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            if (stopped) ...[
              const SizedBox(width: 6),
              TextButton(
                onPressed: () => start_service(true),
                child: const Text('ลองอีกครั้ง'),
              ),
            ],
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
                child: const Text('เจ้าหน้าที่',
                    style: TextStyle(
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
                child: const Text('ออกจากระบบ'),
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
          Text('© 2026 Ecocall. All rights reserved.',
              style: TextStyle(fontSize: 13, color: muted)),
          link('www.ecocall.net', () => _open(_kSite)),
          const Spacer(),
          link('ความเป็นส่วนตัว', () => _open(_kPrivacy)),
          link('เกี่ยวกับ', () => showEcocallAbout(context)),
          Obx(() => gFFI.userModel.isLogin
              ? const SizedBox.shrink()
              : link('สำหรับเจ้าหน้าที่', () => ecocallRequireLogin())),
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
            Text('รุ่น $version'),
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
                installed
                    ? 'ติดตั้งในเครื่องนี้แล้ว ถอดออกได้ที่ Windows Settings › Apps'
                    : 'ตอนนี้เปิดใช้แบบไม่ติดตั้ง ถ้าต้องการให้เจ้าหน้าที่ช่วยได้ครบ '
                        '(เช่น หน้าต่างขอสิทธิ์ admin หรือหลังรีสตาร์ทเครื่อง) ให้ติดตั้งในเครื่อง',
                style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
      actions: [
        if (installed)
          TextButton(
            onPressed: () => _open('ms-settings:appsfeatures'),
            child: const Text('ถอดออกจากเครื่องนี้'),
          )
        else
          TextButton(
            onPressed: () => _open(_kDownload),
            child: const Text('ติดตั้งในเครื่องนี้'),
          ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('ปิด'),
        ),
      ],
    ),
  );
}
