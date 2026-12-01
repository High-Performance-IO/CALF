cmake_minimum_required(VERSION 3.16)
project(CALF VERSION 0.3.1 LANGUAGES CXX)

# -------------------------------------------------------------------------
#  Options & Defaults
# -------------------------------------------------------------------------
set(_CALF_IS_TOP_LEVEL OFF)
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    set(_CALF_IS_TOP_LEVEL ON)
endif()

option(CALF_LOG "Enable CALF logging globally by default" ON)
option(CALF_TESTS "Enable CALF unit tests" OFF)
option(CALF_PYTHON_TESTS "Enable CALF Python binding tests" ${CALF_TESTS})
option(CALF_BUILD_PYTHON_BINDINGS "Build Python bindings for CALF" OFF)
option(CALF_PROTOBUF "Build the Google Protobuf C++ logging component. Fallback to JSON logging when turned OFF" ON)
option(CALF_PROTOBUF_FETCH "Fetch Protobuf when an installation is unavailable" ON)
option(CALF_PROTOBUF_FORCE_FETCH "Fetch Protobuf even when it is installed" OFF)
option(CALF_PROTOBUF_REGENERATE "Add the calf_regenerate_protobuf target" OFF)
option(CALF_INSTALL "Install CALF headers, libraries, and CMake package files" ${_CALF_IS_TOP_LEVEL})

include(GNUInstallDirs)

set(CALF_DEFAULT_COMPONENT_NAME "calf" CACHE STRING "Fallback component name")
set(CALF_DEFAULT_LOG_DIR_NAME "./calf_logs" CACHE STRING "Fallback default log dir name")

