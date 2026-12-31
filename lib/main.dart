import 'package:discovery_noop/discovery_noop.dart';

import 'app_bootstrap.dart';

export 'app_bootstrap.dart' show themeNotifierProvider;

void main() async {
  await bootstrapRagaDlApp(
    discoveryFeature: const NoOpDiscoveryFeatureEntry(),
  );
}
