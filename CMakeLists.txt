cmake_minimum_required(VERSION 3.25)

project(
  NightCoopIDriveWithYou
  VERSION 0.4.4
  DESCRIPTION "NightCoop shared driver seat and remote driving bridge"
  LANGUAGES CXX
)

if(PROJECT_SOURCE_DIR STREQUAL PROJECT_BINARY_DIR)
  message(FATAL_ERROR "In-source builds are not allowed. Use a build directory.")
endif()

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

option(IDWY_BUILD_PLUGIN "Build the RED4ext plugin" ON)

if(IDWY_BUILD_PLUGIN)
  if(NOT WIN32)
    message(FATAL_ERROR "The plugin targets Windows. Configure with cmake/toolchain-mingw64.cmake on Linux.")
  endif()

  # RED4ext.SDK uses Windows-style include casing (Windows.h, RED4ext/rtti).
  # MinGW on a case-sensitive filesystem needs these small forwarders.
  if(MINGW)
    include_directories(BEFORE "${CMAKE_CURRENT_SOURCE_DIR}/cmake/mingw-include")
  endif()

  include(FetchContent)
  set(RED4EXT_HEADER_ONLY OFF CACHE BOOL "" FORCE)
  # RED4ext.SDK commit pinned by the 2.5-era Immersive Driving build.
  # Set FETCHCONTENT_SOURCE_DIR_RED4EXT_SDK to use a local checkout.
  FetchContent_Declare(
    RED4ext_SDK
    URL https://github.com/wopss/RED4ext.SDK/archive/5246e659d783e5834cc08a90e56c8932c9ed3449.zip
    URL_HASH SHA256=ce3c7aa586186ca04bb568db062ef4701210a58d7b59774d35b450b01223ccee
    DOWNLOAD_EXTRACT_TIMESTAMP ON
  )
  FetchContent_MakeAvailable(RED4ext_SDK)

  if(MINGW AND TARGET RED4ext.SDK)
    target_compile_options(RED4ext.SDK PRIVATE
      "-include" "${CMAKE_CURRENT_SOURCE_DIR}/src/plugin/src/PreInclude.h")

    # MinGW's WRL implementation lacks the Event wrapper used only by the
    # GPU helper sources. This plugin does not use those helpers.
    get_target_property(_red4ext_sources RED4ext.SDK SOURCES)
    if(_red4ext_sources)
      list(FILTER _red4ext_sources EXCLUDE REGEX "/src/GpuApi/")
      set_target_properties(RED4ext.SDK PROPERTIES SOURCES "${_red4ext_sources}")
    endif()
  endif()

  add_library(
    NightCoopIDriveWithYou
    SHARED
    src/plugin/src/InputHook.cpp
    src/plugin/src/InputHook.h
    src/plugin/src/Log.h
    src/plugin/src/HandoverHook.cpp
    src/plugin/src/HandoverHook.h
    src/plugin/src/Main.cpp
    src/plugin/src/Natives.cpp
    src/plugin/src/Natives.h
    src/plugin/src/Plugin.h
    src/plugin/src/PreInclude.h
    src/plugin/src/State.cpp
    src/plugin/src/State.h
  )

  target_include_directories(NightCoopIDriveWithYou PRIVATE src/plugin/src)
  target_compile_definitions(NightCoopIDriveWithYou PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(NightCoopIDriveWithYou PRIVATE RED4ext::SDK)

  if(MSVC)
    target_compile_options(NightCoopIDriveWithYou PRIVATE /W4 /permissive- /utf-8 /Zc:__cplusplus /MP)
  elseif(MINGW)
    # Keep libgcc, libstdc++ and winpthread out of the game folder.
    target_link_options(NightCoopIDriveWithYou PRIVATE -static)
  endif()

  set_target_properties(NightCoopIDriveWithYou PROPERTIES
    OUTPUT_NAME "NightCoopIDriveWithYou"
    PREFIX ""
    SUFFIX ".dll"
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
  )

  install(TARGETS NightCoopIDriveWithYou
          RUNTIME DESTINATION red4ext/plugins/NightCoopIDriveWithYou)
endif()
