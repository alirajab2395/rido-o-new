import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// In-app update check via Google Drive (no sign-in needed).
///
/// Flow (Aji's request, 9 Dec 2026 — "Jab naya APK aaye to installed
/// app pe update ka option aa jaye"):
/// 1. Each new build: upload the new APK to the "Rido-O Updates" Drive
///    folder IN PLACE (same file ID) and bump `versionCode` in the
///    folder's version.json.
/// 2. On app open, the splash screen fetches version.json (public link).
/// 3. If its versionCode is newer than this build's, show an Update
///    dialog. Tapping Update opens the Drive download link in the
///    external browser — the APK is ~58 MB, so Google shows a
///    virus-scan warning page; the user taps Download anyway there and
///    installs the APK. The direct link cannot be downloaded in-app.
/// 4. The currently installed build (v1.0.0+1) has NO checker: the
///    update prompt only works from the first APK that contains this
///    code, installed manually once.
///
/// Silent failure: any network/parse error returns null and the app
/// just opens normally — the check must never block the app.
class UpdateInfo {
  const UpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.apkFileId,
  });

  final int versionCode;
  final String versionName;
  final String apkFileId;
}

class UpdateService {
  /// "Rido-O Updates" Drive folder, version.json (anyone with the link).
  static const String versionFileId =
      '1wM1Zl-LUfQRFl5GUAsEuuoViIFFGFI2z';
  static const String _versionUrl =
      'https://drive.google.com/uc?export=download&id=$versionFileId';

  /// Direct Drive download link for the APK. Opened in the external
  /// browser (not in-app): Google shows a virus-scan warning page for
  /// the ~58 MB file and the user taps Download anyway there.
  static String apkDownloadUrl(String apkFileId) =>
      'https://drive.google.com/uc?export=download&id=$apkFileId';

  static Future<UpdateInfo?> checkForUpdate({
    required int currentVersionCode,
  }) async {
    try {
      final res = await http
          .get(Uri.parse(_versionUrl))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final remoteCode = data['versionCode'];
      if (remoteCode is! int) return null;
      if (remoteCode <= currentVersionCode) return null;
      return UpdateInfo(
        versionCode: remoteCode,
        versionName: (data['versionName'] as String?) ?? '$remoteCode',
        apkFileId: (data['apkFileId'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<bool> openApkDownload(String apkFileId) async {
    final uri = Uri.parse(apkDownloadUrl(apkFileId));
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    UpdateInfo info,
  ) async {
    if (info.apkFileId.isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog(
        title: Text('New version available (v${info.versionName})'),
        content: Text(
          'Rido-O version ${info.versionName} aa gaya hai. Update karne '
          'ke liye Update dabayein — Drive ka download page khulega, '
          'wahan se APK download karke install kar lein.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await openApkDownload(info.apkFileId);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }
}
