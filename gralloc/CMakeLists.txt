cmake_minimum_required(VERSION 3.22)
project(waydroid_yuv_gralloc LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(ROOT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/..")
set(GRALLOC_SRC_DIR "${ROOT_DIR}/.toolchain/aosp/hardware/libhardware/modules/gralloc")
set(SYSTEM_LIBS_DIR "${ROOT_DIR}/out/system-libs/${ANDROID_ABI}")

add_library(gralloc-default SHARED
    "${GRALLOC_SRC_DIR}/gralloc.cpp"
    "${GRALLOC_SRC_DIR}/framebuffer.cpp"
    "${GRALLOC_SRC_DIR}/mapper.cpp"
)
set_target_properties(gralloc-default PROPERTIES
    OUTPUT_NAME "gralloc.default"
    PREFIX ""
    LIBRARY_OUTPUT_DIRECTORY "${ROOT_DIR}/out/gralloc/${ANDROID_ABI}"
)

target_include_directories(gralloc-default PRIVATE
    "${GRALLOC_SRC_DIR}"
    "${ROOT_DIR}/.toolchain/aosp/hardware/libhardware/include"
    "${ROOT_DIR}/.toolchain/hidl/usr/include/android"
    "${ROOT_DIR}/.toolchain/aosp/system/core/libcutils/include"
    "${ROOT_DIR}/.toolchain/aosp/system/core/liblog/include"
)

target_compile_definitions(gralloc-default PRIVATE
    LOG_TAG="gralloc"
)
target_compile_options(gralloc-default PRIVATE
    -fno-rtti
    -Wno-missing-field-initializers
)
target_link_libraries(gralloc-default PRIVATE
    "${SYSTEM_LIBS_DIR}/liblog.so"
    "${SYSTEM_LIBS_DIR}/libcutils.so"
)
target_link_options(gralloc-default PRIVATE
    -Wl,-soname,gralloc.default.so
)
