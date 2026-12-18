cmake_minimum_required(VERSION 3.20)
# C is needed in addition to CXX because the phase-vocoder DSP
# (native_audio/gf_phase_vocoder.c) is a plain C source compiled into this lib.
project(dart_vst_host LANGUAGES C CXX)

# Build the VST host library for loading and controlling VST3 plugins.
# When consuming from Dart you will need to load
# libdart_vst_host.{so,dylib,dll} from your application.

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# Use the properly downloaded VST3 SDK
if(NOT DEFINED ENV{VST3_SDK_DIR})
  set(VST3_SDK_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../vst3sdk)
else()
  set(VST3_SDK_DIR $ENV{VST3_SDK_DIR})
endif()

if(NOT EXISTS ${VST3_SDK_DIR}/CMakeLists.txt)
  message(FATAL_ERROR "VST3 SDK not found at ${VST3_SDK_DIR}. Download it first.")
endif()

# Manually include VST3 sources - SDK requires CMake 3.25+ but we have 3.22
file(GLOB_RECURSE VST3_BASE_SOURCES 
  ${VST3_SDK_DIR}/base/source/*.cpp
  ${VST3_SDK_DIR}/pluginterfaces/base/*.cpp
  ${VST3_SDK_DIR}/pluginterfaces/vst/*.cpp
  ${VST3_SDK_DIR}/pluginterfaces/gui/*.cpp
)

# Add core VST SDK sources - avoid duplicates
file(GLOB VST3_SDK_SOURCES
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstbus.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstcomponent.cpp  
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstcomponentbase.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/vsteditcontroller.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstinitiids.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstnoteexpressiontypes.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstparameters.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstpresetfile.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/vstrepresentation.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/hostclasses.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/pluginterfacesupport.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/module.cpp
  ${VST3_SDK_DIR}/public.sdk/source/common/pluginview.cpp
  ${VST3_SDK_DIR}/public.sdk/source/common/commoniids.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/utility/stringconvert.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/utility/sampleaccurate.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/eventlist.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/parameterchanges.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/plugprovider.cpp
  ${VST3_SDK_DIR}/public.sdk/source/common/updatehandler.cpp
  ${VST3_SDK_DIR}/public.sdk/source/common/memorystream.cpp
  ${VST3_SDK_DIR}/base/thread/source/flock.cpp
  ${VST3_SDK_DIR}/base/thread/source/fcondition.cpp
  ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/connectionproxy.cpp
  ${VST3_SDK_DIR}/public.sdk/source/common/commonstringconvert.cpp
)

include_directories(
  ${VST3_SDK_DIR}
  ${VST3_SDK_DIR}/pluginterfaces
  ${VST3_SDK_DIR}/public.sdk/source
  ${VST3_SDK_DIR}/base/thread/include
  ${CMAKE_CURRENT_SOURCE_DIR}/include
  # gf_phase_vocoder.h lives in the native_audio module at the repo root,
  # four directories above this CMakeLists.
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio
)

# List source files. This library provides VST3 plugin hosting functionality.
# gfpa_dsp.cpp contains native DSP implementations for GFPA descriptor effects.
# audio_looper.cpp provides the PCM looper (dvh_alooper_* symbols) used by every
# real-time backend, and gf_phase_vocoder.c supplies the gf_pv_* pitch-shifting
# DSP that both gfpa_dsp.cpp and audio_looper.cpp call into. All three are
# platform-independent, so they live in the common source list.
set(VstSources
  src/dart_vst_host.cpp
  src/gfpa_dsp.cpp
  src/gfpa_riff.cpp
  src/gfpa_chip.cpp
  src/gfpa_graph.cpp
  src/audio_looper.cpp
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_phase_vocoder.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_fft.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_harmony.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_vocoder.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_pitch.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_autotune.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_amp.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_convolver.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_riff.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_chip.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_chip_fm.cpp
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_chip_sid.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_chip_dac.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_riff_samples.c
  ${CMAKE_CURRENT_SOURCE_DIR}/../../../../native_audio/gf_limiter.c
)

# Platform stubs: provide no-op fallbacks for symbols that are absent
# on non-Linux targets (JACK client entry points on macOS + Windows,
# plus Win32 editor-window stubs until we ship an HWND wrapper).
# Linux does not need this file — its jack backend provides everything.
if(NOT UNIX OR APPLE)
  list(APPEND VstSources src/dart_vst_host_platform_stubs.cpp)
endif()

add_library(dart_vst_host SHARED
  ${VstSources}
  ${VST3_BASE_SOURCES}
  ${VST3_SDK_SOURCES}
)

# Add platform-specific module files.
#
# The real-time audio backend splits across two files:
#   * Linux         → src/dart_vst_host_jack.cpp          (JACK / PipeWire)
#   * macOS/Windows → src/dart_vst_host_audio_desktop.cpp (miniaudio, backend
#                                                          auto-selected:
#                                                          CoreAudio on mac,
#                                                          WASAPI on Windows)
#
# Linux stays on JACK because PipeWire exposes a JACK server interface
# out of the box and gives us xrun reporting + lower latency than
# miniaudio's ALSA fallback. macOS and Windows share the miniaudio
# file because the code is nearly identical — only the miniaudio
# `ma_backend` selection differs, and that's automatic.
if(APPLE)
  target_sources(dart_vst_host PRIVATE
    src/dart_vst_host_audio_desktop.cpp
    src/dart_vst_host_editor_mac.mm
    ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/module_mac.mm
    ${VST3_SDK_DIR}/public.sdk/source/common/threadchecker_mac.mm
  )
elseif(UNIX)
  target_sources(dart_vst_host PRIVATE
    src/dart_vst_host_jack.cpp
    src/dart_vst_host_editor_linux.cpp
    ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/module_linux.cpp
    ${VST3_SDK_DIR}/public.sdk/source/common/threadchecker_linux.cpp
  )
  find_package(PkgConfig REQUIRED)
  pkg_check_modules(JACK REQUIRED jack)
  target_link_libraries(dart_vst_host ${JACK_LIBRARIES})
  target_include_directories(dart_vst_host PRIVATE ${JACK_INCLUDE_DIRS})
  # X11 for native plugin editor windows.
  find_package(X11 REQUIRED)
  target_link_libraries(dart_vst_host ${X11_LIBRARIES})
  target_include_directories(dart_vst_host PRIVATE ${X11_INCLUDE_DIR})
elseif(WIN32)
  target_sources(dart_vst_host PRIVATE
    src/dart_vst_host_audio_desktop.cpp
    ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/module_win32.cpp
    ${VST3_SDK_DIR}/public.sdk/source/common/threadchecker_win32.cpp
  )
  # miniaudio's WASAPI backend needs the Windows multimedia + COM libs.
  # It auto-includes the right headers, we just have to link the libs.
  target_link_libraries(dart_vst_host ole32 winmm ksuser avrt uuid)
endif()

target_compile_definitions(dart_vst_host PRIVATE 
  DART_VST_HOST_EXPORTS
  RELEASE=1
)

if(APPLE)
  find_library(COCOA_FRAMEWORK Cocoa)
  find_library(CARBON_FRAMEWORK Carbon)
  find_library(COREFOUNDATION_FRAMEWORK CoreFoundation)
  find_library(AUDIOTOOLBOX_FRAMEWORK AudioToolbox)
  target_link_libraries(dart_vst_host 
    ${COCOA_FRAMEWORK} 
    ${CARBON_FRAMEWORK}
    ${COREFOUNDATION_FRAMEWORK}
    ${AUDIOTOOLBOX_FRAMEWORK}
  )
  
  # Enable Objective-C++ for .mm files with ARC
  set_source_files_properties(
    src/dart_vst_host_editor_mac.mm
    ${VST3_SDK_DIR}/public.sdk/source/vst/hosting/module_mac.mm
    ${VST3_SDK_DIR}/public.sdk/source/common/threadchecker_mac.mm
    PROPERTIES COMPILE_FLAGS "-x objective-c++ -fobjc-arc"
  )
endif()