// Ecocall fork: request card shown above the Accept button of an incoming connection.
// Kept short: the window is narrow and the Accept / Cancel buttons must stay visible.
import 'package:flutter/material.dart';

const kEcocallAccent = Color(0xFF0E7A4F);

/// Customers get no permission buttons in this window: Ecocall decides what a session may do.
const kEcocallShowPrivileges = false;

class EcocallConsentNotice extends StatelessWidget {
  /// The technician's account name as the client sent it.
  final String name;
  const EcocallConsentNotice({Key? key, this.name = ''}) : super(key: key);

  static const _th =
      'เจ้าหน้าที่จะเห็นและควบคุมหน้าจอเพื่อแก้ปัญหา และรับ-ส่งไฟล์ได้ '
      'คุณกด “หยุดการรีโมท” ได้ทุกเมื่อ';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.titleLarge?.color ?? Colors.black;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kEcocallAccent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Account names may be up to 60 characters; never let one push the Accept button off the window.
          Text.rich(
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            TextSpan(
              style: TextStyle(fontSize: 14, color: text),
              children: [
                const TextSpan(text: 'เจ้าหน้าที่ Ecocall '),
                if (name.isNotEmpty)
                  TextSpan(
                      text: name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                const TextSpan(text: ' ขอเชื่อมต่อเครื่องของคุณ'),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(_th,
              style: TextStyle(
                  fontSize: 12, height: 1.4, color: text.withOpacity(0.8))),
        ],
      ),
    );
  }
}
