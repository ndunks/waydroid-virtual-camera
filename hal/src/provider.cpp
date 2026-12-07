#define LOG_TAG "WaydroidCamProvider"

#include <log/log.h>

#include <array>
#include <string>

#include "ExternalCameraProviderImpl_2_7.h"
#include "virtual_camera_device.h"

namespace android::hardware::camera::provider::V2_7::implementation {

namespace {

constexpr std::array<const char*, 2> kCameraIds = {
        "device@3.4/external/0",
        "device@3.4/external/1",
};
constexpr const char* kCameraDevicePath = "/dev/video10";

bool facingForCameraName(const hidl_string& name, uint8_t* facing) {
    if (name == kCameraIds[0]) {
        *facing = ANDROID_LENS_FACING_BACK;
        return true;
    }
    if (name == kCameraIds[1]) {
        *facing = ANDROID_LENS_FACING_FRONT;
        return true;
    }
    return false;
}

}  // namespace

ExternalCameraProviderImpl_2_7::ExternalCameraProviderImpl_2_7()
    : mCfg(ExternalCameraConfig::loadFromCfg()),
      mPreferredHal3MinorVersion(4) {
    for (const char* cameraId : kCameraIds) {
        mCameraStatusMap.emplace(cameraId, CameraDeviceStatus::PRESENT);
    }
    ALOGI("Publishing two internal Waydroid cameras backed by %s", kCameraDevicePath);
}

ExternalCameraProviderImpl_2_7::~ExternalCameraProviderImpl_2_7() = default;

Return<Status> ExternalCameraProviderImpl_2_7::setCallback(
        const sp<ICameraProviderCallback>& callback) {
    Mutex::Autolock lock(mLock);
    mCallbacks = callback;
    if (mCallbacks != nullptr) {
        for (const auto& entry : mCameraStatusMap) {
            mCallbacks->cameraDeviceStatusChange(entry.first, entry.second);
        }
    }
    return Status::OK;
}

Return<void> ExternalCameraProviderImpl_2_7::getVendorTags(
        ICameraProvider::getVendorTags_cb callback) {
    callback(Status::OK, hidl_vec<VendorTagSection>());
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::getCameraIdList(
        ICameraProvider::getCameraIdList_cb callback) {
    hidl_vec<hidl_string> cameraIds(kCameraIds.size());
    for (size_t index = 0; index < kCameraIds.size(); ++index) {
        cameraIds[index] = kCameraIds[index];
    }
    callback(Status::OK, cameraIds);
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::isSetTorchModeSupported(
        ICameraProvider::isSetTorchModeSupported_cb callback) {
    callback(Status::OK, true);
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::getCameraDeviceInterface_V1_x(
        const hidl_string&,
        ICameraProvider::getCameraDeviceInterface_V1_x_cb callback) {
    callback(Status::OPERATION_NOT_SUPPORTED, nullptr);
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::getCameraDeviceInterface_V3_x(
        const hidl_string& cameraDeviceName,
        ICameraProvider::getCameraDeviceInterface_V3_x_cb callback) {
    uint8_t facing = ANDROID_LENS_FACING_BACK;
    if (!facingForCameraName(cameraDeviceName, &facing)) {
        callback(Status::ILLEGAL_ARGUMENT, nullptr);
        return Void();
    }

    {
        Mutex::Autolock lock(mLock);
        const auto cameraStatus = mCameraStatusMap.find(cameraDeviceName.c_str());
        if (cameraStatus == mCameraStatusMap.end() ||
            cameraStatus->second != CameraDeviceStatus::PRESENT) {
            callback(Status::ILLEGAL_ARGUMENT, nullptr);
            return Void();
        }
    }

    sp<device::V3_4::implementation::VirtualCameraDevice> camera =
            new device::V3_4::implementation::VirtualCameraDevice(
                    kCameraDevicePath, mCfg, facing);
    if (camera == nullptr || camera->isInitFailed()) {
        ALOGE("Failed to initialize virtual camera %s", cameraDeviceName.c_str());
        callback(Status::INTERNAL_ERROR, nullptr);
        return Void();
    }

    callback(Status::OK, camera->getInterface());
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::notifyDeviceStateChange(
        hidl_bitfield<DeviceState>) {
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::getConcurrentStreamingCameraIds(
        ICameraProvider::getConcurrentStreamingCameraIds_cb callback) {
    callback(Status::OK, hidl_vec<hidl_vec<hidl_string>>());
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::isConcurrentStreamCombinationSupported(
        const hidl_vec<provider::V2_6::CameraIdAndStreamCombination>&,
        ICameraProvider::isConcurrentStreamCombinationSupported_cb callback) {
    callback(Status::OK, false);
    return Void();
}

Return<void> ExternalCameraProviderImpl_2_7::isConcurrentStreamCombinationSupported_2_7(
        const hidl_vec<CameraIdAndStreamCombination>&,
        ICameraProvider::isConcurrentStreamCombinationSupported_2_7_cb callback) {
    callback(Status::OK, false);
    return Void();
}

}  // namespace android::hardware::camera::provider::V2_7::implementation
