from models.device import DeviceStreamMeta


class DashboardService:
    """Reserved service entry for realtime board aggregation."""

    @staticmethod
    def get_models():
        return DeviceStreamMeta

