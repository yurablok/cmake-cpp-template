# CMake Utils
# https://github.com/yurablok/cmake-cpp-template
#
# History:
# v0.20     2026-Dec-11    `init_project` must be called before the main `project()`.
#                          Set CMP0091 to NEW, the MSVC /MD flag is CMP0091-aware.
#                          Separate /fsanitize per item for MSVC.
#                          Added `check_file_arch`.
# v0.19.2   2026-Dec-03    Fixed `add_metainfo` (`CMAKE_MATCH__` & `MODULE_LIBRARY`).
# v0.19.1   2026-Nov-26    Added `file_write_changes`.
#                          Fixed `.clangd` compilation database path.
# v0.19     2026-Sep-20    Added `sanitize` support (GCC, Clang, MSVC; but no ClangCL yet).
#                          Added macOS `.app` bundle (Info.plist) generation in `add_metainfo`.
# v0.18     2026-Jul-05    Added `get_target_cxx_standard` and expanded generating metainfo.
# v0.17     2026-Jun-11    Added explicit `-gdwarf-4` for GCC [4.7, 5.0).
#                          Fixed `dump_syms_and_strip` for libs.
# v0.16     2026-Apr-13    Expanded generating metainfo.
# v0.15     2025-Dec-08    Fixed preserving the "sccsid" section when using MSVC.
# v0.14     2025-Nov-17    Added `get_target_output_name`.
# v0.13     2025-Jul-07    Changed `breakpad_dump_and_strip` to `dump_syms_and_strip`.
#                          Changed `copy_release_binary_to_workdir` to `copy_release_binary`.
# v0.12     2025-May-23    Added `CMAKE_CXX_STANDARD_AVAILABLE`.
# v0.11     2025-Apr-21    Added ' ' prefix into target names in `launch.vs.json`.
# v0.10     2024-Dec-27    Added `add_metainfo`.
#                          Added `copy_release_binary_to_workdir` instead of
#                            `copy_release_app_to_workdir` & `copy_release_lib_to_workdir`.
# v0.9      2024-Sep-23    Added `recursive` parameter to `fetch_git`.
# v0.8      2024-May-01    Added flags `-fvisibility=hidden`, `MSVC_CPU_AUTO_LIMIT`.
# v0.7      2023-Dec-27    Added `breakpad_dump_and_strip`.
# v0.6      2023-May-22    Added `--filter=tree:0` and removed `--single-branch` in `fetch_git`.
# v0.5      2023-Feb-22    Added `fetch_git`.
# v0.4      2023-Feb-20    Added git commands.
# v0.3      2023-Jan-24    Added `add_option`.
# v0.2      2022-Dec-24    Added support for Windows ARM64.
# v0.1      2022-Oct-18    First release.
if("${RUN}" STREQUAL "")
    message("----- CMakeUtils v0.20 -----")
endif()

# Include this file before the main `project(...)`


