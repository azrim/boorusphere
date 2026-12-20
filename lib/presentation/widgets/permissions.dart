import 'dart:async';

import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/glass_dialog.dart';
import 'package:boorusphere/presentation/widgets/motion/app_dialog.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

Future<void>? showSystemAppSettingsDialog({
  required BuildContext context,
  required String title,
  required String reason,
  IconData icon = Icons.security,
}) {
  return showAppDialog(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: Text(title),
      icon: Icon(icon),
      content: Text(reason),
      actions: [
        TextButton(
          onPressed: () {
            context.navigator.pop();
          },
          child: Text(context.t.cancel),
        ),
        FilledButton(
          onPressed: () {
            context.navigator.pop();
            unawaited(openAppSettings());
          },
          child: Text(context.t.openSettings),
        ),
      ],
    ),
  );
}
