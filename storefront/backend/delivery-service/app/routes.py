from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime, timedelta
import httpx
import os
import random
import string
import logging
from .database import get_db
from .models import Delivery
from .metrics import SUCCESS_DELIVERIES, FAIL_DELIVERIES
from pydantic import BaseModel

router = APIRouter()

ORDERS_SERVICE_URL = os.getenv("ORDERS_SERVICE_URL", "http://localhost:5001/api")

# Pydantic schemas
class CreateDeliverySchema(BaseModel):
    orderId: str
    carrier: str = "FedEx"
    carrierService: str = "Express"

class UpdateDeliveryStatusSchema(BaseModel):
    status: str
    location: Optional[str] = None
    description: Optional[str] = None

class TrackingEventSchema(BaseModel):
    status: str
    location: str
    description: str


# Helper Functions
def generate_delivery_id(order_id: str):
    """Generate unique delivery ID from order ID"""
    order_number = order_id.split('-')[-1]
    return f"DEL-{order_number}"


def generate_tracking_number():
    """Generate random tracking number"""
    return f"TRK-{''.join(random.choices(string.ascii_uppercase + string.digits, k=12))}"


async def get_order_details(order_id: str):
    """Fetch order details from Orders Service"""
    try:
        async with httpx.AsyncClient() as client:
            response = await client.get(f"{ORDERS_SERVICE_URL}/orders/{order_id}")
            if response.status_code == 200:
                return response.json()
            return None
    except httpx.HTTPError:
        return None


async def update_order_status(order_id: str, status: str):
    """Update order status in Orders Service"""
    try:
        async with httpx.AsyncClient() as client:
            await client.put(
                f"{ORDERS_SERVICE_URL}/orders/{order_id}/status",
                json={"status": status}
            )
    except httpx.HTTPError:
        pass


# Routes
@router.get("/")
def root():
    if random.random() < 0.05:
        logging.error("Delivery FAILEDDDDDD. ")
        FAIL_DELIVERIES.inc()

    else:
        logging.error("Delivery Succeeeded! Storefront stock to the mooooonnnnnnnnn")
        SUCCESS_DELIVERIES.inc()
    for metric in SUCCESS_DELIVERIES.collect():
        for sample in metric.samples:
            logging.error(f"{sample.name} = {sample.value}")
    for metric in FAIL_DELIVERIES.collect():
        for sample in metric.samples:
            logging.error(f"{sample.name} = {sample.value}")
    logging.error(f"Current success deliveries: {SUCCESS_DELIVERIES._value.get()}")
    logging.error(f"Current failed deliveries: {FAIL_DELIVERIES._value.get()}")
    logging.error("ROOT API (currently used for testing)")
    return {"service": "Delivery Service", "status": "running", "version": "1.0.0"}


@router.post("/delivery")
async def create_delivery(delivery_data: CreateDeliverySchema, db: Session = Depends(get_db)):
    """Create a new delivery for an order"""
    
    # Create a 5% chance that the delivery fails
    if random.random() < 0.05:
        logging.error("Delivery FAILEDDDDDD. ")
        FAIL_DELIVERIES.inc()

        return {
        "message": "Delivery created successfully",
        "data": delivery.to_dict()
    }
    else:
        logging.error("Delivery Succeeeded! Storefront stock to the mooooonnnnnnnnn")
        SUCCESS_DELIVERIES.inc()
    
    # Check if delivery already exists
    existing = db.query(Delivery).filter(Delivery.order_id == delivery_data.orderId).first()
    if existing:
        raise HTTPException(status_code=400, detail="Delivery already exists for this order")
    
    # Get order details
    order = await get_order_details(delivery_data.orderId)
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    
    # Generate IDs
    delivery_id = generate_delivery_id(delivery_data.orderId)
    tracking_number = generate_tracking_number()
    
    # Create initial event
    initial_event = {
        "timestamp": datetime.now().isoformat(),
        "status": "order_received",
        "location": "Los Angeles, CA",
        "description": "Order received by carrier"
    }
    
    # Calculate estimated delivery (5 days from now)
    estimated_delivery = datetime.now() + timedelta(days=5)
    
    # Create delivery
    delivery = Delivery(
        delivery_id=delivery_id,
        order_id=delivery_data.orderId,
        tracking_number=tracking_number,
        carrier=delivery_data.carrier,
        carrier_service=delivery_data.carrierService,
        origin={
            "city": "Los Angeles",
            "state": "CA",
            "country": "USA"
        },
        destination=order.get("shippingAddress"),
        status="order_received",
        estimated_delivery=estimated_delivery,
        events=[initial_event]
    )
    
    db.add(delivery)
    db.commit()
    db.refresh(delivery)
    
    # Update order status
    await update_order_status(delivery_data.orderId, "processing")
    
    return {
        "message": "Delivery created successfully",
        "data": delivery.to_dict()
    }


