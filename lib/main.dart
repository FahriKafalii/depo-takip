import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/depo_takip_app.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    final interLicense = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Inter'], interLicense);
  });
  runApp(const ProviderScope(child: DepoTakipApp()));
}
