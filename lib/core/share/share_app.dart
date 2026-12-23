import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_constants.dart';
import '../localization/l10n_extension.dart';

/// Opens the system share sheet with a localized invitation and the Play
/// Store link. The link carries UTM tags, so installs from shares show up as
/// their own source in Play Console (User acquisition > Acquisition reports).
Future<void> shareApp(
  BuildContext context, {
  String source = 'settings',
}) async {
  final box = context.findRenderObject() as RenderBox?;
  final url = AppConstants.playStoreShareUrl(source);
  await SharePlus.instance.share(
    ShareParams(
      text: context.l10n.shareAppMessage(url),
      subject: AppConstants.appName,
      // Required on iPad, where the sheet is a popover anchored to the button.
      sharePositionOrigin: box != null && box.hasSize
          ? box.localToGlobal(Offset.zero) & box.size
          : null,
    ),
  );
}
