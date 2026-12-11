# lint_cmake: skip

# CMake Linter
# https://github.com/yurablok/cmake-cpp-template
#
# History:
# v0.1   2025-Dec-14    Beginning.

# https://github.com/cmake-lint/cmake-lint
# lint_cmake: <+/-/!><filter1>, <+/-/!><filter2>
# set(lint_cmake "<+/-/!><filter1>, <+/-/!><filter2>"
#
# convention/filename
# linelength
# package/consistency
# readability/logic
# readability/mixedcase
# readability/wonkycase
# syntax
# whitespace/eol
# whitespace/extra
# whitespace/indent
# whitespace/mismatch
# whitespace/newline
# whitespace/tabs
#

function(__processLine L line)
#[[

]]
    #message("L${L}: ${line}")
    set(s "[\\r\\n\\t\\f\\v ]")
    set(w "[a-zA-Z0-9_]")
    set(p "[a-zA-Z0-9_\\/\\\\ \\.\\$\\{\\}\\:\\<\\>]")
    #set(p "[A-Za-z0-9_\\\/\.\{\}:<>]")

    #string(REGEX MATCH "^(${s}*)include\((\"?)(${p}+)(\"?)\).*" _ "${line}")
    #string(REGEX MATCH "^(${s}*)include\\(.*" _ "${line}")
    #string(REGEX MATCH "^([\\r\\n\\t\\f\\v ]*)include\\(.*" _ "${line}")
    string(REGEX MATCH "^${s}*include\\((\\\"?)(${p}*)(\\\"?)\\).*" _ "${line}")
    if(NOT "${CMAKE_MATCH_0}" STREQUAL "")
        message("CMAKE_MATCH_0: ${CMAKE_MATCH_0}")
        message("CMAKE_MATCH_1: ${CMAKE_MATCH_1}")
        message("CMAKE_MATCH_2: ${CMAKE_MATCH_2}")
        message("CMAKE_MATCH_3: ${CMAKE_MATCH_3}")
        __processFile("${CMAKE_MATCH_2}")
    endif()
    #message("Full match: ${CMAKE_MATCH_0}")
endfunction(__processLine)

function(__processFile filePath)
    string(CONFIGURE "${filePath}" filePath)
    #message("----- Debug: ${filePath} -----")
    #file(REAL_PATH "${filePath}" filePath)
    #file(TO_CMAKE_PATH "${filePath}" filePath)
    get_filename_component(filePath "${filePath}" REALPATH)
    if(NOT EXISTS "${filePath}")
        return()
    endif()
    file(RELATIVE_PATH filePath "${CMAKE_SOURCE_DIR}" "${filePath}")
    message("----- Checking: ${filePath} -----")
    file(READ "${filePath}" fileContent) # Can: "file failed to open for reading"

    string(REPLACE "\r\n" "\n" fileContent "${fileContent}")
    string(REPLACE "\r"   "\n" fileContent "${fileContent}")

    set(L 0)
    while(TRUE)
        string(FIND "${fileContent}" "\n" newlinePos)
        if(newlinePos EQUAL -1 OR "${fileContent}" STREQUAL "")
            break()
        endif()
        string(SUBSTRING "${fileContent}" 0 ${newlinePos} line)

        math(EXPR L "${L} + 1")
        __processLine(${L} "${line}")

        math(EXPR newlinePos "${newlinePos} + 1")
        string(SUBSTRING "${fileContent}" ${newlinePos} -1 fileContent)
    endwhile()
endfunction(__processFile)

function(CMakeLinter)
    if(NOT "${CMAKE_SOURCE_DIR}" STREQUAL "${CMAKE_CURRENT_SOURCE_DIR}")
        message(WARNING "CMakeLinter.cmake is not in the root.")
        return()
    endif()

    message("----- Running CMakeLinter v0.1 -----")
    string(TIMESTAMP begin_s "%s")
    __processFile("${CMAKE_CURRENT_SOURCE_DIR}/CMakeLists.txt")
    string(TIMESTAMP end_s "%s")
    math(EXPR dt_s "${end_s} - ${begin_s}")
    message("----- Finished CMakeLinter in ${dt_s} s -----")
    #__processLine(0 "include(\"\${CMAKE_SOURCE_DIR}/tests/CMakeLinter.cmake\")")
    #string(CONFIGURE "\${CMAKE_SOURCE_DIR}/test.cmake" test)
    #message("----- test ${test} -----")
endfunction(CMakeLinter)

CMakeLinter()
