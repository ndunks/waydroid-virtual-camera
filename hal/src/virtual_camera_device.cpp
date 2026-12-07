#include "virtual_camera_device.h"

#include <algorithm>
#include <array>

namespace android::hardware::camera::device::V3_4::implementation {

namespace {

constexpr std::array<int32_t, 2> kPixelArray = {1280, 720};
constexpr std::array<int32_t, 4> kActiveArray = {0, 0, 1280, 720};
constexpr std::array<float, 2> kPhysicalSize = {4.8F, 3.6F};

status_t updateOrFail(
        common::V1_0::helper::CameraMetadata* metadata,
        uint32_t tag,
        const uint8_t* data,
        size_t count) {
    return metadata->update(tag, data, count);
}

status_t updateOrFail(
        common::V1_0::helper::CameraMetadata* metadata,
        uint32_t tag,
        const int32_t* data,
        size_t count) {
    return metadata->update(tag, data, count);
}

status_t updateOrFail(
        common::V1_0::helper::CameraMetadata* metadata,
        uint32_t tag,
        const float* data,
        size_t count) {
    return metadata->update(tag, data, count);
}

}  // namespace

VirtualCameraDevice::VirtualCameraDevice(
        const std::string& devicePath,
        const ::android::hardware::camera::external::common::ExternalCameraConfig& config,
        uint8_t facing)
    : ExternalCameraDevice(devicePath, config), mFacing(facing) {}

status_t VirtualCameraDevice::initDefaultCharsKeys(
        common::V1_0::helper::CameraMetadata* metadata) {
    status_t result = ExternalCameraDevice::initDefaultCharsKeys(metadata);
    if (result != OK) {
        return result;
    }

    const uint8_t hardwareLevel = ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL_LIMITED;
    const int32_t orientation = 0;
    const float focalLength = 3.5F;
    const float aperture = 2.0F;

    result = updateOrFail(metadata, ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL, &hardwareLevel, 1);
    if (result == OK) {
        result = updateOrFail(metadata, ANDROID_LENS_FACING, &mFacing, 1);
    }
    if (result == OK) {
        result = updateOrFail(metadata, ANDROID_SENSOR_ORIENTATION, &orientation, 1);
    }
    if (result == OK) {
        result = updateOrFail(
                metadata, ANDROID_LENS_INFO_AVAILABLE_FOCAL_LENGTHS, &focalLength, 1);
    }
    if (result == OK) {
        result = updateOrFail(metadata, ANDROID_LENS_INFO_AVAILABLE_APERTURES, &aperture, 1);
    }
    if (result == OK) {
        result = updateOrFail(
                metadata,
                ANDROID_SENSOR_INFO_PHYSICAL_SIZE,
                kPhysicalSize.data(),
                kPhysicalSize.size());
    }
    if (result == OK) {
        result = appendCharacteristicKey(metadata, ANDROID_LENS_INFO_AVAILABLE_FOCAL_LENGTHS);
    }
    if (result == OK) {
        result = appendCharacteristicKey(metadata, ANDROID_LENS_INFO_AVAILABLE_APERTURES);
    }
    if (result == OK) {
        result = appendCharacteristicKey(metadata, ANDROID_SENSOR_INFO_PHYSICAL_SIZE);
    }
    return result;
}

status_t VirtualCameraDevice::initAvailableCapabilities(
        common::V1_0::helper::CameraMetadata* metadata) {
    status_t result = ExternalCameraDevice::initAvailableCapabilities(metadata);
    if (result != OK) {
        return result;
    }

    result = updateOrFail(
            metadata,
            ANDROID_SENSOR_INFO_PIXEL_ARRAY_SIZE,
            kPixelArray.data(),
            kPixelArray.size());
    if (result == OK) {
        result = updateOrFail(
                metadata,
                ANDROID_SENSOR_INFO_ACTIVE_ARRAY_SIZE,
                kActiveArray.data(),
                kActiveArray.size());
    }
    if (result == OK) {
        result = updateOrFail(
                metadata,
                ANDROID_SENSOR_INFO_PRE_CORRECTION_ACTIVE_ARRAY_SIZE,
                kActiveArray.data(),
                kActiveArray.size());
    }

    if (result == OK && !mSupportedFormats.empty()) {
        const int32_t previewAndRecordUsecases =
                (1 << ANDROID_SCALER_AVAILABLE_RECOMMENDED_STREAM_CONFIGURATIONS_PREVIEW) |
                (1 << ANDROID_SCALER_AVAILABLE_RECOMMENDED_STREAM_CONFIGURATIONS_RECORD);
        const int32_t snapshotUsecase =
                1 << ANDROID_SCALER_AVAILABLE_RECOMMENDED_STREAM_CONFIGURATIONS_SNAPSHOT;
        const auto& captureFormat = mSupportedFormats.back();
        const std::array<int32_t, 10> recommendedConfigurations = {
                static_cast<int32_t>(captureFormat.width),
                static_cast<int32_t>(captureFormat.height),
                HAL_PIXEL_FORMAT_IMPLEMENTATION_DEFINED,
                ANDROID_SCALER_AVAILABLE_STREAM_CONFIGURATIONS_OUTPUT,
                previewAndRecordUsecases,
                static_cast<int32_t>(captureFormat.width),
                static_cast<int32_t>(captureFormat.height),
                HAL_PIXEL_FORMAT_BLOB,
                ANDROID_SCALER_AVAILABLE_STREAM_CONFIGURATIONS_OUTPUT,
                snapshotUsecase,
        };
        result = metadata->update(
                ANDROID_SCALER_AVAILABLE_RECOMMENDED_STREAM_CONFIGURATIONS,
                recommendedConfigurations.data(),
                recommendedConfigurations.size());
    }
    if (result == OK) {
        result = appendCharacteristicKey(
                metadata, ANDROID_SCALER_AVAILABLE_RECOMMENDED_STREAM_CONFIGURATIONS);
    }

    return result;
}

status_t VirtualCameraDevice::appendCharacteristicKey(
        common::V1_0::helper::CameraMetadata* metadata,
        uint32_t tag) {
    const auto entry = metadata->find(ANDROID_REQUEST_AVAILABLE_CHARACTERISTICS_KEYS);
    std::vector<int32_t> keys;
    if (entry.count != 0 && entry.data.i32 != nullptr) {
        keys.assign(entry.data.i32, entry.data.i32 + entry.count);
    }
    if (std::find(keys.begin(), keys.end(), static_cast<int32_t>(tag)) == keys.end()) {
        keys.push_back(static_cast<int32_t>(tag));
        return metadata->update(
                ANDROID_REQUEST_AVAILABLE_CHARACTERISTICS_KEYS, keys.data(), keys.size());
    }
    return OK;
}

}  // namespace android::hardware::camera::device::V3_4::implementation
