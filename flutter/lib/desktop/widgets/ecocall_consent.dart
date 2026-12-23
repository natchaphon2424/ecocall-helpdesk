// Ecocall fork: request card shown above the Accept button of an incoming connection.
// Kept short: the window is narrow and the Accept / Cancel buttons must stay visible.
import 'package:flutter/material.dart';

import '../../ecocall/texts.dart';
export '../../ecocall/texts.dart' show et, ecocallUseTexts, kEcocallTextsOption;

const kEcocallAccent = Color(0xFF0E7A4F);

/// Customers get no permission buttons in this window: Ecocall decides what a session may do.
const kEcocallShowPrivileges = false;

class EcocallConsentNotice extends StatelessWidget {
  /// The technician's account name as the client sent it.
  final String name;
  const EcocallConsentNotice({Key? key, this.name = ''}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.titleLarge?.color ?? Colors.black;
    // ask.title has one {name}, shown bold
    final parts = et('ask.title').split('{name}');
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
                TextSpan(text: parts.first),
                if (name.isNotEmpty)
                  TextSpan(
                      text: name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: parts.skip(1).join()),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(et('ask.body'),
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12, height: 1.4, color: text.withOpacity(0.8))),
        ],
      ),
    );
  }
}