#  ██ ███    ██ ██ ████████     ██████  ██████   ██████       ██ ███████  ██████ ████████
#  ██ ████   ██ ██    ██        ██   ██ ██   ██ ██    ██      ██ ██      ██         ██
#  ██ ██ ██  ██ ██    ██        ██████  ██████  ██    ██      ██ █████   ██         ██
#  ██ ██  ██ ██ ██    ██        ██      ██   ██ ██    ██ ██   ██ ██      ██         ██
#  ██ ██   ████ ██    ██        ██      ██   ██  ██████   █████  ███████  ██████    ██
#
# Call it before the main `project(...)` and before any `add_subdirectory(...)`
# Example:
#   init_project("client --ip=localhost" "server")
function(init_project)
    if(NOT "${CMAKE_SOURCE_DIR}" STREQUAL "${CMAKE_CURRENT_SOURCE_DIR}")
        message(WARNING "CMakeUtils.cmake is not in the root.")
        return()
    endif()

    if(NOT "${PROJECT_NAME}" STREQUAL "" AND NOT "${PROJECT_NAME}" STREQUAL "Project")
        message(FATAL_ERROR "init_project() must be called before any project()")
    endif()

    cmake_parse_arguments(arg "" "" "" "${ARGN}")
    if(NOT DEFINED arg_UNPARSED_ARGUMENTS)
        message(FATAL_ERROR "At least one target must be specified.")
    endif()

    if(POLICY CMP0091)
        #NOTE: An explicit OLD must be set before INCLUDING CMakeUtils.cmake
        #      (or via CMAKE_POLICY_DEFAULT_CMP0091); otherwise NEW is used.
        cmake_policy(GET CMP0091 _cmp0091)
        if("${_cmp0091}" STREQUAL "")
            if("${CMAKE_POLICY_DEFAULT_CMP0091}" STREQUAL "OLD")
                set(_cmp0091 "OLD")
            else()
                set(_cmp0091 "NEW")
            endif()
            cmake_policy(SET CMP0091 ${_cmp0091})
        endif()
    endif()

    cmake_policy(SET CMP0069 NEW) # INTERPROCEDURAL_OPTIMIZATION
    #NOTE: NEW as default for subprojects declaring an older version.
    set(CMAKE_POLICY_DEFAULT_CMP0069 NEW PARENT_SCOPE)

    project(Project CXX)

    # x86, i386, i486, i586, i686       => x32
    # x86_64, AMD64, x86-64-S           => x64, x64v3, ...
    # arm, armv5, armv6, armv7, armv7s,
    #   armv7k, armhf                   => arm32, arm32v7, ...
    # aarch64, arm64, arm64e, arm64_32  => arm64, arm64v8, arm64e, arm64_32, ...
    # riscv32, RISCV32                  => rv32, rv32i, ...
    # riscv64, RISCV64                  => rv64, rv64gc, rv64imafdc, ...
    # ppc, powerpc                      => ppc32, ppc32be, ...
    # ppc64, ppc64le                    => ppc64, ppc64le, ...
    if("${BUILD_ARCH}" STREQUAL "")
        if(NOT "${CMAKE_CXX_COMPILER_ARCHITECTURE_ID}" STREQUAL "")
            set(CMAKE_TARGET_ARCH ${CMAKE_CXX_COMPILER_ARCHITECTURE_ID})
        elseif(NOT "${CMAKE_OSX_ARCHITECTURES}" STREQUAL "")
            set(CMAKE_TARGET_ARCH ${CMAKE_OSX_ARCHITECTURES})
        else()
            set(CMAKE_TARGET_ARCH ${CMAKE_SYSTEM_PROCESSOR})
        endif()
        message("CMAKE_TARGET_ARCH: ${CMAKE_TARGET_ARCH}")
        if("${CMAKE_TARGET_ARCH}" MATCHES "(arm|ARM|aarch).*")
            if(CMAKE_SIZEOF_VOID_P EQUAL 8)
                set(BUILD_ARCH "arm64")
            else()
                set(BUILD_ARCH "arm32")
            endif()
        elseif("${CMAKE_TARGET_ARCH}" MATCHES "riscv.*")
            if(CMAKE_SIZEOF_VOID_P EQUAL 8)
                set(BUILD_ARCH "rv64")
            else()
                set(BUILD_ARCH "rv32")
            endif()
        else()
            if(CMAKE_SIZEOF_VOID_P EQUAL 8)
                set(BUILD_ARCH "x64")
            else()
                set(BUILD_ARCH "x32")
            endif()
        endif()
    endif()

    if("${CMAKE_BUILD_TYPE}" STREQUAL "Release")
        set(BUILD_TYPE "RelNoDebInfo")
    elseif("${CMAKE_BUILD_TYPE}" STREQUAL "RelWithDebInfo")
        set(BUILD_TYPE "Release")
    else()
        set(BUILD_TYPE "${CMAKE_BUILD_TYPE}")
    endif()

    if(UNIX)
        if(APPLE)
            set(BUILD_PLATFORM "Mac")
        else()
            set(BUILD_PLATFORM "Linux")
        endif()
    elseif(WIN32)
        set(BUILD_PLATFORM "Windows")
    else()
        set(BUILD_PLATFORM "Unknown")
    endif()

    if("${sanitize}" STREQUAL "")
        set(BUILD_FOLDER "${BUILD_ARCH}-${BUILD_TYPE}-${BUILD_PLATFORM}")
    else()
        set(BUILD_FOLDER "${BUILD_ARCH}-${BUILD_TYPE}San-${BUILD_PLATFORM}")
    endif()
    message("BUILD_FOLDER: ${BUILD_FOLDER}")

    set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/build/${BUILD_FOLDER}" PARENT_SCOPE)
    set(CMAKE_LIBRARY_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/build/${BUILD_FOLDER}" PARENT_SCOPE)
    set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/build/${BUILD_FOLDER}" PARENT_SCOPE)
    set(CMAKE_DEBUGGER_WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}/workdir" PARENT_SCOPE)

    file(MAKE_DIRECTORY "${CMAKE_SOURCE_DIR}/build/.cmake")
    file(MAKE_DIRECTORY "${CMAKE_SOURCE_DIR}/workdir")

    if("${CMAKE_SYSROOT}" STREQUAL "")
        #NOTE: clangd linter config
        if(CMAKE_GENERATOR MATCHES "Makefiles|Ninja")
            file(RELATIVE_PATH clangdCompilationDatabase "${CMAKE_SOURCE_DIR}" "${CMAKE_BINARY_DIR}")
            file_write_changes("${CMAKE_SOURCE_DIR}/.clangd"
                "CompileFlags:\n  CompilationDatabase: \"${clangdCompilationDatabase}\"\n")
            set(CMAKE_EXPORT_COMPILE_COMMANDS ON PARENT_SCOPE)
        endif()
    endif()

    if(NOT "${CMAKE_BUILD_TYPE}" STREQUAL "Debug")
        #NOTE: Link-Time Global Optimization
        set(CMAKE_INTERPROCEDURAL_OPTIMIZATION TRUE)
    endif()

    include(CheckCXXCompilerFlag)
    if(MSVC)
        if(NOT "${CMAKE_CXX_COMPILER_ID}" STREQUAL "Clang")
            set(COMPILER_NAME "MSVC")
            message("Compiler: ${COMPILER_NAME} v${CMAKE_CXX_COMPILER_VERSION}")
            set(BUILD_DIRECTORY "${CMAKE_SOURCE_DIR}/build/${BUILD_FOLDER}/${CMAKE_BUILD_TYPE}")
            if(MSVC_CPU_AUTO_LIMIT)
                cmake_host_system_information(RESULT totalCPU QUERY NUMBER_OF_LOGICAL_CORES)
                message("NUMBER_OF_LOGICAL_CORES=${totalCPU}")
                cmake_host_system_information(RESULT totalRAM_MiB QUERY AVAILABLE_PHYSICAL_MEMORY)
                message("AVAILABLE_PHYSICAL_MEMORY=${totalRAM_MiB}")
                math(EXPR maxCPU "${totalRAM_MiB} / 4096" OUTPUT_FORMAT DECIMAL)
                message("maxCPU=${maxCPU}")
                if(${maxCPU} GREATER ${totalCPU})
                    set(maxCPU ${totalCPU})
                endif()
            endif()

            if("${sanitize}" STREQUAL "")
                if("${CMAKE_BUILD_TYPE}" STREQUAL "Debug")
                    add_compile_options(
                        /ZI # Debug Information with Edit and Continue
                    )
                endif()
            else()
                string(REPLACE "," ";" sanitizeList "${sanitize}")
                foreach(sanitizeItem IN LISTS sanitizeList)
                    if(sanitizeItem STREQUAL "use-after-return")
                        # Needs ASAN_OPTIONS=detect_stack_use_after_return=1
                        # But the 19.52 toolset ignores it with D9002
                        add_compile_options(/fsanitize-address-use-after-return)
                    else()
                        add_compile_options(/fsanitize=${sanitizeItem})
                    endif()
                endforeach()
                #add_link_options(/fsanitize=${sanitize})
            endif()
            add_compile_options(
                /utf-8 # Set source and execution character sets to UTF-8
                /sdl # Enable Additional Security Checks
                "/MP ${maxCPU}" # Build with Multiple Processes
                /permissive- # Standards conformance
                /Zc:__cplusplus # Enable updated __cplusplus macro
            )
        else()
            set(COMPILER_NAME "Clang")
            message("Compiler: ${COMPILER_NAME} v${CMAKE_CXX_COMPILER_VERSION}")
            set(BUILD_DIRECTORY "${CMAKE_SOURCE_DIR}/build/${BUILD_FOLDER}")
            add_compile_options(-fcolor-diagnostics)
            if(NOT "${sanitize}" STREQUAL "")
                message(WARNING "The use of sanitizers with Clang has not been implemented yet.")
                #add_compile_options(-fsanitize=${sanitize} -fsanitize-trap=undefined)
                #add_link_options(-fsanitize=address)
                #get_filename_component(_clang_bindir "${CMAKE_CXX_COMPILER}" DIRECTORY)
                #get_filename_component(_clang_root "${_clang_bindir}" DIRECTORY)
                #string(REGEX MATCH "^[0-9]+" _clang_major "${CMAKE_CXX_COMPILER_VERSION}")
                #set(_clang_rt_dir "${_clang_root}/lib/clang/${_clang_major}/lib/windows")
                #foreach(_san IN LISTS _san_list)
                #    if(_san STREQUAL "address")
                #        list(APPEND _san_rt_libs "${_clang_rt_dir}/clang_rt.asan_dynamic-${_arch}.lib")
                #    elseif(_san STREQUAL "undefined")
                #        list(APPEND _san_rt_libs "${_clang_rt_dir}/clang_rt.ubsan_standalone-${_arch}.lib")
                #    endif()
                #endforeach()
                #if("${CMAKE_BUILD_TYPE}" STREQUAL "Debug")
                #    set(CMAKE_C_FLAGS_DEBUG "/MD /Od /Zi" PARENT_SCOPE)
                #    set(CMAKE_CXX_FLAGS_DEBUG "/MD /Od /Zi" PARENT_SCOPE)
                #endif()
            endif()
        endif()

        if("${CMAKE_BUILD_TYPE}" STREQUAL "Debug" AND "${sanitize}" STREQUAL "")
            add_compile_options(
                /JMC # Just My Code Debugging
            )
            add_link_options(
                /INCREMENTAL # For Edit and Continue
            )
        endif()

        #set(CMAKE_CXX_FLAGS_RELEASE = "/MD /O2 /Ob2 /DNDEBUG")

        # CMP0091 NEW selects the runtime with the MSVC_RUNTIME_LIBRARY property,
        # so the legacy /MD flag is added only for the OLD behavior.
        if("${_cmp0091}" STREQUAL "NEW")
            set(msvc_runtime "")
        else()
            set(msvc_runtime "/MD ")
        endif()
        # The /Zi option produces a separate PDB file that contains all the symbolic
        # debugging information for use with the debugger. The debugging information
        # isn't included in the object files and executable, which makes them much smaller.
        set(CMAKE_C_FLAGS_RELWITHDEBINFO "${msvc_runtime}/Zi /O2 /Ob2 /DNDEBUG" PARENT_SCOPE)
        set(CMAKE_CXX_FLAGS_RELWITHDEBINFO "${msvc_runtime}/Zi /O2 /Ob2 /DNDEBUG" PARENT_SCOPE)

        set(CMAKE_CXX_STANDARD_EXPERIMENTAL 26)
        foreach(v 26 23 20 17 14 11)
            check_cxx_compiler_flag("/std:c++${v}" IS_CXX${v}_SUPPORTED)
            if(IS_CXX${v}_SUPPORTED)
                set(CMAKE_CXX_STANDARD_AVAILABLE ${v})
                break()
            else()
                set(CMAKE_CXX_STANDARD_EXPERIMENTAL ${v})
            endif()
        endforeach()

        #NOTE: When changing the Qt5_DIR, you may need to manually delete CMakeCache.txt
        __find_msvc_qt5("C;D;E" "5.15.2")
        __write_msvs_launch_vs_json("${arg_UNPARSED_ARGUMENTS}")
        #__crutch_for_msvs_bug_with_merges()

    elseif("${CMAKE_CXX_COMPILER_ID}" MATCHES "GNU|Clang|AppleClang")
        # -O3 -g0   3.4 MB  default Release
        # -O3 -g1   9.5 MB
        # -O2 -g1   9.3 MB
        # -O2 -g2  41.0 MB  default RelWithDebInfo
        # -O0 -g2  35.0 MB  default Debug
        # Level 1 produces minimal information, enough for making backtraces in parts
        # of the program that you don’t plan to debug. This includes descriptions of
        # functions and external variables, and line number tables, but no information
        # about local variables.
        set(CMAKE_C_FLAGS_RELWITHDEBINFO "-O2 -g1 -DNDEBUG" PARENT_SCOPE)
        set(CMAKE_CXX_FLAGS_RELWITHDEBINFO "-O2 -g1 -DNDEBUG" PARENT_SCOPE)

        set(BUILD_DIRECTORY "${CMAKE_SOURCE_DIR}/build/${BUILD_FOLDER}")
        add_compile_options(-fvisibility=hidden)

        if("${CMAKE_CXX_COMPILER_ID}" STREQUAL "GNU")
            if(MINGW)
                set(COMPILER_NAME "MinGW")
            else()
                set(COMPILER_NAME "GCC")
            endif()
            message("Compiler: ${COMPILER_NAME} v${CMAKE_CXX_COMPILER_VERSION}")
            add_compile_options(-fdiagnostics-color=always)
            if(CMAKE_CXX_COMPILER_VERSION VERSION_GREATER_EQUAL 4.7
                    AND CMAKE_CXX_COMPILER_VERSION VERSION_LESS 5.0)
                set(CMAKE_C_FLAGS_RELWITHDEBINFO "-O2 -g1 -gdwarf-4 -DNDEBUG" PARENT_SCOPE)
                set(CMAKE_CXX_FLAGS_RELWITHDEBINFO "-O2 -g1 -gdwarf-4 -DNDEBUG" PARENT_SCOPE)
            endif()
            if(CMAKE_CXX_COMPILER_VERSION VERSION_LESS 9.0)
                add_link_options(-fuse-ld=gold)
            elseif(CMAKE_CXX_COMPILER_VERSION VERSION_GREATER_EQUAL 12.1)
                #add_link_options(-fuse-ld=mold)
                if(${CMAKE_INTERPROCEDURAL_OPTIMIZATION})
                    add_compile_options(-flto=auto)
                endif()
            endif()
            if(NOT "${sanitize}" STREQUAL "")
                add_compile_options(-fsanitize=${sanitize} -fno-omit-frame-pointer)
                add_link_options(-fsanitize=${sanitize})
            endif()
        elseif("${CMAKE_CXX_COMPILER_ID}" MATCHES "Clang|AppleClang")
            set(COMPILER_NAME "Clang")
            message("Compiler: ${COMPILER_NAME} v${CMAKE_CXX_COMPILER_VERSION}")
            add_compile_options(-fcolor-diagnostics)
            if(NOT "${sanitize}" STREQUAL "")
                add_compile_options(-fsanitize=${sanitize} -fno-omit-frame-pointer)
                add_link_options(-fsanitize=${sanitize})
            endif()
        endif()

        foreach(v 26 23 20 17 14 11)
            check_cxx_compiler_flag("-std=c++${v}" IS_CXX${v}_SUPPORTED)
            if(IS_CXX${v}_SUPPORTED)
                set(CMAKE_CXX_STANDARD_AVAILABLE ${v})
                break()
            endif()
        endforeach()
        set(CMAKE_CXX_STANDARD_EXPERIMENTAL ${CMAKE_CXX_STANDARD_AVAILABLE})

        __find_gcc_qt5("5.15.2")

    else()
        set(COMPILER_NAME "${CMAKE_CXX_COMPILER_ID}")
        message(WARNING "Unknown compiler: ${COMPILER_NAME} v${CMAKE_CXX_COMPILER_VERSION}")
    endif()

    # The `CMAKE_CXX_STANDARD_REQUIRED OFF` mechanism is skipped for targets
    # that also declare `cxx_std_*` compile features (e.g. `fmt`). Such targets
    # have no `-std` flag at all, and, when the requested standard is too high
    # (not actually provided by a toolchain), is compiled as C++98.
    if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.25)
        set(CMAKE_CXX_STANDARD 26)
    elseif(CMAKE_VERSION VERSION_GREATER_EQUAL 3.20)
        set(CMAKE_CXX_STANDARD 23)
    else()
        set(CMAKE_CXX_STANDARD 20)
    endif()
    if(CMAKE_CXX_STANDARD LESS CMAKE_CXX_STANDARD_EXPERIMENTAL)
        set(CMAKE_CXX_STANDARD ${CMAKE_CXX_STANDARD} PARENT_SCOPE)
    else()
        set(CMAKE_CXX_STANDARD ${CMAKE_CXX_STANDARD_EXPERIMENTAL} PARENT_SCOPE)
    endif()
    set(CMAKE_CXX_STANDARD_AVAILABLE ${CMAKE_CXX_STANDARD_AVAILABLE} PARENT_SCOPE)
    set(CMAKE_CXX_STANDARD_EXPERIMENTAL ${CMAKE_CXX_STANDARD_EXPERIMENTAL} PARENT_SCOPE)
    set(CMAKE_CXX_STANDARD_REQUIRED OFF PARENT_SCOPE)
    set(CMAKE_CXX_EXTENSIONS OFF PARENT_SCOPE)

    if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.21)
        set(CMAKE_C_STANDARD 23 PARENT_SCOPE)
    else()
        set(CMAKE_C_STANDARD 11 PARENT_SCOPE)
    endif()
    set(CMAKE_C_STANDARD_REQUIRED OFF PARENT_SCOPE)
    set(CMAKE_C_EXTENSIONS OFF PARENT_SCOPE)
    set(CMAKE_INCLUDE_CURRENT_DIR ON PARENT_SCOPE)

    if(CMAKE_SIZEOF_VOID_P EQUAL 8)
        set(Qt5Path "${Qt5x64Path}" PARENT_SCOPE)
    else()
        set(Qt5Path "${Qt5x32Path}" PARENT_SCOPE)
    endif()
    if(Qt5_DIR)
        set(Qt5_DIR "${Qt5_DIR}" PARENT_SCOPE)
    endif()

    if(APPLE)
        set(CMAKE_EXECUTABLE_SUFFIX ".app" PARENT_SCOPE)
    endif()

    set(BUILD_ARCH "${BUILD_ARCH}" PARENT_SCOPE)
    set(BUILD_TYPE "${BUILD_TYPE}" PARENT_SCOPE)
    set(BUILD_PLATFORM "${BUILD_PLATFORM}" PARENT_SCOPE)
    set(BUILD_FOLDER "${BUILD_FOLDER}" PARENT_SCOPE)
    set(BUILD_DIRECTORY "${BUILD_DIRECTORY}" PARENT_SCOPE)
    set(COMPILER_NAME "${COMPILER_NAME}" PARENT_SCOPE)
    set(CMAKE_INTERPROCEDURAL_OPTIMIZATION ${CMAKE_INTERPROCEDURAL_OPTIMIZATION} PARENT_SCOPE)
