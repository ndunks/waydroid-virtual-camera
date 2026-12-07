#pragma once

#include <cstdint>

#include <ext_device_v3_4_impl/ExternalCameraDevice_3_4.h>

namespace android::hardware::camera::device::V3_4::implementation {

class VirtualCameraDevice : public ExternalCameraDevice {
  public:
    VirtualCameraDevice(
            const std::string& devicePath,
            const external::common::ExternalCameraConfig& config,
            uint8_t facing);

  protected:
    status_t initDefaultCharsKeys(common::V1_0::helper::CameraMetadata* metadata) override;
    status_t initAvailableCapabilities(common::V1_0::helper::CameraMetadata* metadata) override;

  private:
    uint8_t mFacing;

    status_t appendCharacteristicKey(
            common::V1_0::helper::CameraMetadata* metadata,
            uint32_t tag);
};

}  // namespace android::hardware::camera::device::V3_4::implementation
