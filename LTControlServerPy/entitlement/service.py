from models.device import ActivationCode, DeviceBinding


class EntitlementService:
    """Reserved service entry for activation and grant policies."""

    @staticmethod
    def get_models():
        return ActivationCode, DeviceBinding

