cmake_minimum_required(VERSION 3.22)
project(waydroid_virtual_camera_hal LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(ROOT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/..")
set(AOSP_DIR "${ROOT_DIR}/.toolchain/aosp")
set(GENERATED_DIR "${ROOT_DIR}/.toolchain/generated")
set(PLATFORM_HEADERS_DIR "${ROOT_DIR}/.toolchain/hidl/usr/include/android")
set(VENDOR_LIBS_DIR "${ROOT_DIR}/out/vendor-libs")

add_library(camera-provider-external SHARED
    src/provider.cpp
    src/virtual_camera_device.cpp
)
set_target_properties(camera-provider-external PROPERTIES
    OUTPUT_NAME "android.hardware.camera.provider@2.7-external"
    PREFIX ""
    LIBRARY_OUTPUT_DIRECTORY "${ROOT_DIR}/out"
    SOVERSION ""
)

target_include_directories(camera-provider-external PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/include"
    "${GENERATED_DIR}"
    "${PLATFORM_HEADERS_DIR}"
    "${ROOT_DIR}/.toolchain/hidl/usr/include"
    "${AOSP_DIR}/hardware/interfaces/camera/provider/2.7/default"
    "${AOSP_DIR}/hardware/interfaces/camera/device/3.4/default/include"
    "${AOSP_DIR}/hardware/interfaces/camera/device/3.4/default/include/ext_device_v3_4_impl"
    "${AOSP_DIR}/hardware/interfaces/camera/device/3.2/default"
    "${AOSP_DIR}/hardware/interfaces/camera/device/3.2/default/include"
    "${AOSP_DIR}/hardware/interfaces/camera/common/1.0/default/include"
    "${AOSP_DIR}/hardware/libhardware/include"
    "${AOSP_DIR}/system/media/camera/include"
    "${AOSP_DIR}/system/libhidl/base/include"
    "${AOSP_DIR}/system/libhidl/transport/include"
    "${AOSP_DIR}/system/libfmq/include"
    "${AOSP_DIR}/system/libfmq/base"
    "${AOSP_DIR}/system/libbase/include"
)

target_compile_definitions(camera-provider-external PRIVATE
    _LIBCPP_ABI_NAMESPACE=__1
)

target_compile_options(camera-provider-external PRIVATE
    -fno-rtti
    -Wall
    -Wextra
    -Wno-unused-parameter
)

target_link_libraries(camera-provider-external PRIVATE
    "${VENDOR_LIBS_DIR}/android.hardware.camera.common@1.0.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.device@1.0.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.device@3.2.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.device@3.3.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.device@3.4.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.device@3.5.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.device@3.6.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.provider@2.4.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.provider@2.5.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.provider@2.6.so"
    "${VENDOR_LIBS_DIR}/android.hardware.camera.provider@2.7.so"
    "${VENDOR_LIBS_DIR}/camera.device@3.4-external-impl.so"
    "${VENDOR_LIBS_DIR}/libcamera_metadata.so"
    "${VENDOR_LIBS_DIR}/libc++.so"
    "${VENDOR_LIBS_DIR}/libcutils.so"
    "${VENDOR_LIBS_DIR}/libhidlbase.so"
    "${VENDOR_LIBS_DIR}/liblog.so"
    "${VENDOR_LIBS_DIR}/libutils.so"
)

target_link_options(camera-provider-external PRIVATE
    -Wl,-soname,android.hardware.camera.provider@2.7-external.so
    -Wl,--allow-shlib-undefined
    -Wl,--allow-multiple-definition
)
