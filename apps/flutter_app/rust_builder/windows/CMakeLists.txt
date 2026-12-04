# The Flutter tooling requires that developers have a version of Visual Studio
# installed that includes CMake 3.14 or later. You should not increase this
# version, as doing so will cause the plugin to fail to compile for some
# customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# Project-level configuration.
set(PROJECT_NAME "music_core")
project(${PROJECT_NAME} LANGUAGES CXX)

include("../cargokit/cmake/cargokit.cmake")

# Flutter links plugins through symlinks; resolve the crate against the real
# application path when the host project provides it.
if(NOT MUSIC_CORE_MANIFEST_DIR)
  get_filename_component(
    MUSIC_CORE_MANIFEST_DIR
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../../crates/music_core"
    ABSOLUTE
  )
endif()
apply_cargokit(${PROJECT_NAME} "${MUSIC_CORE_MANIFEST_DIR}" music_core "")

# List of absolute paths to libraries that should be bundled with the plugin.
# This list could contain prebuilt libraries, or libraries created by an
# external build triggered from this build file.
set(music_core_bundled_libraries
  "${${PROJECT_NAME}_cargokit_lib}"
  PARENT_SCOPE
)
