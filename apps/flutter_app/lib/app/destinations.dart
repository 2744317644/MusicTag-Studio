import 'package:flutter/material.dart';

class AppDestination {
  const AppDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.section = '',
  });

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String section;
}

const libraryDestinations = <AppDestination>[
  AppDestination(
    path: '/home',
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    section: 'Overview',
  ),
  AppDestination(
    path: '/library',
    label: 'All Songs',
    icon: Icons.library_music_outlined,
    selectedIcon: Icons.library_music_rounded,
    section: 'Collection',
  ),
  AppDestination(
    path: '/albums',
    label: 'Albums',
    icon: Icons.album_outlined,
    selectedIcon: Icons.album_rounded,
  ),
  AppDestination(
    path: '/artists',
    label: 'Artists',
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
  ),
  AppDestination(
    path: '/genres',
    label: 'Genres',
    icon: Icons.category_outlined,
    selectedIcon: Icons.category_rounded,
  ),
  AppDestination(
    path: '/folders',
    label: 'Folders',
    icon: Icons.folder_outlined,
    selectedIcon: Icons.folder_rounded,
  ),
  AppDestination(
    path: '/recently-added',
    label: 'Recently Added',
    icon: Icons.new_releases_outlined,
    selectedIcon: Icons.new_releases_rounded,
  ),
  AppDestination(
    path: '/recently-edited',
    label: 'Recently Edited',
    icon: Icons.edit_note_outlined,
    selectedIcon: Icons.edit_note_rounded,
  ),
  AppDestination(
    path: '/favorites',
    label: 'Favorites',
    icon: Icons.favorite_outline_rounded,
    selectedIcon: Icons.favorite_rounded,
  ),
  AppDestination(
    path: '/batch',
    label: 'Batch Edit',
    icon: Icons.playlist_add_check_outlined,
    selectedIcon: Icons.playlist_add_check_rounded,
    section: 'Tools',
  ),
  AppDestination(
    path: '/search',
    label: 'Search',
    icon: Icons.search_outlined,
    selectedIcon: Icons.search_rounded,
  ),
  AppDestination(
    path: '/settings',
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    section: 'System',
  ),
];

class MobileDestination {
  const MobileDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const mobileDestinations = <MobileDestination>[
  MobileDestination(
    path: '/home',
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
  ),
  MobileDestination(
    path: '/library',
    label: 'Library',
    icon: Icons.library_music_outlined,
    selectedIcon: Icons.library_music_rounded,
  ),
  MobileDestination(
    path: '/search',
    label: 'Search',
    icon: Icons.search_outlined,
    selectedIcon: Icons.search_rounded,
  ),
  MobileDestination(
    path: '/batch',
    label: 'Batch',
    icon: Icons.playlist_add_check_outlined,
    selectedIcon: Icons.playlist_add_check_rounded,
  ),
  MobileDestination(
    path: '/settings',
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
  ),
];

int mobileIndexForPath(String path) {
  if (path.startsWith('/home')) return 0;
  if (path.startsWith('/search')) return 2;
  if (path.startsWith('/batch')) return 3;
  if (path.startsWith('/settings')) return 4;
  return 1;
}