@router.get("/delivery/{order_id}")
def get_delivery_by_order(order_id: str, db: Session = Depends(get_db)):
    """Get delivery details by order ID"""
    delivery = db.query(Delivery).filter(Delivery.order_id == order_id).first()
    if not delivery:
        raise HTTPException(status_code=404, detail="Delivery not found")
    
    return delivery.to_dict()


@router.get("/delivery/track/{tracking_number}")
def track_delivery(tracking_number: str, db: Session = Depends(get_db)):
    """Track delivery by tracking number"""
    delivery = db.query(Delivery).filter(Delivery.tracking_number == tracking_number).first()
    if not delivery:
        raise HTTPException(status_code=404, detail="Tracking number not found")
    
    return delivery.to_dict()


@router.get("/deliveries")
def get_all_deliveries(
    skip: int = 0,
    limit: int = 100,
    status: Optional[str] = None,
    db: Session = Depends(get_db)
):
    #Just here for testing
        # Create a 5% chance that the delivery fails
    if random.random() < 0.05:
        logging.error("Delivery FAILEDDDDDD. ")
        FAIL_DELIVERIES.inc()

        return {
        "message": "Delivery created successfully",
        "data": delivery.to_dict()
    }
    else:
        logging.error("Delivery Succeeeded! Storefront stock to the mooooonnnnnnnnn")
        SUCCESS_DELIVERIES.inc()


    """Get all deliveries with optional filtering"""
    query = db.query(Delivery)
    if status:
        query = query.filter(Delivery.status == status)
    
    deliveries = query.order_by(Delivery.created_at.desc()).offset(skip).limit(limit).all()
    return [delivery.to_dict() for delivery in deliveries]


@router.put("/delivery/{delivery_id}/status")
async def update_delivery_status(
    delivery_id: str,
    status_update: UpdateDeliveryStatusSchema,
    db: Session = Depends(get_db)
):
    """Update delivery status and add tracking event"""
    delivery = db.query(Delivery).filter(Delivery.delivery_id == delivery_id).first()
    if not delivery:
        raise HTTPException(status_code=404, detail="Delivery not found")
    
    # Validate status
    valid_statuses = [
        "order_received", "picked_up", "in_transit", 
        "out_for_delivery", "delivered", "failed_delivery", "returned"
    ]
    if status_update.status not in valid_statuses:
        raise HTTPException(status_code=400, detail="Invalid status")
    
    # Update status
    delivery.status = status_update.status
    
    # Add tracking event
    new_event = {
        "timestamp": datetime.now().isoformat(),
        "status": status_update.status,
        "location": status_update.location or "Unknown",
        "description": status_update.description or f"Status updated to {status_update.status}"
    }
    
    if delivery.events:
        delivery.events.append(new_event)
    else:
        delivery.events = [new_event]
    
    # If delivered, set actual delivery time
    if status_update.status == "delivered":
        delivery.actual_delivery = datetime.now()
        # Update order status
        await update_order_status(delivery.order_id, "delivered")
    
    # If shipped, update order status
    if status_update.status == "in_transit":
        await update_order_status(delivery.order_id, "shipped")
    
    db.commit()
    db.refresh(delivery)
    
    return delivery.to_dict()


@router.post("/delivery/{delivery_id}/event")
def add_tracking_event(
    delivery_id: str,
    event: TrackingEventSchema,
    db: Session = Depends(get_db)
):
    """Add a tracking event to delivery"""
    delivery = db.query(Delivery).filter(Delivery.delivery_id == delivery_id).first()
    if not delivery:
        raise HTTPException(status_code=404, detail="Delivery not found")
    
    new_event = {
        "timestamp": datetime.now().isoformat(),
        "status": event.status,
        "location": event.location,
        "description": event.description
    }
    
    if delivery.events:
        delivery.events.append(new_event)
    else:
        delivery.events = [new_event]
    
    db.commit()
    db.refresh(delivery)
    
    return {
        "message": "Event added successfully",
        "delivery": delivery.to_dict()
    }


@router.get("/delivery/{order_id}/events")
def get_delivery_events(order_id: str, db: Session = Depends(get_db)):
    """Get all tracking events for a delivery"""
    delivery = db.query(Delivery).filter(Delivery.order_id == order_id).first()
    if not delivery:
        raise HTTPException(status_code=404, detail="Delivery not found")
    
    return {
        "deliveryId": delivery.delivery_id,
        "orderId": delivery.order_id,
        "trackingNumber": delivery.tracking_number,
        "status": delivery.status,
        "events": delivery.events or []
    }


@router.delete("/delivery/{delivery_id}")
def delete_delivery(delivery_id: str, db: Session = Depends(get_db)):
    """Delete a delivery (admin only)"""
    delivery = db.query(Delivery).filter(Delivery.delivery_id == delivery_id).first()
    if not delivery:
        raise HTTPException(status_code=404, detail="Delivery not found")
    
    db.delete(delivery)
    db.commit()
    
    return {"message": "Delivery deleted successfully"}