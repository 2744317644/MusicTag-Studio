import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library_repository.dart';
import 'online_metadata.dart';

final onlineHttpClientProvider = Provider<OnlineHttpClient>(
  (ref) => DioOnlineHttpClient(),
);

/// Builds the provider client lazily once the library database location exists.
/// The SQLite-backed cache is shared with the rest of the library.
final onlineMetadataServiceProvider = FutureProvider<OnlineMetadataService>((
  ref,
) async {
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return MusicBrainzMetadataService(
    ref.watch(onlineHttpClientProvider),
    RepositoryOnlineCache(repository),
  );
});
