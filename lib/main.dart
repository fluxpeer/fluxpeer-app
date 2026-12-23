// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';

import 'common/app_theme.dart';
import 'common/i18n.dart';
import 'home/home.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await GetStorage.init();
  Get.put(AppController()).applyThemeAtStartup();
  runApp(const FluxpeerApp());
}

class FluxpeerApp extends StatelessWidget {
  const FluxpeerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<AppController>();
    return GetMaterialApp(
      title: 'fluxpeer',
      debugShowCheckedModeBanner: false,
      theme: buildFluxpeerTheme(),
      translations: AppMessages(),
      locale: c.startupLocale,
      fallbackLocale: const Locale('en'),
      builder: (context, child) {
        final activeLocale = Get.locale ?? c.startupLocale;
        return Directionality(
          textDirection:
              isRtlLocale(activeLocale) ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HomeShell(),
    );
  }
}
