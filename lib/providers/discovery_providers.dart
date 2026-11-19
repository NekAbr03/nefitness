import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/services/provider_discovery_service.dart';

/// Клиент живого списка моделей провайдера.
final providerDiscoveryProvider = Provider<ProviderDiscoveryService>(
  (ref) => ProviderDiscoveryService(),
);
