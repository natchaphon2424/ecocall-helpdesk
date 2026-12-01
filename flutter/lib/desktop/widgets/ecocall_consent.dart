// Ecocall fork: consent notice shown above the Accept button of an incoming connection.
import 'package:flutter/material.dart';

class EcocallConsentNotice extends StatelessWidget {
  const EcocallConsentNotice({Key? key}) : super(key: key);

  static const _th =
      'เมื่อกดยอมรับ เจ้าหน้าที่ Ecocall จะเห็นและควบคุมหน้าจอนี้ได้ '
      'การทำงานจะถูกบันทึกเป็นวิดีโอ (ไม่มีเสียง) เพื่อเป็นหลักฐาน '
      'คุณตัดการเชื่อมต่อได้ทุกเมื่อ';
  static const _en =
      'By accepting, Ecocall staff can see and control this screen. '
      'The session is recorded as video (no audio) as a work record. '
      'You can disconnect at any time.';

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.withOpacity(0.5)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_th, style: style),
          const SizedBox(height: 4),
          Text(_en, style: style?.copyWith(color: style.color?.withOpacity(0.7))),
        ],
      ),
    );
  }
}