add_library(calf_headers INTERFACE)
add_library(calf::headers ALIAS calf_headers)
add_library(calf::stl ALIAS calf_headers)
add_library(calf::syscall ALIAS calf_headers)
target_include_directories(calf_headers INTERFACE
        "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
        "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
if(CALF_LOG)
    target_compile_definitions(calf_headers INTERFACE CALF_LOG)
endif()

set_target_properties(calf_headers PROPERTIES CALF_INCLUDE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
set(_CALF_PROTOBUF_EXTERNAL FALSE)

# ---------------------------------------------------------------------------
#  Protobuf component
# ---------------------------------------------------------------------------
if(CALF_PROTOBUF)
    if(NOT CALF_PROTOBUF_FORCE_FETCH)
        find_package(Protobuf CONFIG QUIET)
        if(NOT Protobuf_FOUND)
            find_package(Protobuf QUIET)
        endif()
        if(Protobuf_FOUND AND NOT TARGET protobuf::protoc)
            set(Protobuf_FOUND FALSE)
        endif()
    endif()
    if(CALF_PROTOBUF_FORCE_FETCH OR NOT Protobuf_FOUND)
        if(NOT CALF_PROTOBUF_FETCH AND NOT CALF_PROTOBUF_FORCE_FETCH)
            message(FATAL_ERROR "Protobuf with protoc is not installed and CALF_PROTOBUF_FETCH=OFF")
        endif()
        include(FetchContent)
        set(CMAKE_CXX_STANDARD 17)
        set(CMAKE_CXX_STANDARD_REQUIRED ON)
        set(CMAKE_POSITION_INDEPENDENT_CODE ON)
        if(DEFINED BUILD_TESTING)
            set(_CALF_SAVED_BUILD_TESTING "${BUILD_TESTING}")
            set(_CALF_BUILD_TESTING_WAS_DEFINED ON)
        endif()
        set(BUILD_TESTING OFF)
        set(protobuf_BUILD_TESTS OFF CACHE BOOL "" FORCE)
        set(protobuf_BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
        set(protobuf_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
        set(protobuf_BUILD_CONFORMANCE OFF CACHE BOOL "" FORCE)
        set(protobuf_BUILD_PROTOC_BINARIES ON CACHE BOOL "" FORCE)
        set(protobuf_BUILD_LIBPROTOC ON CACHE BOOL "" FORCE)
        set(protobuf_BUILD_LIBUPB ON CACHE BOOL "" FORCE)
        set(protobuf_INSTALL OFF CACHE BOOL "" FORCE)
        set(protobuf_WITH_ZLIB OFF CACHE BOOL "" FORCE)
        set(utf8_range_ENABLE_INSTALL OFF CACHE BOOL "" FORCE)
        set(ABSL_PROPAGATE_CXX_STD ON CACHE BOOL "" FORCE)
        set(ABSL_BUILD_TESTING OFF CACHE BOOL "" FORCE)
        set(ABSL_BUILD_TEST_HELPERS OFF CACHE BOOL "" FORCE)
        set(ABSL_IDE_FOLDER "ThirdParty/Abseil" CACHE STRING "" FORCE)
        if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.25)
            set(_CALF_PROTOBUF_SYSTEM SYSTEM)
        endif()
        FetchContent_Declare(
                protobuf
                GIT_REPOSITORY https://github.com/protocolbuffers/protobuf.git
                # ponytail: keep one known-good download fallback; installed versions are unrestricted.
                GIT_TAG v31.1
                GIT_SHALLOW TRUE
                ${_CALF_PROTOBUF_SYSTEM}
        )
        unset(_CALF_PROTOBUF_SYSTEM)
        # Parent projects may enable -Werror globally. Do not apply that policy to
        # third-party sources, which use supported compiler extensions such as __int128.
        get_directory_property(_CALF_SAVED_COMPILE_OPTIONS COMPILE_OPTIONS)
        if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
            add_compile_options(-Wno-error)
        endif()
        FetchContent_MakeAvailable(protobuf)
        set_property(DIRECTORY PROPERTY COMPILE_OPTIONS "${_CALF_SAVED_COMPILE_OPTIONS}")
        unset(_CALF_SAVED_COMPILE_OPTIONS)
        if(_CALF_BUILD_TESTING_WAS_DEFINED)
            set(BUILD_TESTING "${_CALF_SAVED_BUILD_TESTING}")
        else()
            unset(BUILD_TESTING)
        endif()
        unset(_CALF_SAVED_BUILD_TESTING)
        unset(_CALF_BUILD_TESTING_WAS_DEFINED)
    else()
        set(_CALF_PROTOBUF_EXTERNAL TRUE)
        message(STATUS "CALF using installed Protobuf ${Protobuf_VERSION}: ${Protobuf_LIBRARIES}")
    endif()

    if(NOT TARGET protobuf::protoc)
        message(FATAL_ERROR "The selected Protobuf installation does not provide protoc")
    endif()
    set(_CALF_PROTOBUF_GENERATED_DIR "${CMAKE_CURRENT_BINARY_DIR}/calf/protobuf")
    add_custom_command(
            OUTPUT "${_CALF_PROTOBUF_GENERATED_DIR}/calf_trace.pb.cc"
                   "${_CALF_PROTOBUF_GENERATED_DIR}/calf_trace.pb.h"
            COMMAND ${CMAKE_COMMAND} -E make_directory "${_CALF_PROTOBUF_GENERATED_DIR}"
            COMMAND protobuf::protoc
                    --cpp_out=${CMAKE_CURRENT_BINARY_DIR}
                    --proto_path=${CMAKE_CURRENT_SOURCE_DIR}
                    ${CMAKE_CURRENT_SOURCE_DIR}/calf/protobuf/calf_trace.proto
            DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/calf/protobuf/calf_trace.proto protobuf::protoc
            VERBATIM
    )
    add_library(calf_protobuf_schema STATIC
            "${_CALF_PROTOBUF_GENERATED_DIR}/calf_trace.pb.cc"
            "${_CALF_PROTOBUF_GENERATED_DIR}/calf_trace.pb.h"
    )
    add_library(calf_protobuf INTERFACE)
    add_library(calf::protobuf ALIAS calf_protobuf)
    set_target_properties(calf_protobuf_schema PROPERTIES POSITION_INDEPENDENT_CODE ON)
    target_compile_features(calf_protobuf_schema PUBLIC cxx_std_17)
    if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
        target_compile_options(calf_protobuf_schema PRIVATE -Wno-error)
    endif()
    target_include_directories(calf_protobuf_schema
            PUBLIC
            "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}>"
            "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
            "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
    )
    target_link_libraries(calf_protobuf_schema PUBLIC protobuf::libprotobuf)
    target_compile_definitions(calf_protobuf INTERFACE CALF_LOG_FORMAT_PROTOBUF)
    target_link_libraries(calf_protobuf INTERFACE calf_headers calf_protobuf_schema)
    foreach(_CALF_PROTOBUF_TARGET libprotobuf libprotobuf-lite)
        if(TARGET ${_CALF_PROTOBUF_TARGET})
            set_property(TARGET ${_CALF_PROTOBUF_TARGET} PROPERTY FOLDER "ThirdParty/Protobuf")
        endif()
    endforeach()

    if(CALF_PROTOBUF_REGENERATE)
        add_custom_target(calf_regenerate_protobuf
                COMMAND protobuf::protoc
                        --cpp_out=${CMAKE_CURRENT_SOURCE_DIR}
                        --python_out=${CMAKE_CURRENT_SOURCE_DIR}/bindings
                        --proto_path=${CMAKE_CURRENT_SOURCE_DIR}
                        ${CMAKE_CURRENT_SOURCE_DIR}/calf/protobuf/calf_trace.proto
                DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/calf/protobuf/calf_trace.proto protobuf::protoc
                COMMENT "Regenerating CALF protobuf C++ and Python sources"
                VERBATIM
        )
    endif()
endif()

# ---------------------------------------------------------------------------
#  Helper functions (Now modifying targets directly)
# ---------------------------------------------------------------------------
include("${CMAKE_CURRENT_SOURCE_DIR}/cmake/CALFHelpers.cmake")

# ---------------------------------------------------------------------------
#  Installation
# ---------------------------------------------------------------------------
if(CALF_INSTALL)
    include(CMakePackageConfigHelpers)

    set_target_properties(calf_headers PROPERTIES EXPORT_NAME headers)
    install(TARGETS calf_headers EXPORT CALFTargets)

    install(
            DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/calf"
            DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
            FILES_MATCHING
            PATTERN "*.h"
            PATTERN "*.proto"
    )

    set(_CALF_INSTALL_PROTOBUF OFF)
    if(CALF_PROTOBUF)
        if(_CALF_PROTOBUF_EXTERNAL)
            set(_CALF_INSTALL_PROTOBUF ON)
            set_target_properties(calf_protobuf PROPERTIES EXPORT_NAME protobuf)
            install(
                    TARGETS calf_protobuf calf_protobuf_schema
                    EXPORT CALFTargets
                    ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
                    LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
            )
            install(
                    FILES "${_CALF_PROTOBUF_GENERATED_DIR}/calf_trace.pb.h"
                    DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/calf/protobuf"
            )
        else()
            message(WARNING "CALF_INSTALL=ON with fetched Protobuf: skipping installation of calf::protobuf targets; install Protobuf or set CALF_PROTOBUF=OFF for an installable Protobuf package.")
        endif()
    endif()

    set(_CALF_CMAKE_INSTALL_DIR "${CMAKE_INSTALL_LIBDIR}/cmake/CALF")
    install(
            EXPORT CALFTargets
            FILE CALFTargets.cmake
            NAMESPACE calf::
            DESTINATION "${_CALF_CMAKE_INSTALL_DIR}"
    )

    configure_package_config_file(
            "${CMAKE_CURRENT_SOURCE_DIR}/cmake/CALFConfig.cmake.in"
            "${CMAKE_CURRENT_BINARY_DIR}/CALFConfig.cmake"
            INSTALL_DESTINATION "${_CALF_CMAKE_INSTALL_DIR}"
    )
    write_basic_package_version_file(
            "${CMAKE_CURRENT_BINARY_DIR}/CALFConfigVersion.cmake"
            VERSION "${PROJECT_VERSION}"
            COMPATIBILITY SameMajorVersion
    )
    install(
            FILES
            "${CMAKE_CURRENT_BINARY_DIR}/CALFConfig.cmake"
            "${CMAKE_CURRENT_BINARY_DIR}/CALFConfigVersion.cmake"
            "${CMAKE_CURRENT_SOURCE_DIR}/cmake/CALFHelpers.cmake"
            DESTINATION "${_CALF_CMAKE_INSTALL_DIR}"
    )
endif()


# ---------------------------------------------------------------------------
#  Tests
# ---------------------------------------------------------------------------
if(CALF_TESTS)
    include(FetchContent)
    FetchContent_Declare(
            googletest
            GIT_REPOSITORY https://github.com/google/googletest.git
            GIT_TAG v1.17.0
            GIT_SHALLOW TRUE
    )
    FetchContent_Declare(
            nlohmann_json
            GIT_REPOSITORY https://github.com/nlohmann/json.git
            GIT_TAG v3.12.0
            GIT_SHALLOW TRUE
    )
    FetchContent_MakeAvailable(googletest)
    FetchContent_MakeAvailable(nlohmann_json)

    enable_testing()
    include(GoogleTest)

    add_executable(calf_core_tests tests/core_tests.cpp)
    calf_enable_log(calf_core_tests ON JSON)
    calf_enable_warnings_as_errors(calf_core_tests)
    target_compile_features(calf_core_tests PRIVATE cxx_std_17)
    target_link_libraries(calf_core_tests PRIVATE GTest::gtest_main nlohmann_json::nlohmann_json)
    gtest_discover_tests(calf_core_tests)

    add_executable(calf_stl_tests tests/stl_tests.cpp)
    calf_enable_log(calf_stl_tests ON JSON)
    calf_enable_warnings_as_errors(calf_stl_tests)
    target_compile_features(calf_stl_tests PRIVATE cxx_std_17)
    target_link_libraries(calf_stl_tests PRIVATE GTest::gtest_main nlohmann_json::nlohmann_json)
    gtest_discover_tests(calf_stl_tests)

    if(CALF_PROTOBUF)
        add_executable(calf_protobuf_tests tests/protobuf_tests.cpp)
        calf_enable_log(calf_protobuf_tests ON)
        calf_enable_warnings_as_errors(calf_protobuf_tests)
        target_compile_features(calf_protobuf_tests PRIVATE cxx_std_17)
        target_link_libraries(calf_protobuf_tests PRIVATE GTest::gtest_main)
        gtest_discover_tests(calf_protobuf_tests)

        if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
            add_executable(calf_syscall_protobuf_tests tests/syscall_protobuf_tests.cpp)
            calf_enable_log(calf_syscall_protobuf_tests ON)
            calf_enable_warnings_as_errors(calf_syscall_protobuf_tests)
            target_compile_definitions(calf_syscall_protobuf_tests PRIVATE __CALF_POSIX)
            target_compile_features(calf_syscall_protobuf_tests PRIVATE cxx_std_17)
            target_link_libraries(calf_syscall_protobuf_tests PRIVATE GTest::gtest_main)
            gtest_discover_tests(calf_syscall_protobuf_tests)
        endif()
    endif()

    if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
        add_executable(calf_syscall_tests tests/syscall_tests.cpp)
        calf_enable_log(calf_syscall_tests ON JSON)
        calf_enable_warnings_as_errors(calf_syscall_tests)
        target_compile_definitions(calf_syscall_tests PRIVATE __CALF_POSIX)
        target_compile_features(calf_syscall_tests PRIVATE cxx_std_17)
        target_link_libraries(calf_syscall_tests PRIVATE GTest::gtest_main
                                                                 nlohmann_json::nlohmann_json)
        gtest_discover_tests(calf_syscall_tests)
    endif()

    add_executable(calf_disabled_tests tests/disabled_tests.cpp)
    calf_enable_log(calf_disabled_tests OFF)
    calf_enable_warnings_as_errors(calf_disabled_tests)
    target_compile_features(calf_disabled_tests PRIVATE cxx_std_17)
    target_link_libraries(calf_disabled_tests PRIVATE GTest::gtest_main)
    gtest_discover_tests(calf_disabled_tests)
endif ()

# ---------------------------------------------------------------------------
#  Python bindings
# ---------------------------------------------------------------------------
if(CALF_BUILD_PYTHON_BINDINGS OR CALF_PYTHON_TESTS)
    include(FetchContent)
    find_package(Python 3.10 COMPONENTS Interpreter Development.Module REQUIRED)

    FetchContent_Declare(
            pybind11
            GIT_REPOSITORY https://github.com/pybind/pybind11.git
            GIT_TAG v3.0.1
    )
    FetchContent_MakeAvailable(pybind11)

    pybind11_add_module(_py_calf bindings/python_bindings.cpp)
    target_include_directories(_py_calf PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
    target_compile_features(_py_calf PRIVATE cxx_std_17)
    calf_set_component(_py_calf)
    calf_set_default_log_dir(_py_calf)
    calf_enable_warnings_as_errors(_py_calf)

    if(CALF_BUILD_PYTHON_BINDINGS)
        install(TARGETS _py_calf LIBRARY DESTINATION calf)
    endif()

    if(CALF_PYTHON_TESTS)
        if(NOT CALF_TESTS)
            enable_testing()
        endif()

        if(WIN32)
            set(CALF_TEST_PYTHON ${CMAKE_CURRENT_BINARY_DIR}/calf-python-test-env/Scripts/python.exe)
        else()
            set(CALF_TEST_PYTHON ${CMAKE_CURRENT_BINARY_DIR}/calf-python-test-env/bin/python)
        endif()

        add_custom_target(
                calf_python_tests
                COMMAND ${Python_EXECUTABLE} -m venv
                        ${CMAKE_CURRENT_BINARY_DIR}/calf-python-test-env
                COMMAND ${CALF_TEST_PYTHON} -m pip install "${CMAKE_CURRENT_SOURCE_DIR}[test]"
                COMMAND ${CALF_TEST_PYTHON} -m pytest -v
                        ${CMAKE_CURRENT_SOURCE_DIR}/tests/python_bindings_tests.py
                USES_TERMINAL
        )
        add_test(
                NAME calf_python_bindings_tests
                COMMAND ${CMAKE_COMMAND} --build ${CMAKE_CURRENT_BINARY_DIR}
                        --target calf_python_tests
        )
    endif()
endif ()
