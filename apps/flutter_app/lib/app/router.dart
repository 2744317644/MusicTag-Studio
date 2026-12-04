import 'package:go_router/go_router.dart';

import '../features/batch/batch_page.dart';
import '../features/home/home_page.dart';
import '../features/library/collection_pages.dart';
import '../features/library/library_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_page.dart';
import 'shell.dart';

GoRouter createAppRouter({String initialLocation = '/home'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      ShellRoute(
        builder: (context, state, child) => AppShell(state: state, child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: '/library',
            builder: (context, state) => const LibraryPage(),
          ),
          GoRoute(
            path: '/albums',
            builder: (context, state) => const CollectionPlaceholderPage.albums(),
          ),
          GoRoute(
            path: '/artists',
            builder: (context, state) =>
                const CollectionPlaceholderPage.artists(),
          ),
          GoRoute(
            path: '/genres',
            builder: (context, state) => const CollectionPlaceholderPage.genres(),
          ),
          GoRoute(
            path: '/folders',
            builder: (context, state) =>
                const CollectionPlaceholderPage.folders(),
          ),
          GoRoute(
            path: '/recently-added',
            builder: (context, state) =>
                const CollectionPlaceholderPage.recentlyAdded(),
          ),
          GoRoute(
            path: '/recently-edited',
            builder: (context, state) =>
                const CollectionPlaceholderPage.recentlyEdited(),
          ),
          GoRoute(
            path: '/favorites',
            builder: (context, state) =>
                const CollectionPlaceholderPage.favorites(),
          ),
          GoRoute(
            path: '/batch',
            builder: (context, state) => const BatchPage(),
          ),
          GoRoute(
            path: '/search',
            builder: (context, state) => const SearchPage(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsPage(),
          ),
        ],
      ),
    ],
  );
}

final appRouter = createAppRouter();