endfunction(init_project)


#   █████  ██████  ██████       ██████  ██████  ████████ ██  ██████  ███    ██
#  ██   ██ ██   ██ ██   ██     ██    ██ ██   ██    ██    ██ ██    ██ ████   ██
#  ███████ ██   ██ ██   ██     ██    ██ ██████     ██    ██ ██    ██ ██ ██  ██
#  ██   ██ ██   ██ ██   ██     ██    ██ ██         ██    ██ ██    ██ ██  ██ ██
#  ██   ██ ██████  ██████       ██████  ██         ██    ██  ██████  ██   ████
#
# @param [0]                Type: BOOL | ENUM | STRING | DIR | FILE
# @param [1]                Option's name. Prefix "OPTION_" will be added.
# @param [2] (optional)     Default variant
# @param [n] (optional)     Other variants
# @param TARGETS            Targets
# @param COMMENT (optional) Comment
function(add_option)
    set(argIdx -1)
    set(optionDefault "")
    set(optionVariants "")
    set(isTargets FALSE)
    set(optionTargets "")
    set(isComment FALSE)
    set(optionComment "")
    foreach(arg ${ARGN})
        math(EXPR argIdx "${argIdx}+1")
        if(${argIdx} EQUAL 0)
            set(optionType "${arg}")

        elseif(${argIdx} EQUAL 1)
            set(optionName "OPTION_${arg}")

        elseif("${arg}" STREQUAL "TARGETS")
            set(isTargets TRUE)
            set(isComment FALSE)

        elseif("${arg}" STREQUAL "COMMENT")
            set(isTargets FALSE)
            set(isComment TRUE)

        elseif(${isTargets})
            list(APPEND optionTargets "${arg}")

        elseif(${isComment})
            list(APPEND optionComment "${arg}")

        else()
            if(${argIdx} EQUAL 2)
                set(optionDefault "${arg}")
            endif()
            list(APPEND optionVariants "${arg}")
        endif()
    endforeach()
    string(REPLACE ";" "\n " optionComment "${optionComment}")

    if("${optionName}" STREQUAL "")
        message(FATAL_ERROR "add_option: <NAME> must be specified.")

    elseif("${optionType}" STREQUAL "")
        message(FATAL_ERROR "add_option: <TYPE> must be specified.")

    elseif("${optionTargets}" STREQUAL "")
        message(FATAL_ERROR "add_option: <TARGETS> must be specified.")

    elseif("${optionType}" STREQUAL "BOOL")
        if(NOT "${optionDefault}" MATCHES "^(ON|OFF|TRUE|FALSE|YES|NO)$")
            message(FATAL_ERROR "add_option: BOOL: <DEFAULT> must be one of (ON | OFF | TRUE | FALSE | YES | NO).")
        endif()
        list(LENGTH optionVariants size)
        if(NOT ${size} EQUAL 1)
            message(FATAL_ERROR "add_option: BOOL: too many defaults.")
        endif()
        if("${optionComment}" STREQUAL "")
            set(optionComment " Boolean option")
        endif()

        if(NOT "${${optionName}}" STREQUAL "")
            set(optionDefault ${${optionName}})
        endif()
        set(${optionName} ${optionDefault} CACHE BOOL "${optionComment}" FORCE)

        foreach(optionTarget ${optionTargets})
            if(${optionDefault})
                target_compile_definitions(${optionTarget} PRIVATE ${optionName}=1)
            else()
                target_compile_definitions(${optionTarget} PRIVATE ${optionName}=0)
            endif()
        endforeach()

    elseif("${optionType}" STREQUAL "ENUM")
        if("${optionVariants}" MATCHES ".* .*")
            message(FATAL_ERROR "add_option: ENUM: variants must not contain spaces in their names.")
        endif()
        list(LENGTH optionVariants size)
        if(${size} LESS 2)
            message(FATAL_ERROR "add_option: ENUM: too few variants.")
        endif()
        if(NOT "${optionComment}" STREQUAL "")
            string(APPEND optionComment "\n")
        endif()
        string(APPEND optionComment " Enum variants: ${optionVariants}")

        if(NOT "${${optionName}}" STREQUAL "")
            set(optionDefault ${${optionName}})
            list(FIND optionVariants ${optionDefault} result)
            if(${result} LESS 0)
                message(FATAL_ERROR "add_option: ENUM: unknown variant ${optionDefault}.")
            endif()
        endif()
        set(${optionName} ${optionDefault} CACHE STRING "${optionComment}" FORCE)
        set_property(CACHE ${optionName} PROPERTY STRINGS ${optionVariants})

        foreach(optionTarget ${optionTargets})
            target_compile_definitions(${optionTarget} PRIVATE ${optionName}="${optionDefault}")
            target_compile_definitions(${optionTarget} PRIVATE ${optionName}_${optionDefault}=1)
        endforeach()

    elseif("${optionType}" STREQUAL "STRING")
        list(LENGTH optionVariants size)
        if(${size} GREATER 1)
            message(FATAL_ERROR "add_option: STRING: too many defaults.")
        endif()
        if("${optionComment}" STREQUAL "")
            set(optionComment " String option")
        endif()

        if(DEFINED ${optionName})
            set(optionDefault ${${optionName}})
        endif()
        set(${optionName} ${optionDefault} CACHE STRING "${optionComment}" FORCE)

        foreach(optionTarget ${optionTargets})
            target_compile_definitions(${optionTarget} PRIVATE ${optionName}="${optionDefault}")
        endforeach()

    elseif("${optionType}" STREQUAL "DIR")
        list(LENGTH optionVariants size)
        if(${size} GREATER 1)
            message(FATAL_ERROR "add_option: DIR: too many defaults.")
        endif()
        if("${optionComment}" STREQUAL "")
            set(optionComment " Directory option")
        endif()

        if(DEFINED ${optionName})
            set(optionDefault ${${optionName}})
        endif()
        set(${optionName} ${optionDefault} CACHE PATH "${optionComment}" FORCE)

        foreach(optionTarget ${optionTargets})
            target_compile_definitions(${optionTarget} PRIVATE ${optionName}="${optionDefault}")
        endforeach()

    elseif("${optionType}" STREQUAL "FILE")
        list(LENGTH optionVariants size)
        if(${size} GREATER 1)
            message(FATAL_ERROR "add_option: FILE: too many defaults.")
        endif()
        if("${optionComment}" STREQUAL "")
            set(optionComment " File option")
        endif()

        if(DEFINED ${optionName})
            set(optionDefault ${${optionName}})
        endif()
        set(${optionName} ${optionDefault} CACHE FILEPATH "${optionComment}" FORCE)

        foreach(optionTarget ${optionTargets})
            target_compile_definitions(${optionTarget} PRIVATE ${optionName}="${optionDefault}")
        endforeach()

    else()
        message(FATAL_ERROR "add_option: <TYPE> must be one of (BOOL | ENUM | STRING | DIR | FILE).")
    endif()

endfunction(add_option)


