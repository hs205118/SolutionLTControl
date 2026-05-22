from models.device import BillingOrder


class BillingService:
    """Reserved service entry for payment channels and callbacks."""

    @staticmethod
    def get_models():
        return BillingOrder

