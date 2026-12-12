cmake_minimum_required(VERSION 3.24)
project(assimp_external LANGUAGES C CXX)
include(ExternalProject)
include(ProcessorCount)

if(NOT WIN32 OR CMAKE_CONFIGURATION_TYPES)
    message(FATAL_ERROR "Use Windows with a single-configuration generator (Ninja) and separate Debug/Release directories")
endif()
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "assimp configuration" FORCE)
endif()
if(NOT CMAKE_BUILD_TYPE MATCHES "^(Debug|Release|RelWithDebInfo|MinSizeRel)$")
    message(FATAL_ERROR "Unsupported CMAKE_BUILD_TYPE: ${CMAKE_BUILD_TYPE}")
endif()

option(__REACTOS__ "Target Windows XP/ReactOS" OFF)
if(__REACTOS__)
    if(NOT MINGW OR NOT CMAKE_SIZEOF_VOID_P EQUAL 4)
        message(FATAL_ERROR "XP requires 32-bit MinGW targeting MSVCRT, without UCRT")
    endif()
    include(CheckCSourceCompiles)
    check_c_source_compiles("#include <_mingw.h>\n#ifdef _UCRT\n#error UCRT is unavailable on XP\n#endif\nint main(void) { return 0; }" ASSIMP_XP_MSVCRT_TOOLCHAIN)
    if(NOT ASSIMP_XP_MSVCRT_TOOLCHAIN)
        message(FATAL_ERROR "The XP toolchain must use MSVCRT, not UCRT")
    endif()
    set(profile xp)
else()
    if(NOT MSVC AND NOT MINGW)
        message(FATAL_ERROR "Supported Windows compilers: MSVC and MinGW")
    endif()
    set(profile windows)
endif()

set(ASSIMP_VERSION "6.0.6" CACHE STRING "Pinned assimp release")
set(ASSIMP_SHA256 "" CACHE STRING "SHA256 for a custom release")
set(ASSIMP_URL "" CACHE STRING "Optional archive URL or local file")
set(ASSIMP_SOURCE_DIR "" CACHE PATH "Optional existing unmodified sources")
set(ASSIMP_INSTALL_DIR "${CMAKE_CURRENT_BINARY_DIR}/install" CACHE PATH "Installed assimp SDK")

ProcessorCount(default_jobs)
if(NOT default_jobs)
    set(default_jobs 4)
endif()
if(DEFINED ENV{CMAKE_BUILD_PARALLEL_LEVEL} AND NOT "$ENV{CMAKE_BUILD_PARALLEL_LEVEL}" STREQUAL "")
    set(default_jobs "$ENV{CMAKE_BUILD_PARALLEL_LEVEL}")
endif()
set(ASSIMP_JOBS "${default_jobs}" CACHE STRING "Parallel build jobs")
if(NOT ASSIMP_JOBS MATCHES "^[1-9][0-9]*$")
    message(FATAL_ERROR "ASSIMP_JOBS must be positive")
endif()

get_filename_component(ASSIMP_INSTALL_DIR "${ASSIMP_INSTALL_DIR}" ABSOLUTE)

set(hash_6.0.6 5f7ed412b76575621df0525a762b31da5874afff352b3a890c6308db4ac7204c)
if(ASSIMP_SHA256)
    set(archive_hash "${ASSIMP_SHA256}")
else()
    set(archive_hash "${hash_${ASSIMP_VERSION}}")
endif()
if(NOT archive_hash AND NOT ASSIMP_SOURCE_DIR)
    message(FATAL_ERROR "Supply ASSIMP_SHA256 for unlisted releases")
endif()

if(CMAKE_CXX_COMPILER_ARCHITECTURE_ID STREQUAL "ARM64")
    set(target_arch arm64)
