import 'dart:io';

import 'package:share_plus/share_plus.dart';

/// Hands a locally generated PDF to the system's open/share sheet.
///
/// A raw `file://` URI passed to another app throws `FileUriExposedException`
/// on Android 7+. `share_plus` copies the file into its own cache folder and
/// grants a content URI through its FileProvider, so the receiving PDF viewer
/// can actually read it. This is the "download" step users see on device.
Future<void> sharePdfFile(File file, {String subject = 'PDF'}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf')],
      subject: subject,
      title: subject,
    ),
  );
}
