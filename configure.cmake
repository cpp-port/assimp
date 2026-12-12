include("${SETTINGS_FILE}")

if(PHASE STREQUAL "configure")
    file(MAKE_DIRECTORY "${BINARY_DIR}")
    set(override_file "${BINARY_DIR}/normalize-assimp.cmake")
    file(WRITE "${override_file}" [=[
function(_normalize_assimp)
    set_target_properties(assimp PROPERTIES
        OUTPUT_NAME assimp RUNTIME_OUTPUT_NAME assimp ARCHIVE_OUTPUT_NAME assimp
        PDB_NAME assimp PREFIX "" DEBUG_POSTFIX "" RELEASE_POSTFIX "" SUFFIX ".dll")
endfunction()
cmake_language(DEFER CALL _normalize_assimp)
]=])
    if(MSVC)
        set(zlib_import "${ASSIMP_ZLIB_ROOT}/library/zlib.lib")
    else()
        set(zlib_import "${ASSIMP_ZLIB_ROOT}/library/libzlib.dll.a")
    endif()
    set(args -G Ninja
        "-DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}"
        "-DCMAKE_INSTALL_PREFIX=${ASSIMP_INSTALL_DIR}"
        "-DCMAKE_PROJECT_Assimp_INCLUDE=${override_file}"
        -DBUILD_SHARED_LIBS=ON -DASSIMP_BUILD_TESTS=OFF
        -DASSIMP_BUILD_ASSIMP_TOOLS=OFF -DASSIMP_BUILD_SAMPLES=OFF
        -DASSIMP_WARNINGS_AS_ERRORS=OFF -DASSIMP_INSTALL=ON
        -DASSIMP_INSTALL_PDB=OFF -DASSIMP_BUILD_ZLIB=OFF
        -DASSIMP_BUILD_DRACO=OFF -DASSIMP_BUILD_USD_IMPORTER=OFF
        -DASSIMP_BUILD_VRML_IMPORTER=OFF -DASSIMP_BUILD_MINIZIP=ON
        -DASSIMP_IGNORE_GIT_HASH=ON
        "-DZLIB_INCLUDE_DIR=${ASSIMP_ZLIB_ROOT}/include"
        "-DZLIB_LIBRARY=${zlib_import}"
        "-DZLIB_LIBRARY_RELEASE=${zlib_import}"
        "-DZLIB_LIBRARY_DEBUG=${zlib_import}")
    foreach(name IN ITEMS CMAKE_C_COMPILER CMAKE_CXX_COMPILER CMAKE_RC_COMPILER CMAKE_MAKE_PROGRAM)
        if(${name})
            list(APPEND args "-D${name}=${${name}}")
        endif()
    endforeach()
    if(MSVC)
        list(APPEND args "-DCMAKE_C_FLAGS_DEBUG=/MDd /Zi /Ob0 /Od /RTC1"
            "-DCMAKE_CXX_FLAGS_DEBUG=/MDd /Zi /Ob0 /Od /RTC1"
            "-DCMAKE_SHARED_LINKER_FLAGS_DEBUG=/DEBUG"
            "-DCMAKE_C_FLAGS_RELEASE=/MD /O2 /Ob2 /DNDEBUG"
            "-DCMAKE_CXX_FLAGS_RELEASE=/MD /O2 /Ob2 /DNDEBUG")
    elseif(__REACTOS__)
        list(APPEND args "-DCMAKE_C_FLAGS=-D_WIN32_WINNT=0x0501"
            "-DCMAKE_CXX_FLAGS=-D_WIN32_WINNT=0x0501"
            "-DCMAKE_SHARED_LINKER_FLAGS=-static-libgcc -static-libstdc++")
    endif()
    execute_process(COMMAND "${CMAKE_COMMAND}" -S "${SOURCE_DIR}" -B "${BINARY_DIR}" ${args}
        COMMAND_ERROR_IS_FATAL ANY)
elseif(PHASE STREQUAL "build")
    execute_process(COMMAND "${CMAKE_COMMAND}" --build "${BINARY_DIR}" --parallel "${ASSIMP_JOBS}"
        COMMAND_ERROR_IS_FATAL ANY)
elseif(PHASE STREQUAL "install")
    execute_process(COMMAND "${CMAKE_COMMAND}" --install "${BINARY_DIR}"
        COMMAND_ERROR_IS_FATAL ANY)
    if(MSVC AND CMAKE_BUILD_TYPE STREQUAL "Debug")
        file(COPY_FILE "${BINARY_DIR}/bin/assimp.pdb" "${ASSIMP_INSTALL_DIR}/bin/assimp.pdb")
    endif()
else()
    message(FATAL_ERROR "Unknown PHASE: ${PHASE}")
endif()
