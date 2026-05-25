from models.device import Device, DeviceBinding, DeviceStreamMeta


class DeviceRegistryService:
    """Reserved service entry for device registry domain orchestration."""

    @staticmethod
    def get_models():
        return Device, DeviceBinding, DeviceStreamMeta

