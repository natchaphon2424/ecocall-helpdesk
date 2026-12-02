// Ecocall fork: our home page. Customers see only their ID; technicians log in
// ("สำหรับเจ้าหน้าที่") and get the connect page. The upstream home page is left
// in place, unused, so upstream merges do not conflict.
import 'dart:async';
import 'dart:convert';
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
const _kLicense = 'https://www.gnu.org/licenses/agpl-3.0.html';
const _kAppInfo = 'https://helpdesk.ecocall.net/app.json';

/// Text that can change without a new build (contact line), from our server.
final _contact = ''.obs;
bool _appInfoLoaded = false;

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
    }
  } catch (_) {}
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
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final stopped = Get.isRegistered<RxBool>(tag: 'stop-service') &&
          Get.find<RxBool>(tag: 'stop-service').value;
      final status = stateGlobal.svcStatus.value;
      final String label;
      final Color dot;
      if (stopped) {
        label = 'บริการรีโมตปิดอยู่';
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
            const Text(
                'โปรแกรมนี้พัฒนาต่อจาก RustDesk (© Purslane Tech Pte. Ltd.) '
                'เผยแพร่ภายใต้สัญญาอนุญาต GNU AGPL-3.0 โดยไม่มีการรับประกันใด ๆ '
                'คุณแจกจ่ายต่อได้ตามเงื่อนไขของสัญญาอนุญาตนี้',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 16,
              children: [
                InkWell(
                  onTap: () => _open(_kLicense),
                  child: const Text('สัญญาอนุญาต AGPL-3.0',
                      style: TextStyle(
                          fontSize: 13,
                          color: kEcocallGreen,
                          decoration: TextDecoration.underline)),
                ),
                InkWell(
                  onTap: () => _open(_kSource),
                  child: const Text('ซอร์สโค้ด',
                      style: TextStyle(
                          fontSize: 13,
                          color: kEcocallGreen,
                          decoration: TextDecoration.underline)),
                ),
              ],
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
