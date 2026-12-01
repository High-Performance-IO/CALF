# ---------------------------------------------------------------------------
#  CALF helper functions
# ---------------------------------------------------------------------------

function(calf_set_component target)
    if (${ARGC} LESS 1 OR ${ARGC} GREATER 2)
        message(FATAL_ERROR "calf_set_component invoked with incorrect number of arguments")
    endif ()

    set(val "${CALF_DEFAULT_COMPONENT_NAME}")
    if(${ARGC} EQUAL 2)
        set(val "${ARGV1}")
    endif()

    # Apply directly to the target scope
    target_compile_definitions(${target} PRIVATE _CALF_COMPONENT_NAME="${val}")
endfunction()

function(calf_set_default_log_dir target)
    if (${ARGC} LESS 1 OR ${ARGC} GREATER 2)
        message(FATAL_ERROR "calf_set_default_log_dir invoked with incorrect number of arguments")
    endif ()

    set(val "${CALF_DEFAULT_LOG_DIR_NAME}")
    if(${ARGC} EQUAL 2)
        set(val "${ARGV1}")
    endif()

    # Apply directly to the target scope
    target_compile_definitions(${target} PRIVATE _CALF_DEFAULT_LOG_DIR_NAME="${val}")
endfunction()

function(calf_enable_log target ENABLE)
    if (${ARGC} GREATER 3)
        message(FATAL_ERROR "calf_enable_log accepts target, ENABLE, and optional JSON or PROTOBUF format")
    endif()

    if (ENABLE)
        target_compile_definitions(${target} PRIVATE CALF_LOG)
        if(${ARGC} EQUAL 3)
            string(TOUPPER "${ARGV2}" format)
        elseif(CALF_PROTOBUF)
            set(format "PROTOBUF")
        else()
            set(format "JSON")
        endif()

        if(format STREQUAL "PROTOBUF")
            if(NOT TARGET calf::protobuf)
                message(FATAL_ERROR "calf_enable_log(${target}) requested PROTOBUF but CALF_PROTOBUF is OFF")
            endif()
            target_link_libraries(${target} PRIVATE calf::protobuf)
        elseif(format STREQUAL "JSON")
            # JSON logging is header-only; CALF_LOG and _CALF_INCLUDE_DIR are applied below.
        else()
            message(FATAL_ERROR "calf_enable_log format must be JSON or PROTOBUF, got: ${ARGV2}")
        endif()
    endif ()

    get_target_property(_calf_inc calf::headers CALF_INCLUDE_DIR)
    if (NOT _calf_inc)
        get_target_property(_calf_inc calf::headers INTERFACE_INCLUDE_DIRECTORIES)
    endif ()
    if (_calf_inc)
        target_include_directories(${target} PRIVATE "${_calf_inc}")
    endif ()
    message(STATUS "calf_enable_log(${target}) -> ${format} include dir: ${_calf_inc}")
endfunction()

function(calf_enable_warnings_as_errors target)
    target_compile_options(${target} PRIVATE -Werror)
endfunction()
