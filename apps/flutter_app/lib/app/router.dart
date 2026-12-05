import 'package:go_router/go_router.dart';

import '../features/batch/batch_page.dart';
import '../features/home/home_page.dart';
import '../features/library/collection_pages.dart';
import '../features/library/library_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_page.dart';
import '../features/tag_editor/tag_editor_page.dart';
import '../features/workspace/workspace_page.dart';
import 'shell.dart';

GoRouter createAppRouter({String initialLocation = '/workspace'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/workspace',
        builder: (context, state) => const WorkspacePage(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(state: state, child: child),
        routes: [
          GoRoute(path: '/home', builder: (context, state) => const HomePage()),
          GoRoute(
            path: '/library',
            builder: (context, state) => const LibraryPage(),
          ),
          GoRoute(
            path: '/albums',
            builder: (context, state) => const AlbumsPage(),
          ),
          GoRoute(
            path: '/albums/:albumId',
            builder: (context, state) => AlbumDetailPage(
              albumId: int.tryParse(state.pathParameters['albumId'] ?? '') ?? 0,
            ),
          ),
          GoRoute(
            path: '/artists',
            builder: (context, state) => const ArtistsPage(),
          ),
          GoRoute(
            path: '/genres',
            builder: (context, state) => const GenresPage(),
          ),
          GoRoute(
            path: '/folders',
            builder: (context, state) => const FoldersPage(),
          ),
          GoRoute(
            path: '/recently-added',
            builder: (context, state) => const RecentlyAddedPage(),
          ),
          GoRoute(
            path: '/recently-edited',
            builder: (context, state) => const RecentlyEditedPage(),
          ),
          GoRoute(
            path: '/favorites',
            builder: (context, state) => const FavoritesPage(),
          ),
          GoRoute(
            path: '/editor/:fileId',
            builder: (context, state) => TagEditorPage(
              fileId: int.tryParse(state.pathParameters['fileId'] ?? '') ?? 0,
            ),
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
