// Ecocall fork: request card shown above the Accept button of an incoming connection.
import 'package:flutter/material.dart';

const kEcocallAccent = Color(0xFF0E7A4F);

class EcocallConsentNotice extends StatelessWidget {
  /// The technician's account name as the client sent it.
  final String name;
  const EcocallConsentNotice({Key? key, this.name = ''}) : super(key: key);

  static const _th =
      'เมื่อกดอนุญาต เจ้าหน้าที่จะเห็นและควบคุมหน้าจอเพื่อตรวจเช็คระบบ '
      'มีการบันทึกวิดีโอการทำงาน (ไม่มีเสียง) และรายการไฟล์ที่รับส่ง '
      'ตามประกาศความเป็นส่วนตัวที่คุณยินยอมไว้ คุณกดยุติการเชื่อมต่อได้ทุกเมื่อ';
  static const _en =
      'By allowing, Ecocall staff can see and control this screen. The session is '
      'recorded as video (no audio) together with a list of transferred files. '
      'You can disconnect at any time.';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.titleLarge?.color ?? Colors.black;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kEcocallAccent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('เจ้าหน้าที่ Ecocall ขอเชื่อมต่อเครื่องของคุณ',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w600, color: text)),
          if (name.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text.rich(TextSpan(
              style: TextStyle(fontSize: 14, color: text.withOpacity(0.75)),
              children: [
                const TextSpan(text: 'ชื่อเจ้าหน้าที่: '),
                TextSpan(
                    text: name,
                    style: TextStyle(
                        fontWeight: FontWeight.w600, color: text)),
              ],
            )),
          ],
          const SizedBox(height: 8),
          Text(_th,
              style: TextStyle(
                  fontSize: 13, height: 1.45, color: text.withOpacity(0.85))),
          const SizedBox(height: 4),
          Text(_en,
              style: TextStyle(fontSize: 11, color: text.withOpacity(0.6))),
        ],
      ),
    );
  }
}
