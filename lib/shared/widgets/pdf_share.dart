import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'toast.dart';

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

/// Writes raw PDF bytes (e.g. from the backend's official letterhead endpoint)
/// to a temporary file and opens the system PDF viewer / share sheet.
Future<void> saveAndSharePdfBytes(
  BuildContext context,
  Uint8List bytes, {
  required String fileName,
  String subject = 'CareSaath Prescription',
}) async {
  try {
    final dir = await getTemporaryDirectory();
    final safeName = fileName.endsWith('.pdf') ? fileName : '$fileName.pdf';
    final file = File('${dir.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);
    await sharePdfFile(file, subject: subject);
  } catch (e) {
    if (context.mounted) {
      AppToast.show(context, 'Could not open PDF. Please try again.',
          error: true);
    }
  }
}
