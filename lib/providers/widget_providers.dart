import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/services/widget_service.dart';
import 'app_providers.dart';

final widgetServiceProvider = Provider<WidgetService>(
  (ref) => WidgetService(ref.watch(appDatabaseProvider)),
);
