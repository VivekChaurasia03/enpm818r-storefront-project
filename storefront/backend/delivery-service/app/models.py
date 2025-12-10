from sqlalchemy import Column, Integer, String, TIMESTAMP, ForeignKey, JSON
from sqlalchemy.sql import func
from .database import Base

class Delivery(Base):
    __tablename__ = "deliveries"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    delivery_id = Column(String(50), unique=True, nullable=False, index=True)
    order_id = Column(String(50), ForeignKey("orders.order_id", ondelete="CASCADE"), nullable=False, index=True)
    tracking_number = Column(String(100), unique=True, nullable=True, index=True)
    carrier = Column(String(100), nullable=True)
    carrier_service = Column(String(100), nullable=True)
    origin = Column(JSON, nullable=True)
    destination = Column(JSON, nullable=True)
    status = Column(String(50), nullable=True, index=True)
    estimated_delivery = Column(TIMESTAMP, nullable=True)
    actual_delivery = Column(TIMESTAMP, nullable=True)
    events = Column(JSON, nullable=True)
    created_at = Column(TIMESTAMP, server_default=func.now())
    updated_at = Column(TIMESTAMP, server_default=func.now(), onupdate=func.now())

    def to_dict(self):
        return {
            "id": self.id,
            "deliveryId": self.delivery_id,
            "orderId": self.order_id,
            "trackingNumber": self.tracking_number,
            "carrier": self.carrier,
            "carrierService": self.carrier_service,
            "origin": self.origin,
            "destination": self.destination,
            "status": self.status,
            "estimatedDelivery": self.estimated_delivery.isoformat() if self.estimated_delivery else None,
            "actualDelivery": self.actual_delivery.isoformat() if self.actual_delivery else None,
            "events": self.events,
            "createdAt": self.created_at.isoformat() if self.created_at else None,
            "updatedAt": self.updated_at.isoformat() if self.updated_at else None
        }