#  █████  ██████  ██████      ███    ███ ███████ ████████  █████  ██ ███    ██ ███████  ██████
# ██   ██ ██   ██ ██   ██     ████  ████ ██         ██    ██   ██ ██ ████   ██ ██      ██    ██
# ███████ ██   ██ ██   ██     ██ ████ ██ █████      ██    ███████ ██ ██ ██  ██ █████   ██    ██
# ██   ██ ██   ██ ██   ██     ██  ██  ██ ██         ██    ██   ██ ██ ██  ██ ██ ██      ██    ██
# ██   ██ ██████  ██████      ██      ██ ███████    ██    ██   ██ ██ ██   ████ ██       ██████
#
# @param targetName               EXECUTABLE or SHARED_LIBRARY target
# @param VERSION                  1.2.3.4-alpha5
# @param DESCRIPTION  (optional)  "Application Template"
# @param PRODUCT      (optional)  "CMake C++ Template"
# @param COMPANY      (optional)  "HOME Co."
# @param COPYRIGHT    (optional)  "© 2007-2024 HOME Co. All rights reserved."
# @param ICON         (optional)  "icon" (without the extension) => Windows: .ico, MacOS: .icns
# @param BUNDLE       (optional)  ON: MacOS-only, generate a real `.app` bundle (Info.plist, icon)
#                                 Default: OFF: keep it as a plain executable with `.app` suffix
function(add_metainfo targetName)
    cmake_parse_arguments(arg "" "VERSION;DESCRIPTION;COMPANY;PRODUCT;COPYRIGHT;ICON;BUNDLE" "" "${ARGN}")
    if("${arg_BUNDLE}" STREQUAL "")
        set(arg_BUNDLE OFF)
    endif()

    string(REGEX MATCH "([0-9]+)\\.?([0-9]+)?\\.?([0-9]+)?\\.?([0-9]+)?-?([-0-9a-zA-Z]+)?" result ${arg_VERSION})
    set(vMajor "${CMAKE_MATCH_1}")
    set(vMinor "${CMAKE_MATCH_2}")
    set(vPatch "${CMAKE_MATCH_3}")
    set(vBuild "${CMAKE_MATCH_4}")
    set(vQualifier "${CMAKE_MATCH_5}")
    if("${vMajor}" STREQUAL "")
        set(vMajor "0")
    endif()
    if("${vMinor}" STREQUAL "")
        set(vMinor "0")
    endif()
    if("${vPatch}" STREQUAL "")
        set(vPatch "0")
    endif()
    if("${vBuild}" STREQUAL "")
        set(vBuild "0")
    endif()

    get_target_property(targetType ${targetName} TYPE)
    if("${targetType}" STREQUAL "EXECUTABLE")
    elseif("${targetType}" MATCHES "SHARED_LIBRARY|MODULE_LIBRARY")
        if(NOT "${arg_ICON}" STREQUAL "")
            message(FATAL_ERROR "add_metainfo: ${targetName} is a library and can't has an icon")
        endif()
    else()
        message(FATAL_ERROR "add_metainfo: ${targetName} must be EXECUTABLE or SHARED_LIBRARY or MODULE_LIBRARY")
    endif()

    get_target_property(targetSources ${targetName} SOURCES)
    if("${targetSources}" STREQUAL "")
        message(FATAL_ERROR "add_metainfo: use it after specifying sources for ${targetName}")
    endif()

    get_target_cxx_standard(${targetName} cxx)
    set(buildInfo "${arg_VERSION} ${BUILD_ARCH} ${cxx} ${COMPILER_NAME}.${CMAKE_CXX_COMPILER_VERSION}")
    set(cPath "${CMAKE_CURRENT_BINARY_DIR}/${targetName}.metainfo.c")
    set(c
"#include \"${targetName}.metainfo.h\"

#if defined(_MSC_VER)
# pragma section(\"sccsid\", read)
# if defined(__cplusplus)
    extern \"C\"
# else
    extern
# endif
__declspec(allocate(\"sccsid\"))
#elif defined(__APPLE__)
__attribute__((used, section(\"__TEXT,__sccsid\")))
#else
__attribute__((used, section(\".sccsid\")))
#endif
// Source Code Control System (SCCS) convention
// grep --binary-files=text \"@(#)\" application
// readelf -p .sccsid {application}
volatile const char ${targetName}_sccsid[] = \"\\n\\n\"
    \"@(#) Version: v${buildInfo}\\n\"
    \"@(#) Description: ${arg_DESCRIPTION}\\n\"
    \"@(#) Product Name: ${arg_PRODUCT}\\n\"
    \"@(#) Company Name: ${arg_COMPANY}\\n\"
    \"@(#) Copyright: ${arg_COPYRIGHT}\\n\"
    \"\\n\"
    \"$Id: v${buildInfo}; ${arg_DESCRIPTION}; ${arg_PRODUCT};\"
    \" ${arg_COMPANY}; ${arg_COPYRIGHT} $\\n\"
\"\\n\";
static volatile const void* ${targetName}_sccsid_anchor = ${targetName}_sccsid;

#if !defined(_MSC_VER) && !defined(__APPLE__)
// readelf -p .note.version {application}
// readelf -p .note.version -p .note.description -p .note.product -p .note.company -p .note.copyright application
// readelf -n {application}
#   define ADD_NOTE(TOKEN, NAME, TEXT) \\
        struct note_##TOKEN { \\
            uint32_t namesz; \\
            uint32_t descsz; \\
            uint32_t type; \\
            char name[sizeof(NAME)]; \\
            char desc[sizeof(TEXT)]; \\
        }; \\
        __attribute__((used, section(\".note.\" #TOKEN), aligned(4))) \\
        const struct note_##TOKEN g_##TOKEN = { \\
            .namesz = sizeof(NAME), \\
            .descsz = sizeof(TEXT), \\
            .type = 1, \\
            .name = NAME, \\
            .desc = TEXT \\
        }
    ADD_NOTE(version,     \"${arg_VERSION}\", \"${buildInfo}\");
    ADD_NOTE(description, \"description\",    \"${arg_DESCRIPTION}\");
    ADD_NOTE(product,     \"product\",        \"${arg_PRODUCT}\");
    ADD_NOTE(company,     \"company\",        \"${arg_COMPANY}\");
    ADD_NOTE(copyright,   \"copyright\",      \"${arg_COPYRIGHT}\");
#endif

const char* ${targetName}_Architecture() {
    return \"${BUILD_ARCH}\";
}
const char* ${targetName}_CxxStandard() {
    return \"${cxx}\";
}
const char* ${targetName}_CompilerName() {
    return \"${COMPILER_NAME}\";
}
const char* ${targetName}_CompilerVersion() {
    return \"${CMAKE_CXX_COMPILER_VERSION}\";
}
const char* ${targetName}_Description() {
    return \"${arg_DESCRIPTION}\";
}
const char* ${targetName}_Product() {
    return \"${arg_PRODUCT}\";
}
const char* ${targetName}_Company() {
    return \"${arg_COMPANY}\";
}
const char* ${targetName}_Copyright() {
    return \"${arg_COPYRIGHT}\";
}
const char* ${targetName}_Version() {
    (void)${targetName}_sccsid_anchor;
    return \"${arg_VERSION}\";
}
uint16_t ${targetName}_VersionMajor() {
    return ${vMajor};
}
uint16_t ${targetName}_VersionMinor() {
    return ${vMinor};
}
uint16_t ${targetName}_VersionPatch() {
    return ${vPatch};
}
uint16_t ${targetName}_VersionBuild() {
    return ${vBuild};
}
const char* ${targetName}_VersionQualifier() {
    return \"${vQualifier}\";
}
")
    set(hPath "${CMAKE_CURRENT_BINARY_DIR}/${targetName}.metainfo.h")
    set(h
"#pragma once
#include <stdint.h>

#if defined(__cplusplus)
extern \"C\" {
#endif

const char* ${targetName}_Architecture();
const char* ${targetName}_CxxStandard();
const char* ${targetName}_CompilerName();
const char* ${targetName}_CompilerVersion();
const char* ${targetName}_Description();
const char* ${targetName}_Product();
const char* ${targetName}_Company();
const char* ${targetName}_Copyright();
const char* ${targetName}_Version();
uint16_t ${targetName}_VersionMajor();
uint16_t ${targetName}_VersionMinor();
uint16_t ${targetName}_VersionPatch();
uint16_t ${targetName}_VersionBuild();
const char* ${targetName}_VersionQualifier();
")

    if(${vMajor} LESS_EQUAL 0xFF AND ${vMinor} LESS_EQUAL 0xFF
            AND ${vPatch} LESS_EQUAL 0xFF AND ${vBuild} LESS_EQUAL 0xFF)
        set(h
"${h}uint32_t ${targetName}_VersionU32();
")
        set(c
"${c}uint32_t ${targetName}_VersionU32() {
    return (UINT32_C(${vMajor}) << 24) | (UINT32_C(${vMinor}) << 16) | (UINT32_C(${vPatch}) << 8) | (UINT32_C(${vBuild}));
}
")
    endif()
    if(${vMajor} LESS_EQUAL 0xFFFF AND ${vMinor} LESS_EQUAL 0xFFFF
            AND ${vPatch} LESS_EQUAL 0xFFFF AND ${vBuild} LESS_EQUAL 0xFFFF)
        set(h
"${h}uint64_t ${targetName}_VersionU64();
")
        set(c
"${c}uint64_t ${targetName}_VersionU64() {
    return (UINT64_C(${vMajor}) << 48) | (UINT64_C(${vMinor}) << 32) | (UINT64_C(${vPatch}) << 16) | (UINT64_C(${vBuild}));
}
")
    endif()
    set(h "${h}
#if defined(__cplusplus)
} // extern \"C\"
#endif
")

    string(SHA256 verHash "${c}|${arg_ICON}")
    if("${${targetName}_verHashCached}" STREQUAL ${verHash})
        set(isChanged NO)
    else()
        set(${targetName}_verHashCached ${verHash} CACHE INTERNAL "")
        set(isChanged YES)
    endif()

    if(isChanged)
        file(WRITE "${hPath}" "${h}")
        file(WRITE "${cPath}" "${c}")
        message("Generated ${targetName}.metainfo.h & c")
    endif()

    target_include_directories(${targetName} PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
    list(APPEND targetSources "${hPath}" "${cPath}")

    if(WIN32)
        get_target_output_name(${targetName} targetOutputName "")
        if(NOT "${arg_ICON}" STREQUAL "")
            set(icon "\nIDI_ICON1 ICON DISCARDABLE \"${arg_ICON}.ico\"\n")
        endif()
        set(rcPath "${CMAKE_CURRENT_BINARY_DIR}/${targetName}.metainfo.rc")
        set(rc
"#include <windows.h>
${icon}
VS_VERSION_INFO VERSIONINFO
    FILEVERSION ${vMajor},${vMinor},${vPatch},${vBuild}
    FILEFLAGSMASK 0xFFL
# ifdef NDEBUG
    FILEFLAGS 0
# else
    FILEFLAGS VS_FF_DEBUG
# endif
BEGIN
    BLOCK \"StringFileInfo\"
    BEGIN
        BLOCK \"000004B0\"
        BEGIN
            VALUE \"FileDescription\", \"${arg_DESCRIPTION}\\0\"
            VALUE \"ProductName\", \"${arg_PRODUCT}\\0\"
            VALUE \"ProductVersion\", \"${buildInfo}\\0\"
            VALUE \"CompanyName\", \"${arg_COMPANY}\\0\"
            VALUE \"LegalCopyright\", \"${arg_COPYRIGHT}\\0\"
            VALUE \"OriginalFilename\", \"${targetOutputName}\\0\"
        END
    END
    BLOCK \"VarFileInfo\"
    BEGIN
        VALUE \"Translation\", 0x0000, 0x04B0
    END
END
")
        if(isChanged)
            # ClangCL: UTF-16 (LE) byte order mark detected in '***.rc', but encoding is not supported
            if("${CMAKE_CXX_COMPILER_ID}" STREQUAL "Clang")
                file(WRITE "${rcPath}" "${rc}")
                message(WARNING "ClangCL supports only ASCII .rc")
            else()
                file(WRITE "${rcPath}.utf8" "${rc}")
                execute_process(
                    COMMAND powershell
                        Get-Content '${targetName}.metainfo.rc.utf8' -Raw -Encoding utf8
                        | Out-File '${targetName}.metainfo.rc' -Encoding unicode
                    WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}"
                )
            endif()
            message("Generated ${targetName}.metainfo.rc")
        endif()
        list(APPEND targetSources "${rcPath}")
    elseif(APPLE)
        get_target_output_name(${targetName} appName appExt)
        if("${targetType}" STREQUAL "EXECUTABLE")
            set(path "${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/${appName}${appExt}")
            if(NOT ${arg_BUNDLE} AND IS_DIRECTORY "${path}")
                file(REMOVE_RECURSE "${path}")
            elseif(${arg_BUNDLE} AND EXISTS "${path}" AND NOT IS_DIRECTORY "${path}")
                file(REMOVE "${path}")
            endif()
        endif()
        if("${targetType}" STREQUAL "EXECUTABLE" AND ${arg_BUNDLE})
            set(bundleDisplayName "${targetName}")
            if(NOT "${arg_PRODUCT}" STREQUAL "")
                set(bundleDisplayName "${arg_PRODUCT}")
            endif()
            if(NOT "${arg_COMPANY}" STREQUAL "")
                string(TOLOWER "${arg_COMPANY}" bundleIdCompany)
                string(REGEX REPLACE "[^a-z0-9]" "" bundleIdCompany "${bundleIdCompany}")
            endif()
            if("${bundleIdCompany}" STREQUAL "")
                set(bundleIdCompany "local")
            endif()
            if("${arg_DESCRIPTION}" STREQUAL "")
                string(TOLOWER "${targetName}" bundleIdTarget)
            else()
                string(TOLOWER "${arg_DESCRIPTION}" bundleIdTarget)
            endif()
            string(REGEX REPLACE "[^a-z0-9]" "" bundleIdTarget "${bundleIdTarget}")
            set(bundleIdentifier "com.${bundleIdCompany}.${bundleIdTarget}")

            set(bundleIcon "")
            if(NOT "${arg_ICON}" STREQUAL "")
                get_filename_component(bundleIcon "${arg_ICON}" NAME)
            endif()

            __xml_escape("${appName}" pExe)
            __xml_escape("${targetName}" pName)
            __xml_escape("${bundleDisplayName}" pDisplayName)
            __xml_escape("${arg_VERSION}" pVersion)
            __xml_escape("${arg_COPYRIGHT}" pCopyright)
            __xml_escape("${arg_DESCRIPTION}" pDescription)

            set(plist
"<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\"><dict>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleIdentifier</key><string>${bundleIdentifier}</string>
    <key>CFBundleSignature</key><string>????</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleShortVersionString</key><string>${pVersion}</string>
    <key>CFBundleVersion</key><string>${pVersion}</string>
    <key>CFBundleName</key><string>${pName}</string>
    <key>CFBundleExecutable</key><string>${pExe}</string>
    <key>CFBundleDisplayName</key><string>${pDisplayName}</string>
    <key>CFBundlePackageType</key><string>APPL</string>")
            if(NOT "${arg_DESCRIPTION}" STREQUAL "")
                set(plist "${plist}
    <key>Description</key><string>${pDescription}</string>")
            endif()
            if(NOT "${arg_COPYRIGHT}" STREQUAL "")
                set(plist "${plist}
    <key>NSHumanReadableCopyright</key><string>${pCopyright}</string>")
            endif()
            if(NOT "${bundleIcon}" STREQUAL "")
                set(plist "${plist}
    <key>CFBundleIconFile</key><string>${bundleIcon}</string>")
            endif()
            set(plist "${plist}
</dict></plist>
")
            set(plistPath "${CMAKE_CURRENT_BINARY_DIR}/${targetName}.metainfo.plist")
            string(SHA256 plistHash "${plist}")
            if(NOT "${${targetName}_plistHashCached}" STREQUAL "${plistHash}")
                set(${targetName}_plistHashCached "${plistHash}" CACHE INTERNAL "")
                file(WRITE "${plistPath}" "${plist}")
                message("Generated ${targetName}.metainfo.plist")
            endif()

            set_target_properties(${targetName} PROPERTIES
                SUFFIX ""
                MACOSX_BUNDLE TRUE
                MACOSX_BUNDLE_INFO_PLIST "${plistPath}"
            )
            if(NOT "${arg_ICON}" STREQUAL "")
                set(iconPath "${arg_ICON}.icns")
                set_source_files_properties(${iconPath} PROPERTIES MACOSX_PACKAGE_LOCATION "Resources")
                list(APPEND targetSources "${iconPath}")
            endif()
        endif()
    endif()
    target_sources(${targetName} PRIVATE "${targetSources}")
endfunction(add_metainfo)

function(__xml_escape in out)
    set(esc "${in}")
    string(REPLACE "&" "&amp;" esc "${esc}")
    string(REPLACE "<" "&lt;" esc "${esc}")
    string(REPLACE ">" "&gt;" esc "${esc}")
    set(${out} "${esc}" PARENT_SCOPE)
endfunction(__xml_escape)


#   ██████  ██ ████████     ██    ██ ████████ ██ ██      ██ ████████ ███████ ███████
#  ██       ██    ██        ██    ██    ██    ██ ██      ██    ██    ██      ██
#  ██   ███ ██    ██        ██    ██    ██    ██ ██      ██    ██    █████   ███████
#  ██    ██ ██    ██        ██    ██    ██    ██ ██      ██    ██    ██           ██
#   ██████  ██    ██         ██████     ██    ██ ███████ ██    ██    ███████ ███████

# @param directory  Target directory to download sources.
# @param address    Git-compatible address of a repository.
# @param tag        Desired branch | tag | hash.
# @param recursive  YES/NO to fetch recursively.
function(fetch_git directory address tag recursive)
    get_filename_component(absolutePath ${directory} ABSOLUTE)
    file(RELATIVE_PATH relativePath ${CMAKE_SOURCE_DIR} ${absolutePath})
    message("fetch_git: checking \"${relativePath}\"...")

    if(recursive)
        set(recursive "--recurse-submodules")
    else()
        set(recursive "")
    endif()

    if(NOT EXISTS "${absolutePath}/.git/HEAD")
        message("fetch_git: downloading \"${relativePath}\"...")

        get_filename_component(absoluteParentPath "${absolutePath}/../" ABSOLUTE)
        file(MAKE_DIRECTORY ${absoluteParentPath})

        string(LENGTH ${absoluteParentPath} length)
        math(EXPR length "${length}+1")
        string(SUBSTRING ${absolutePath} ${length} -1 folder)

        execute_process(
            WORKING_DIRECTORY ${absoluteParentPath}
            COMMAND git clone --branch ${tag} --filter=tree:0 ${recursive} ${address} ${folder}
            OUTPUT_VARIABLE output
            ERROR_VARIABLE error
            RESULT_VARIABLE result
        )
        # Normal + branch | tag
        #   output=
        #   error=Cloning into 'repo123'...
        #   result=0
        # Normal + hash
        #   output=
        #   error=Cloning into 'repo123'...
        #         warning: Could not find remote branch 1234567 to clone.
        #         fatal: Remote branch 1234567 not found in upstream origin
        #   result=128
        # Error 128 (not empty)
        #   output=
        #   error=fatal: destination path 'repo123' already exists and is not an empty directory.
        #   result=128
        # Error 128 (unreachable)
        #   output=
        #   error=Cloning into 'repo123'...
        #         fatal: unable to access 'https://....': Could not resolve host: ....
        #   result=128
        if(NOT ${result} EQUAL 0)
            string(FIND "${error}" "not found in upstream" result)
            if(${result} GREATER 0)
                execute_process(
                    WORKING_DIRECTORY ${absoluteParentPath}
                    COMMAND git clone --filter=tree:0 ${recursive} ${address} ${folder}
                    OUTPUT_VARIABLE output
                    ERROR_VARIABLE error
                    RESULT_VARIABLE result
                )
                if(NOT ${result} EQUAL 0)
                    message(FATAL_ERROR "fetch_git: ${error}")
                endif()

                execute_process(
                    WORKING_DIRECTORY ${absolutePath}
                    COMMAND git checkout ${recursive} ${tag}
                    OUTPUT_VARIABLE output
                    ERROR_VARIABLE error
                    RESULT_VARIABLE result
                )
                # Normal + hash
                #   output=
                #   error=Note: switching to '1234567'.
                #         You are in 'detached HEAD' state.
                #   result=0
                # Error 1
                #   output=
                #   error=error: pathspec '1234567' did not match any file(s) known to git
                #   result=1
            endif()
        endif()

        if(NOT ${result} EQUAL 0)
            message(FATAL_ERROR "fetch_git: ${error}")
        endif()

    else()
        execute_process(
            WORKING_DIRECTORY ${absolutePath}
            COMMAND git checkout ${recursive} ${tag}
            OUTPUT_VARIABLE output
            ERROR_VARIABLE error
            RESULT_VARIABLE result
        )
        # Error 1 (no match)
        #   output=
        #   error=error: pathspec '2.5.1' did not match any file(s) known to git
        #   result=1
        if(NOT ${result} EQUAL 0)
            message("fetch_git: fetching \"${relativePath}\"...")
            file(REMOVE "${absolutePath}/.git/index.lock")

            execute_process(
                WORKING_DIRECTORY ${absolutePath}
                COMMAND git fetch --all --tags ${recursive}
                OUTPUT_VARIABLE output
                ERROR_VARIABLE error
                RESULT_VARIABLE result
            )
            if(NOT ${result} EQUAL 0)
                message(FATAL_ERROR "fetch_git: ${error}")
            endif()

            execute_process(
                WORKING_DIRECTORY ${absolutePath}
                COMMAND git checkout ${recursive} --force ${tag}
                OUTPUT_VARIABLE output
                ERROR_VARIABLE error
                RESULT_VARIABLE result
            )
        endif()

        if(NOT ${result} EQUAL 0)
            message(FATAL_ERROR "fetch_git: ${error}")
        endif()

    endif()

    message("fetch_git: \"${relativePath}\" is ready")
endfunction(fetch_git)


# @param[out] OUT_RESULT        Resulting output of our command
# @param      COMMAND_          Our git command
function(git_do_command OUT_RESULT COMMAND_)
    set(_execute_command git ${COMMAND_} ${ARGN})

    execute_process(COMMAND ${_execute_command}
        WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
        OUTPUT_VARIABLE output
        ERROR_VARIABLE error_output
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )

    if(NOT error_output STREQUAL "")
        set(${OUT_RESULT} ${error_output} PARENT_SCOPE)
        return()
    endif()
    set(${OUT_RESULT} ${output} PARENT_SCOPE)
endfunction(git_do_command)


# @param[out] OUT_BRANCH         Resulting name of the current branch if not detached
function(git_branch OUT_BRANCH)
    git_do_command(output rev-parse --abbrev-ref HEAD)
    set(${OUT_BRANCH} ${output} PARENT_SCOPE)
endfunction(git_branch)


# @param      REGEX              Desired regex to match a commit by its message
# @param[out] OUT_COMMITS_COUNT  Resulting number of commits from HEAD to the first matched commit
# @param[out] GIT_COMMIT_HASH    Resulting hash of the first matched commit
function(git_commits_count_by_regex REGEX OUT_COMMITS_COUNT)
    git_do_command(commit_hash rev-list HEAD --grep=\"${REGEX}\" -n 1)
    if("${commit_hash}" STREQUAL "")
        message(FATAL_ERROR "[git_commits_count_by_regex] Bad git revision")
    endif()
    git_do_command(output rev-list --count HEAD ^${commit_hash})

    set(${OUT_COMMITS_COUNT} ${output} PARENT_SCOPE)
    set(${GIT_COMMIT_HASH} ${commit_hash} PARENT_SCOPE)
endfunction(git_commits_count_by_regex)

# @param      TAG                Desired tag to counting to
# @param[out] OUT_COMMITS_COUNT  Resulting number of commits to the desired tag
function(git_commits_count_by_tag TAG OUT_COMMITS_COUNT)
    git_do_command(output rev-list --count HEAD ^${TAG})
    set(${OUT_COMMITS_COUNT} ${output} PARENT_SCOPE)
endfunction(git_commits_count_by_tag)


#   ██████  ████████     ██    ██ ████████ ██ ██      ██ ████████ ███████ ███████
#  ██    ██    ██        ██    ██    ██    ██ ██      ██    ██    ██      ██
#  ██    ██    ██        ██    ██    ██    ██ ██      ██    ██    █████   ███████
#  ██ ▄▄ ██    ██        ██    ██    ██    ██ ██      ██    ██    ██           ██
#   ██████     ██         ██████     ██    ██ ███████ ██    ██    ███████ ███████
#      ▀▀

# @param SOURCES    Directory where lupdate will look for C++ sources
# @param TS_FILES   List of generated *.ts files
# @param QM_DIR     Directory for generated *.qm files
function(qt5_create_ts_and_qm)
    set(options)
    set(oneValueArgs SOURCES QM_DIR)
    set(multiValueArgs TS_FILES)
    cmake_parse_arguments(arg "${options}" "${oneValueArgs}" "${multiValueArgs}" ${ARGN})

    file(MAKE_DIRECTORY "${arg_QM_DIR}")

    foreach(tsFile ${arg_TS_FILES})
        get_filename_component(tsFileName "${tsFile}" NAME_WLE)
        #add_custom_command(
        #    TARGET ${PROJECT_NAME} PRE_BUILD
        #    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        #    COMMAND "${Qt5Path}/bin/lupdate"
        #    ARGS -locations none ${arg_SOURCES} -ts ${tsFile}
        #)
        #add_custom_command(
        #    TARGET ${PROJECT_NAME} PRE_BUILD
        #    DEPENDS "${tsFile}"
        #    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        #    COMMAND "${Qt5Path}/bin/lrelease"
        #    ARGS ${tsFile} -qm ${arg_QM_DIR}/${tsFileName}.qm
        #)

        add_custom_command(
            TARGET ${PROJECT_NAME} PRE_BUILD
            COMMAND ${CMAKE_COMMAND}
                -DRUN=qt5_create_ts_and_qm

                -DLUPDATE=${Qt5Path}/bin/lupdate
                -DLRELEASE=${Qt5Path}/bin/lrelease
                -DWORKDIR=${CMAKE_CURRENT_SOURCE_DIR}
                -DDIRECTORY=${arg_SOURCES}
                -DTSFILE=${tsFile}
                -DQMFILE=${arg_QM_DIR}/${tsFileName}.qm

                -P ${CMAKE_SOURCE_DIR}/CMakeUtils.cmake
        )
    endforeach()
endfunction(qt5_create_ts_and_qm)

function(__qt5_create_ts_and_qm_impl)
    # lupdate directory -ts file.ts -locations none
    execute_process(
        WORKING_DIRECTORY ${WORKDIR}
        COMMAND ${LUPDATE} -locations none ${DIRECTORY} -ts ${TSFILE}
        OUTPUT_VARIABLE result
    )
    if("${result}" STREQUAL "")
        return()
    endif()

    # Found 0 source text(s) (0 new and 0 already existing)
    string(REGEX MATCH "([0-9]+)[ a-z()]+([0-9]+)[ a-z()]+([0-9]+)" result ${result})
    message("lupdate: ${CMAKE_MATCH_1} found, ${CMAKE_MATCH_2} new, ${CMAKE_MATCH_3} exists")

    if(EXISTS "${WORKDIR}/${QMFILE}" AND "${CMAKE_MATCH_2}" STREQUAL "0")
        #NOTE: Remove *.qm files after editing *.ts files!
        return()
    endif()

    # lrelease file.ts -qm file.qm
    execute_process(
        WORKING_DIRECTORY ${WORKDIR}
        COMMAND ${LRELEASE} ${TSFILE} -qm ${QMFILE}
        OUTPUT_VARIABLE result
    )
    if("${result}" STREQUAL "")
        return()
    endif()

    # Generated 0 translation(s) (0 finished and 0 unfinished)
    #string(REGEX MATCH "([0-9]+)[ a-z()]+([0-9]+)[ a-z()]+([0-9]+)" result ${result})
    message("lrelease: ${QMFILE}")
endfunction(__qt5_create_ts_and_qm_impl)


function(__find_gcc_qt5 qtVersion)
    set(qtPath "~/Qt/${qtVersion}/gcc_64")
    if(EXISTS "${qtPath}")
        set(Qt5x64Path "${qtPath}" PARENT_SCOPE)
    else()
        set(qtPath "")
    endif()

    if(NOT "${qtPath}" STREQUAL "")
        if(${BUILD_ARCH} STREQUAL "x64")
            set(Qt5_DIR "${qtPath}/lib/cmake/Qt5" PARENT_SCOPE)
        endif()
        message("Qt5x64Path: ${qtPath}")
    endif()
endfunction(__find_gcc_qt5)

function(__find_msvc_qt5 drives qtVersion)
    foreach(drive ${drives})
        set(qtPath "${drive}:/Qt/${qtVersion}/msvc2019")
        if(EXISTS "${qtPath}")
            set(Qt5x32Path "${qtPath}" PARENT_SCOPE)
            break()
        endif()
        set(qtPath "${drive}:/Qt/${qtVersion}/msvc2017")
        if(EXISTS "${qtPath}")
            set(Qt5x32Path "${qtPath}" PARENT_SCOPE)
            break()
        endif()
        set(qtPath "")
    endforeach(drive)
    if(NOT "${qtPath}" STREQUAL "")
        if(CMAKE_SIZEOF_VOID_P EQUAL 4)
            set(Qt5_DIR "${qtPath}/lib/cmake/Qt5" PARENT_SCOPE)
        endif()
        message("Qt5x32Path: ${qtPath}")
    endif()

    foreach(drive ${drives})
        set(qtPath "${drive}:/Qt/${qtVersion}/msvc2019_64")
        if(EXISTS "${qtPath}")
            set(Qt5x64Path "${qtPath}" PARENT_SCOPE)
            break()
        endif()
        set(qtPath "${drive}:/Qt/${qtVersion}/msvc2017_64")
        if(EXISTS "${qtPath}")
            set(Qt5x64Path "${qtPath}" PARENT_SCOPE)
            break()
        endif()
        set(qtPath "")
    endforeach(drive)
    if(NOT "${qtPath}" STREQUAL "")
        if(CMAKE_SIZEOF_VOID_P EQUAL 8)
            set(Qt5_DIR "${qtPath}/lib/cmake/Qt5" PARENT_SCOPE)
        endif()
        message("Qt5x64Path: ${qtPath}")
    endif()
endfunction(__find_msvc_qt5)


#  ██████   █████   ██████ ██   ██ ████████ ██████   █████   ██████ ███████     ██    ██ ████████ ██ ██      ██ ████████ ███████ ███████
#  ██   ██ ██   ██ ██      ██  ██     ██    ██   ██ ██   ██ ██      ██          ██    ██    ██    ██ ██      ██    ██    ██      ██
#  ██████  ███████ ██      █████      ██    ██████  ███████ ██      █████       ██    ██    ██    ██ ██      ██    ██    █████   ███████
#  ██   ██ ██   ██ ██      ██  ██     ██    ██   ██ ██   ██ ██      ██          ██    ██    ██    ██ ██      ██    ██    ██           ██
#  ██████  ██   ██  ██████ ██   ██    ██    ██   ██ ██   ██  ██████ ███████      ██████     ██    ██ ███████ ██    ██    ███████ ███████

# @param targetName                     Target name for which the symbols will be dumped.
# @param toPath             (optional)  "workdir/{to/Path}.sym|pdb.zip"
#        -/-                "WORKDIR":  "workdir/bin_{arch}/{fileName}.sym|pdb.zip"
#        -/-                  default:  "build/{type}/{fileName}.sym|pdb.zip"
# @global BREAKPAD_DUMP_SYMS     (ELF)  Path to the Breakpad's dump_syms executable.
# @global CMAKE_STRIP  (ELF, optional)  Path to the strip executable if the target platform is different.
function(dump_syms_and_strip targetName) # toPath
    set(argIdx -1)
    foreach(arg ${ARGN})
        math(EXPR argIdx "${argIdx}+1")
        if(${argIdx} EQUAL 0)
            set(toPath "${arg}")
        else()
            message(FATAL_ERROR "dump_syms_and_strip: wrong aguments number for \"${targetName}\"")
        endif()
    endforeach()

    get_target_property(targetType ${targetName} TYPE)
    if(NOT "${targetType}" MATCHES "(EXECUTABLE|SHARED_LIBRARY|MODULE_LIBRARY)")
        message(FATAL_ERROR "dump_syms_and_strip: \"${targetName}\" must be EXECUTABLE or SHARED_LIBRARY or MODULE_LIBRARY")
    endif()
    get_target_property(wasTheCopyBefore ${targetName} copy_release_binary)
    if(wasTheCopyBefore)
        message(WARNING "dump_syms_and_strip: called after copy_release_binary")
    endif()

    if("${CMAKE_BUILD_TYPE}" STREQUAL "Debug")
        return()
    endif()

    get_target_output_name(${targetName} fileName fileExt)
    if("${toPath}" STREQUAL "WORKDIR")
        set(toPath "${CMAKE_SOURCE_DIR}/workdir/bin_${BUILD_ARCH}/${fileName}")
    elseif("${toPath}" STREQUAL "")
        set(toPath "${fileName}")
    else()
        set(toPath "${CMAKE_SOURCE_DIR}/workdir/${toPath}")
    endif()

    if(${BUILD_PLATFORM} STREQUAL "Windows")
        if(NOT "${BREAKPAD_DUMP_SYMS}" STREQUAL "")
            message(WARNING "dump_syms_and_strip: BREAKPAD_DUMP_SYMS is specified but not needed on Windows")
        endif()

        cmake_minimum_required(VERSION 3.18)
        add_custom_command(
            VERBATIM
            TARGET ${targetName} POST_BUILD
            WORKING_DIRECTORY "${BUILD_DIRECTORY}"
            COMMAND ${CMAKE_COMMAND}
                -DRUN=windows_pdb_zip

                -DPDB_FILE=${BUILD_DIRECTORY}/${fileName}.pdb
                -DTARGET_FILE_NAME=${fileName}
                -DTO_PATH=${toPath}

                -P ${CMAKE_SOURCE_DIR}/CMakeUtils.cmake
        )
    elseif(${BUILD_PLATFORM} STREQUAL "Linux")
        if("${BREAKPAD_DUMP_SYMS}" STREQUAL "")
            if(EXISTS "${BUILD_DIRECTORY}/breakpad_dump_syms")
                set(BREAKPAD_DUMP_SYMS "${BUILD_DIRECTORY}/breakpad_dump_syms")
            elseif(EXISTS "${BUILD_DIRECTORY}/dump_syms")
                set(BREAKPAD_DUMP_SYMS "${BUILD_DIRECTORY}/dump_syms")
            else()
                message(WARNING "dump_syms_and_strip: BREAKPAD_DUMP_SYMS is not specified")
                return()
            endif()
        endif()
        if(NOT EXISTS "${BREAKPAD_DUMP_SYMS}")
            message(FATAL_ERROR "dump_syms_and_strip: dump_syms is not found (path: ${BREAKPAD_DUMP_SYMS})")
        endif()

        cmake_minimum_required(VERSION 3.18)
        add_custom_command(
            VERBATIM
            TARGET ${targetName} POST_BUILD
            WORKING_DIRECTORY "${BUILD_DIRECTORY}"
            COMMAND ${CMAKE_COMMAND}
                -DRUN=breakpad_dump_and_strip

                -DBREAKPAD_DUMP_SYMS=${BREAKPAD_DUMP_SYMS}
                -DCMAKE_STRIP=${CMAKE_STRIP}
                -DTARGET_FILE_NAME=${fileName}
                -DTARGET_FILE_EXT=${fileExt}
                -DTO_PATH=${toPath}

                -P ${CMAKE_SOURCE_DIR}/CMakeUtils.cmake
        )
    else()
        message(WARNING "dump_syms_and_strip: ${BUILD_PLATFORM} platform has not been tested")
    endif()
endfunction(dump_syms_and_strip)

function(__windows_pdb_zip)
    cmake_minimum_required(VERSION 3.18)
    if(NOT EXISTS "${PDB_FILE}")
        message(FATAL_ERROR "dump_syms_and_strip: pdb is not found (path: ${PDB_FILE})")
    endif()
    file(ARCHIVE_CREATE
        OUTPUT "${TO_PATH}.pdb.zip"
        PATHS "${PDB_FILE}"
        FORMAT zip
    )
    message("${TARGET_FILE_NAME}.pdb.zip created")
endfunction(__windows_pdb_zip)

function(__breakpad_dump_and_strip)
    execute_process(
        COMMAND "${BREAKPAD_DUMP_SYMS}" -i "${TARGET_FILE_NAME}${TARGET_FILE_EXT}"
        OUTPUT_VARIABLE result
    )
    # "MODULE Linux arm64 912C385C93DFB00C2B4D31F83BFF5BF90 TARGET_FILE_NAME"
    string(REGEX MATCH "MODULE[ ]+[_a-zA-Z0-9]+[ ]+[_a-zA-Z0-9]+[ ]+([a-zA-Z0-9]+)[ ]+" matched "${result}")
    set(buildId "${CMAKE_MATCH_1}")
    if("${buildId}" STREQUAL "")
        message(FATAL_ERROR "dump_syms_and_strip: can't get the build id from \"${result}\"\n"
            "${BREAKPAD_DUMP_SYMS} -i ${TARGET_FILE_NAME}${TARGET_FILE_EXT}")
    endif()
    message("${TARGET_FILE_NAME}${TARGET_FILE_EXT} build id: ${buildId}")
    file(MAKE_DIRECTORY "symbols/${TARGET_FILE_NAME}${TARGET_FILE_EXT}/${buildId}/")

    execute_process(
        COMMAND "${BREAKPAD_DUMP_SYMS}" "${TARGET_FILE_NAME}${TARGET_FILE_EXT}"
        OUTPUT_VARIABLE result
    )
    file(WRITE "symbols/${TARGET_FILE_NAME}${TARGET_FILE_EXT}/${buildId}/${TARGET_FILE_NAME}${TARGET_FILE_EXT}.sym" "${result}")

    cmake_minimum_required(VERSION 3.18)
    file(ARCHIVE_CREATE
        OUTPUT "${TO_PATH}.sym.zip"
        PATHS "symbols/${TARGET_FILE_NAME}${TARGET_FILE_EXT}/${buildId}/${TARGET_FILE_NAME}${TARGET_FILE_EXT}.sym"
        FORMAT zip
    )
    file(REMOVE_RECURSE "symbols")

    if("${CMAKE_STRIP}" STREQUAL "")
        execute_process(
            COMMAND strip "${TARGET_FILE_NAME}${TARGET_FILE_EXT}"
        )
    else()
        execute_process(
            COMMAND "${CMAKE_STRIP}" "${TARGET_FILE_NAME}${TARGET_FILE_EXT}"
        )
    endif()

    message("${TARGET_FILE_NAME}.sym.zip created")
endfunction(__breakpad_dump_and_strip)


#  ██ ██████  ███████     ██    ██ ████████ ██ ██      ██ ████████ ███████ ███████
#  ██ ██   ██ ██          ██    ██    ██    ██ ██      ██    ██    ██      ██
#  ██ ██   ██ █████       ██    ██    ██    ██ ██      ██    ██    █████   ███████
#  ██ ██   ██ ██          ██    ██    ██    ██ ██      ██    ██    ██           ██
#  ██ ██████  ███████      ██████     ██    ██ ███████ ██    ██    ███████ ███████

function(__write_msvs_launch_vs_json targets)
    set(cfgPath "${CMAKE_SOURCE_DIR}/.vs/launch.vs.json")

    set(json "")
    set(json "${json}{\n")
    set(json "${json}  \"NOTE\": \"This file was generated by CMakeUtils.cmake\",\n")
    set(json "${json}  \"version\": \"0.2.1\",\n")
    set(json "${json}  \"configurations\": [\n")

    macro(add appPath qtPath targetName targetArgs)
        string(REPLACE "/" "\\\\" targetPath "${CMAKE_SOURCE_DIR}/build/${appPath}/${targetName}")
        set(json "${json}    {\n")
        set(json "${json}      \"type\": \"default\",\n")
        set(json "${json}      \"project\": \"CMakeLists.txt\",\n")
        set(json "${json}      \"projectTarget\": \"${targetName}.exe (${targetPath}.exe)\",\n")
        set(json "${json}      \"name\": \" ${targetName}\",\n") # ' ' for placing targets at the top
        set(json "${json}      \"args\": [\n")
        set(json "${json}        \"${targetArgs}\"\n")
        set(json "${json}      ],\n")
        set(json "${json}      \"currentDir\": \"\${workspaceRoot}/workdir\",\n")
        set(json "${json}      \"env\": {\n")
        set(json "${json}        \"PATH\": \"\${env.PATH};${qtPath}/bin\"\n")
        set(json "${json}      }\n")
        set(json "${json}    },\n")
    endmacro(add)

    foreach(target ${targets})
        string(REGEX MATCH "^([-_a-zA-Z0-9]+)[ ]*(.*)$" matched "${target}")
        if(${CMAKE_MATCH_COUNT} EQUAL 0)
            message(FATAL_ERROR "Wrong target format (actual='${target}', expected='name args').")
        endif()

        set(targetName ${CMAKE_MATCH_1})
        set(targetArgs ${CMAKE_MATCH_2})
        string(REPLACE "\"" "\\\\\"" targetArgs "${targetArgs}")
        #message("targetName=${targetName} targetArgs=[${targetArgs}]")

        add("x64-Debug-Windows/Debug"              "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("x64-DebugSan-Windows/Debug"           "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("arm64-Debug-Windows/Debug"            "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("arm64-DebugSan-Windows/Debug"         "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("x32-Debug-Windows/Debug"              "${Qt5x32Path}" "${targetName}" "${targetArgs}")
        add("x32-DebugSan-Windows/Debug"           "${Qt5x32Path}" "${targetName}" "${targetArgs}")

        add("x64-Release-Windows/RelWithDebInfo"   "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("arm64-Release-Windows/RelWithDebInfo" "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("x32-Release-Windows/RelWithDebInfo"   "${Qt5x32Path}" "${targetName}" "${targetArgs}")

        add("x64-Debug-Windows"                    "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("x64-DebugSan-Windows"                 "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("arm64-Debug-Windows"                  "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("arm64-DebugSan-Windows"               "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("x32-Debug-Windows"                    "${Qt5x32Path}" "${targetName}" "${targetArgs}")
        add("x32-DebugSan-Windows"                 "${Qt5x32Path}" "${targetName}" "${targetArgs}")

        add("x64-Release-Windows"                  "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("arm64-Release-Windows"                "${Qt5x64Path}" "${targetName}" "${targetArgs}")
        add("x32-Release-Windows"                  "${Qt5x32Path}" "${targetName}" "${targetArgs}")
    endforeach()

    set(json "${json}  ]\n")
    set(json "${json}}\n")

    string(SHA256 jsonHash "${json}")
    if("${launchVsJsonHash}" STREQUAL "${jsonHash}")
        return()
    endif()
    set(launchVsJsonHash "${jsonHash}" CACHE INTERNAL "")

    message("Write ${cfgPath}")
    file(WRITE "${cfgPath}" "reload") # Reload the config by using some JSON-error
    file(WRITE "${cfgPath}" "${json}")
endfunction(__write_msvs_launch_vs_json)


# CPU leak by:
#  "C:/Program Files/Microsoft Visual Studio/2022/Community/Common7/ServiceHub/Hosts/ServiceHub.Host.Dotnet.arm64/ServiceHub.IndexingService.exe"
# Memory leak in:
#  "C:/..../myproject/.vs/myproject/FileContentIndex/merges"
# https://stackoverflow.com/questions/72237599/how-to-disable-that-new-filecontentindex-folder-and-vsidx-files-in-vs-2022
# "C:/Program Files/Microsoft Visual Studio/2022/Community/Common7/IDE/CommonExtensions/Microsoft/Editor/ServiceHub/Indexing.servicehub.service.json"
function(__crutch_for_msvs_bug_with_merges)
    get_filename_component(absolutePatentPath "${CMAKE_SOURCE_DIR}/../" ABSOLUTE)
    set(absolutePath "${CMAKE_SOURCE_DIR}")
    string(LENGTH ${absolutePatentPath} length)
    math(EXPR length "${length}+1")
    string(SUBSTRING ${absolutePath} ${length} -1 folder)
    set(mergesPath "${CMAKE_SOURCE_DIR}/.vs/${folder}/FileContentIndex/merges")

    if(EXISTS "${mergesPath}/")
        file(REMOVE_RECURSE "${mergesPath}/")
        file(TOUCH "${mergesPath}")
    endif()
endfunction(__crutch_for_msvs_bug_with_merges)


#  ██████  ████████ ██   ██ ███████ ██████      ██    ██ ████████ ██ ██      ██ ████████ ███████ ███████
# ██    ██    ██    ██   ██ ██      ██   ██     ██    ██    ██    ██ ██      ██    ██    ██      ██
# ██    ██    ██    ███████ █████   ██████      ██    ██    ██    ██ ██      ██    ██    █████   ███████
# ██    ██    ██    ██   ██ ██      ██   ██     ██    ██    ██    ██ ██      ██    ██    ██           ██
#  ██████     ██    ██   ██ ███████ ██   ██      ██████     ██    ██ ███████ ██    ██    ███████ ███████

# param      targetName             Target name.
# param[out] targetOutputName       Target output file name without an extension.
# param[out] targetOutputExtension  Target output file extension ("", ".so", ".exe", ".dll", ...).
function(get_target_output_name targetName targetOutputName targetOutputExtension)
    if(NOT TARGET ${targetName})
        message(FATAL_ERROR "get_target_output_name: Target \"${targetName}\" does not exist.")
    endif()

    get_target_property(filePrefix ${targetName} PREFIX)
    get_target_property(targetType ${targetName} TYPE)
    if("${targetType}" STREQUAL "EXECUTABLE")
        set(fileSuffix ${CMAKE_EXECUTABLE_SUFFIX})
    elseif("${targetType}" STREQUAL "SHARED_LIBRARY")
        if(UNIX AND "${filePrefix}" STREQUAL "filePrefix-NOTFOUND")
            set(filePrefix "lib")
        endif()
        set(fileSuffix ${CMAKE_SHARED_LIBRARY_SUFFIX})
        #TODO: macOS FRAMEWORK==TRUE => .framework
    elseif("${targetType}" STREQUAL "STATIC_LIBRARY")
        if(UNIX AND "${filePrefix}" STREQUAL "filePrefix-NOTFOUND")
            set(filePrefix "lib")
        endif()
        set(fileSuffix ${CMAKE_STATIC_LIBRARY_SUFFIX})
    elseif("${targetType}" STREQUAL "MODULE_LIBRARY")
        set(fileSuffix ${CMAKE_SHARED_MODULE_SUFFIX})
    elseif("${targetType}" STREQUAL "INTERFACE_LIBRARY")
        message(FATAL_ERROR "get_target_output_name: Target \"${targetName}\" is INTERFACE_LIBRARY.")
    endif()

    if("${filePrefix}" STREQUAL "filePrefix-NOTFOUND")
        set(filePrefix "")
    endif()
    get_target_property(fileName ${targetName} OUTPUT_NAME)
    if("${fileName}" STREQUAL "fileName-NOTFOUND")
        set(fileName ${filePrefix}${targetName})
    endif()
    set(${targetOutputName} "${fileName}" PARENT_SCOPE)
    set(${targetOutputExtension} "${fileSuffix}" PARENT_SCOPE)
endfunction(get_target_output_name)


# @param      targetName          Target name to get its applied C++ version.
# @param[out] appliedCxxStandard  Examples:
#       c++98 c++03 c++11 c++14 c++17 c++20 c++23 c++26 c++29
#                   c++0x c++1y c++1z c++2a c++2b c++2c c++2d
function(get_target_cxx_standard targetName appliedCxxStandard)
    if(NOT TARGET ${targetName})
        message(FATAL_ERROR "get_target_cxx_standard: Target \"${targetName}\" does not exist.")
    endif()

    get_target_property(desired ${targetName} CXX_STANDARD)
    if(desired STREQUAL "CXX_STANDARD-NOTFOUND" OR desired STREQUAL "")
        set(desired ${CMAKE_CXX_STANDARD})
    endif()

    get_target_property(withExtensions ${targetName} CXX_EXTENSIONS)
    if(withExtensions STREQUAL "CXX_EXTENSIONS-NOTFOUND" OR withExtensions STREQUAL "")
        set(withExtensions ${CMAKE_CXX_EXTENSIONS})
    endif()

    if(CMAKE_CXX_COMPILER_ID MATCHES "GNU")
        #   98: always  |  03: always  |  11: >=4.7  |  14: >=5.1
        #   17: >=7.0   |  20: >=10.0  |  23: >=13.0 |  26: > 16.0
        set(applied "${desired}")
        if(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "4.7")
            if(desired GREATER_EQUAL 11)
                set(applied "0x")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "5.1")
            if(desired GREATER_EQUAL 14)
                set(applied "1y")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "7.0")
            if(desired GREATER_EQUAL 17)
                set(applied "1z")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "10.0")
            if(desired GREATER_EQUAL 20)
                set(applied "2a")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "13.0")
            if(desired GREATER_EQUAL 23)
                set(applied "2b")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "17.0")
            if(desired GREATER_EQUAL 26)
                set(applied "2c")
            endif()
        endif()
        if(withExtensions)
            set(applied "GNU++${applied}")
        else()
            set(applied "C++${applied}")
        endif()
    elseif(CMAKE_CXX_COMPILER_ID MATCHES "Clang|AppleClang")
        #   98: always  |  03: always  |  11: >=3.0  |  14: >=3.4
        #   17: >=5.0   |  20: >=10.0  |  23: >=17.0 |  26: > 22.0
        set(applied "${desired}")
        if(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "3.0")
            if(desired GREATER_EQUAL 11)
                set(applied "0x")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "3.4")
            if(desired GREATER_EQUAL 14)
                set(applied "1y")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "5.0")
            if(desired GREATER_EQUAL 17)
                set(applied "1z")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "10.0")
            if(desired GREATER_EQUAL 20)
                set(applied "2a")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "17.0")
            if(desired GREATER_EQUAL 23)
                set(applied "2b")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "23.0")
            if(desired GREATER_EQUAL 26)
                set(applied "2c")
            endif()
        endif()
        if(withExtensions)
            set(applied "GNU++${applied}")
        else()
            set(applied "C++${applied}")
        endif()
    elseif(CMAKE_CXX_COMPILER_ID MATCHES "MSVC")
        #   < 19.00.24215  (pre-VS2015 U3)  — no /std: flag
        set(applied "${desired}")
        if(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "19.00.24215") # pre-VS2015 U3
            if(desired GREATER_EQUAL 11)
                set(applied "0x")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "19.10") # VS2017 15.0
            if(desired GREATER_EQUAL 14)
                set(applied "1y")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "19.14") # VS2017 15.7
            if(desired GREATER_EQUAL 17)
                set(applied "1z")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "19.29") # VS2019 16.11
            if(desired GREATER_EQUAL 20)
                set(applied "2a")
            endif()
        elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "19.52") # VS2026 18.?
            if(desired GREATER_EQUAL 23)
                set(applied "2b")
            endif()
        #elseif(CMAKE_CXX_COMPILER_VERSION VERSION_LESS "19.??") # VS20?? ??.?
            elseif(desired GREATER_EQUAL 26)
                set(applied "2c")
            #endif()
        endif()
        if(applied MATCHES "98|03|11" AND CMAKE_CXX_COMPILER_VERSION VERSION_GREATER_EQUAL "19.10")
            set(applied "14")
        endif()
        set(applied "C++${applied}")
    else()
        set(applied "C++??")
        message(WARNING "get_target_cxx_standard: Unknown compiler ${CMAKE_CXX_COMPILER_ID}")
    endif()
    set(${appliedCxxStandard} "${applied}" PARENT_SCOPE)
endfunction(get_target_cxx_standard)


# @param targetName          Target name for which the binary will be copied.
# @param toPath              "workdir/{to/Path}.ext"
#        -/-     "WORKDIR":  "workdir/bin_{arch}/{targetOutputName}.ext"
function(copy_release_binary targetName toPath)
    get_target_property(targetType ${targetName} TYPE)
    if(NOT "${targetType}" MATCHES "(EXECUTABLE|SHARED_LIBRARY)")
        message(FATAL_ERROR "copy_release_binary: \"${targetName}\" must be EXECUTABLE or SHARED_LIBRARY")
    endif()

    if("${CMAKE_BUILD_TYPE}" STREQUAL "Debug")
        return()
    endif()

    get_target_output_name(${targetName} fileName fileExt)
    set(fullFrom "${BUILD_DIRECTORY}/${fileName}${fileExt}")
    if("${toPath}" STREQUAL "WORKDIR")
        set(fullTo "${CMAKE_SOURCE_DIR}/workdir/bin_${BUILD_ARCH}/${fileName}${fileExt}")
    else()
        set(fullTo "${CMAKE_SOURCE_DIR}/workdir/${toPath}${fileExt}")
    endif()

    add_custom_command(
        TARGET ${targetName} POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different "${fullFrom}" "${fullTo}"
    )
    set_target_properties(${targetName} PROPERTIES copy_release_binary TRUE)
endfunction(copy_release_binary)


# @param path     Target file path.
# @param content  Content generated during the configure.
# @note           Writes the file only when it does not exist or when the hash
#                 of the generated content differs from the cached hash
function(file_write_changes path content)
    string(SHA256 contentHash "${content}")
    string(MD5 pathMd5 "${path}")
    string(SUBSTRING "${pathMd5}" 0 8 pathHash)
    string(MAKE_C_IDENTIFIER "${path}" pathId)
    set(hashVar "file_write_changes_${pathId}_${pathHash}")
    if(EXISTS "${path}" AND "${${hashVar}}" STREQUAL "${contentHash}")
        return()
    endif()
    file(WRITE "${path}" "${content}")
    set(${hashVar} "${contentHash}" CACHE INTERNAL "")
    message("Write ${path}")
endfunction(file_write_changes)


# @param      path  Path to the executable to inspect.
# @param[out] arch  The file architecture ("", "arm64", "x64", "arm32", "x32")
function(check_file_arch path arch)
    set(fileArch "")
    file(READ "${path}" head HEX LIMIT 128)
    string(TOUPPER "${head}" head)
    string(SUBSTRING "${head}" 0 4 magic)
    if(magic STREQUAL "4D5A") # "MZ": PE
        string(SUBSTRING "${head}" 120 2 b0)
        string(SUBSTRING "${head}" 122 2 b1)
        string(SUBSTRING "${head}" 124 2 b2)
        string(SUBSTRING "${head}" 126 2 b3)
        math(EXPR peoff "0x${b3}${b2}${b1}${b0}" OUTPUT_FORMAT DECIMAL)
        file(READ "${path}" mach HEX OFFSET ${peoff} LIMIT 6)
        string(TOUPPER "${mach}" mach)
        string(SUBSTRING "${mach}" 8 2 m0)
        string(SUBSTRING "${mach}" 10 2 m1)
        math(EXPR machine "0x${m1}${m0}" OUTPUT_FORMAT DECIMAL)
        if(machine EQUAL 43620) # 0xAA64
            set(fileArch "arm64")
        elseif(machine EQUAL 452 OR machine EQUAL 448) # 0x01C4, 0x01C0
            set(fileArch "arm32")
        elseif(machine EQUAL 34404) # 0x8664
            set(fileArch "x64")
        elseif(machine EQUAL 332) # 0x014C
            set(fileArch "x32")
        endif()
    elseif(magic STREQUAL "7F454C46") # ELF
        string(SUBSTRING "${head}" 36 4 m_le) # e_machine, 2 bytes LE
        string(SUBSTRING "${m_le}" 0 2 m0)
        string(SUBSTRING "${m_le}" 2 2 m1)
        math(EXPR machine "0x${m1}${m0}" OUTPUT_FORMAT DECIMAL)
        if(machine EQUAL 183) # EM_AARCH64
            set(fileArch "arm64")
        elseif(machine EQUAL 62) # EM_X86_64
            set(fileArch "x64")
        elseif(machine EQUAL 40) # EM_ARM
            set(fileArch "arm32")
        elseif(machine EQUAL 3) # EM_386
            set(fileArch "x32")
        endif()
    elseif(magic STREQUAL "CFFAEDFE") # Mach-O 64
        string(SUBSTRING "${head}" 8 8 ct) # cputype, 4 bytes LE
        if(ct STREQUAL "0C000001") # CPU_TYPE_ARM64
            set(fileArch "arm64")
        elseif(ct STREQUAL "07000001") # CPU_TYPE_X86_64
            set(fileArch "x64")
        endif()
    endif()
    set(${arch} "${fileArch}" PARENT_SCOPE)
endfunction(check_file_arch)


#  ███████ ███    ██ ████████ ██████  ██    ██     ██████   ██████  ██ ███    ██ ████████ ███████
#  ██      ████   ██    ██    ██   ██  ██  ██      ██   ██ ██    ██ ██ ████   ██    ██    ██
#  █████   ██ ██  ██    ██    ██████    ████       ██████  ██    ██ ██ ██ ██  ██    ██    ███████
#  ██      ██  ██ ██    ██    ██   ██    ██        ██      ██    ██ ██ ██  ██ ██    ██         ██
#  ███████ ██   ████    ██    ██   ██    ██        ██       ██████  ██ ██   ████    ██    ███████

if("${RUN}" STREQUAL "")
    if("${CMAKE_SOURCE_DIR}" STREQUAL "${CMAKE_BINARY_DIR}")
        message(FATAL_ERROR
            "In-source builds not allowed. Please use a build directory.\n"
            "For example: \"build/.cmake/x64-Release-Linux\""
        )
    else()
        message("${CMAKE_BINARY_DIR}")
    endif()

    if("${CMAKE_BUILD_TYPE}" STREQUAL "")
        set(default_build_type "RelWithDebInfo")
        set(CMAKE_BUILD_TYPE "RelWithDebInfo")
    endif()

elseif("${RUN}" STREQUAL "qt5_create_ts_and_qm")
    __qt5_create_ts_and_qm_impl()

elseif("${RUN}" STREQUAL "windows_pdb_zip")
    __windows_pdb_zip()

elseif("${RUN}" STREQUAL "breakpad_dump_and_strip")
    __breakpad_dump_and_strip()

endif()