elseif(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(target_arch x64)
else()
    set(target_arch Win32)
endif()

if(MSVC)
    set(toolchain_name msvc)
else()
    set(toolchain_name mingw)
endif()

get_filename_component(default_external_root
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../../operating_system/external_build" ABSOLUTE)
set(EXTERNAL_BUILD_ROOT "${default_external_root}" CACHE PATH "Shared external_build root")
get_filename_component(EXTERNAL_BUILD_ROOT "${EXTERNAL_BUILD_ROOT}" ABSOLUTE)

set(build_root "${EXTERNAL_BUILD_ROOT}/.build/assimp/${toolchain_name}/${target_arch}/${CMAKE_BUILD_TYPE}/formula")
if(DEFINED EXTERNAL_BUILD_HEADER_STORAGE_ROOT)
    set(storage_root "${EXTERNAL_BUILD_HEADER_STORAGE_ROOT}")
else()
    get_filename_component(storage_root
        "${CMAKE_CURRENT_SOURCE_DIR}/../../../../operating_system/storage-windows" ABSOLUTE)
endif()
set(ASSIMP_ZLIB_ROOT "${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}" CACHE PATH "Matching staged zlib SDK")
if(MSVC)
    set(zlib_import "${ASSIMP_ZLIB_ROOT}/library/zlib.lib")
else()
    set(zlib_import "${ASSIMP_ZLIB_ROOT}/library/libzlib.dll.a")
endif()
if(NOT EXISTS "${ASSIMP_ZLIB_ROOT}/include/zlib.h" OR NOT EXISTS "${zlib_import}")
    message(FATAL_ERROR "MISSING_DEPENDENCY:zlib: build/install port/base/zlib for ${target_arch} ${CMAKE_BUILD_TYPE} first")
endif()
if(NOT TARGET ZLIB::ZLIB)
    add_library(assimp_zlib SHARED IMPORTED GLOBAL)
    set_target_properties(assimp_zlib PROPERTIES
        IMPORTED_IMPLIB "${zlib_import}"
        IMPORTED_LOCATION "${ASSIMP_ZLIB_ROOT}/binary/zlib.dll"
        INTERFACE_INCLUDE_DIRECTORIES "${ASSIMP_ZLIB_ROOT}/include")
    add_library(ZLIB::ZLIB ALIAS assimp_zlib)
endif()

set(settings "${CMAKE_CURRENT_BINARY_DIR}/assimp-settings.cmake")
set(settings_content "# Generated assimp settings\n")
foreach(name IN ITEMS CMAKE_C_COMPILER CMAKE_CXX_COMPILER CMAKE_RC_COMPILER CMAKE_MAKE_PROGRAM
        CMAKE_SIZEOF_VOID_P CMAKE_CXX_COMPILER_ARCHITECTURE_ID CMAKE_BUILD_TYPE
        MSVC MINGW __REACTOS__ ASSIMP_VERSION ASSIMP_INSTALL_DIR ASSIMP_JOBS ASSIMP_ZLIB_ROOT)
    string(APPEND settings_content "set(${name} [==[${${name}}]==])\n")
endforeach()
file(CONFIGURE OUTPUT "${settings}" CONTENT "${settings_content}" @ONLY)

if(ASSIMP_SOURCE_DIR)
    if(NOT EXISTS "${ASSIMP_SOURCE_DIR}/CMakeLists.txt" OR NOT EXISTS "${ASSIMP_SOURCE_DIR}/include/assimp/Importer.hpp")
        message(FATAL_ERROR "ASSIMP_SOURCE_DIR must contain assimp sources")
    endif()
    set(source_arguments SOURCE_DIR "${ASSIMP_SOURCE_DIR}" DOWNLOAD_COMMAND "")
else()
    if(ASSIMP_URL)
        set(download_url "${ASSIMP_URL}")
    else()
        set(download_url "https://github.com/assimp/assimp/archive/refs/tags/v${ASSIMP_VERSION}.tar.gz")
    endif()
    set(source_arguments
        SOURCE_DIR "${EXTERNAL_BUILD_ROOT}/assimp"
        DOWNLOAD_DIR "${EXTERNAL_BUILD_ROOT}/.downloads/assimp"
        DOWNLOAD_COMMAND "${CMAKE_COMMAND}"
            "-DSOURCE_DIR=<SOURCE_DIR>"
            "-DARCHIVE_FILE=${EXTERNAL_BUILD_ROOT}/.downloads/assimp/assimp-${ASSIMP_VERSION}.tar.gz"
            "-DARCHIVE_URL=${download_url}" "-DARCHIVE_SHA256=${archive_hash}"
            -P "${CMAKE_CURRENT_SOURCE_DIR}/prepare-source.cmake")
endif()

file(MAKE_DIRECTORY "${ASSIMP_INSTALL_DIR}/include")
if(MSVC)
    set(implib "${ASSIMP_INSTALL_DIR}/lib/assimp.lib")
else()
    set(implib "${ASSIMP_INSTALL_DIR}/lib/libassimp.dll.a")
endif()
set(dll "${ASSIMP_INSTALL_DIR}/bin/assimp.dll")

add_library(assimp SHARED IMPORTED GLOBAL)
set_target_properties(assimp PROPERTIES
    IMPORTED_IMPLIB "${implib}"
    IMPORTED_LOCATION "${dll}"
    INTERFACE_INCLUDE_DIRECTORIES "${ASSIMP_INSTALL_DIR}/include"
    IMPORTED_NO_SYSTEM TRUE)
add_library(assimp::assimp ALIAS assimp)
set_property(TARGET assimp APPEND PROPERTY INTERFACE_LINK_LIBRARIES ZLIB::ZLIB)

ExternalProject_Add(assimp_build ${source_arguments}
    PREFIX "${build_root}"
    BINARY_DIR "${build_root}/build"
    CONFIGURE_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DSOURCE_DIR=<SOURCE_DIR>" "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=configure
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    BUILD_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=build
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    INSTALL_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=install
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    BUILD_BYPRODUCTS "${implib}" "${dll}"
    LOG_DOWNLOAD ON LOG_CONFIGURE ON LOG_BUILD ON LOG_INSTALL ON LOG_OUTPUT_ON_FAILURE ON)

ExternalProject_Add_StepDependencies(assimp_build configure "${settings}"
    "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake")

include("${CMAKE_CURRENT_SOURCE_DIR}/stage-headers.cmake")
external_build_stage_headers(assimp_build "${ASSIMP_INSTALL_DIR}")

ExternalProject_Add_Step(assimp_build stage_outputs
    COMMAND "${CMAKE_COMMAND}"
        "-DSDK_DIR=${ASSIMP_INSTALL_DIR}"
        "-DSTORAGE_PROFILE_DIR=${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}"
        "-DMSVC=${MSVC}"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/stage-outputs.cmake"
    DEPENDEES install
    ALWAYS TRUE
    COMMENT "Staging assimp outputs into ${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}")

add_dependencies(assimp assimp_build)
message(STATUS "assimp ${ASSIMP_VERSION}: ${profile}, ${target_arch}, ${CMAKE_BUILD_TYPE}, install=${ASSIMP_INSTALL_DIR}")
