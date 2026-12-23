// Ecocall fork: the privacy notice (PDPA) model and dialog. Kept free of the Rust bridge
// (no common.dart / platform_model.dart) so `flutter test` can run it without a build.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class EcocallNotice {
  final String version, title, body, agree, accept, decline, fullUrl;
  const EcocallNotice(this.version, this.title, this.body, this.agree,
      this.accept, this.decline, this.fullUrl);

  factory EcocallNotice.fromJson(Map<String, dynamic> j) => EcocallNotice(
        j['version'] ?? kEcocallFallbackNotice.version,
        j['title'] ?? kEcocallFallbackNotice.title,
        j['body'] ?? kEcocallFallbackNotice.body,
        j['agree'] ?? kEcocallFallbackNotice.agree,
        j['accept'] ?? kEcocallFallbackNotice.accept,
        j['decline'] ?? kEcocallFallbackNotice.decline,
        j['full_url'] ?? kEcocallFallbackNotice.fullUrl,
      );

  Map<String, dynamic> toJson() => {
        'version': version,
        'title': title,
        'body': body,
        'agree': agree,
        'accept': accept,
        'decline': decline,
        'full_url': fullUrl,
      };
}

/// Only for a machine that has never reached our server; the server keeps a copy of this
/// version (notices/fallback-1.json) so an acceptance of it is still evidence.
const kEcocallFallbackNotice = EcocallNotice(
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

/// Returns true (accepted) or false (declined). It cannot be dismissed any other way:
/// no barrier tap, and Esc does nothing (it used to count as a decline).
class EcocallNoticeDialog extends StatefulWidget {
  final EcocallNotice n;
  const EcocallNoticeDialog(this.n, {Key? key}) : super(key: key);
  @override
  State<EcocallNoticeDialog> createState() => _EcocallNoticeDialogState();
}

class _EcocallNoticeDialogState extends State<EcocallNoticeDialog> {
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
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The scrollbar always shows, so a customer sees the notice goes on below (rights and contact are last).
              Flexible(
                child: ConstrainedBox(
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
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: () => launchUrl(Uri.parse(n.fullUrl)),
                child: Text(n.fullUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
                title: Text(n.agree, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(n.decline, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ElevatedButton(
              onPressed: _agree ? () => Navigator.of(context).pop(true) : null,
              child: Text(n.accept, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}
