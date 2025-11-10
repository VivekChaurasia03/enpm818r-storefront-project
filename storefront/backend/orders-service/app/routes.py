from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime
import httpx
import os
from .database import get_db
from .models import User, Order, OrderItem
from pydantic import BaseModel, EmailStr

router = APIRouter()

INVENTORY_SERVICE_URL = os.getenv("INVENTORY_SERVICE_URL", "http://localhost:5002/api")

# Pydantic schemas
class AddressSchema(BaseModel):
    street: str
    city: str
    state: str
    zipCode: str
    country: str = "USA"

class OrderItemSchema(BaseModel):
    productId: int
    productName: str
    quantity: int
    price: float

class CreateOrderSchema(BaseModel):
    name: str
    email: EmailStr
    phone: str
    address: str
    city: str
    state: str
    zipCode: str
    cardNumber: str
    items: List[OrderItemSchema]

class UpdateOrderStatusSchema(BaseModel):
    status: str


# Helper Functions
def generate_order_id():
    """Generate unique order ID"""
    timestamp = int(datetime.now().timestamp() * 1000)
    return f"ORD-2024-{timestamp}"


async def check_and_update_inventory(items: List[OrderItemSchema], order_id: str):
    """Check stock availability and update inventory"""
    async with httpx.AsyncClient() as client:
        for item in items:
            # Check stock
            try:
                response = await client.get(
                    f"{INVENTORY_SERVICE_URL}/inventory/check/{item.productId}",
                    params={"quantity": item.quantity}
                )
                stock_check = response.json()
                
                if not stock_check.get("available", False):
                    raise HTTPException(
                        status_code=400, 
                        detail=f"Product {item.productName} is out of stock"
                    )
            except httpx.HTTPError as e:
                raise HTTPException(
                    status_code=503,
                    detail=f"Inventory service unavailable: {str(e)}"
                )
            
            # Update inventory
            try:
                update_response = await client.post(
                    f"{INVENTORY_SERVICE_URL}/inventory/update/{item.productId}",
                    json={
                        "quantity_change": -item.quantity,
                        "reason": "order_placed",
                        "order_id": order_id
                    }
                )
                if update_response.status_code != 200:
                    raise HTTPException(
                        status_code=400,
                        detail=f"Failed to update inventory for {item.productName}"
                    )
            except httpx.HTTPError as e:
                raise HTTPException(
                    status_code=503,
                    detail=f"Failed to update inventory: {str(e)}"
                )


# Routes
@router.get("/")
def root():
    return {"service": "Orders Service", "status": "running", "version": "1.0.0"}


@router.post("/orders")
async def create_order(order_data: CreateOrderSchema, db: Session = Depends(get_db)):
    """Create a new order"""
    
    # Generate order ID
    order_id = generate_order_id()
    
    # Calculate total
    total_amount = sum(item.price * item.quantity for item in order_data.items)
    
    # Check and update inventory
    await check_and_update_inventory(order_data.items, order_id)
    
    # Create or get user
    user = db.query(User).filter(User.email == order_data.email).first()
    if not user:
        user = User(
            email=order_data.email,
            name=order_data.name,
            phone=order_data.phone,
            address={
                "street": order_data.address,
                "city": order_data.city,
                "state": order_data.state,
                "zipCode": order_data.zipCode,
                "country": "USA"
            }
        )
        db.add(user)
        db.commit()
        db.refresh(user)
    
    # Create order
    order = Order(
        order_id=order_id,
        user_id=user.id,
        user_email=order_data.email,
        user_name=order_data.name,
        shipping_address={
            "street": order_data.address,
            "city": order_data.city,
            "state": order_data.state,
            "zipCode": order_data.zipCode,
            "country": "USA"
        },
        payment_info={
            "cardLast4": order_data.cardNumber[-4:],
            "cardType": "Visa",
            "transactionId": f"TXN-{datetime.now().timestamp()}"
        },
        total_amount=total_amount,
        status="pending"
    )
    
    db.add(order)
    db.commit()
    db.refresh(order)
    
    # Create order items
    for item in order_data.items:
        order_item = OrderItem(
            order_id=order_id,
            product_id=item.productId,
            product_name=item.productName,
            quantity=item.quantity,
            price_at_purchase=item.price,
            subtotal=item.price * item.quantity
        )
        db.add(order_item)
    
    db.commit()
    
    # Get order with items
    order_dict = order.to_dict()
    items = db.query(OrderItem).filter(OrderItem.order_id == order_id).all()
    order_dict["items"] = [item.to_dict() for item in items]
    
    return {
        "message": "Order created successfully",
        "data": order_dict
    }


@router.get("/orders/{order_id}")
def get_order(order_id: str, db: Session = Depends(get_db)):
    """Get order details by order ID"""
    order = db.query(Order).filter(Order.order_id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    
    # Get order items
    items = db.query(OrderItem).filter(OrderItem.order_id == order_id).all()
    
    order_dict = order.to_dict()
    order_dict["items"] = [item.to_dict() for item in items]
    
    return order_dict


@router.get("/orders")
def get_all_orders(
    skip: int = 0,
    limit: int = 100,
    status: Optional[str] = None,
    db: Session = Depends(get_db)
):
    """Get all orders with optional filtering"""
    query = db.query(Order)
    
    if status:
        query = query.filter(Order.status == status)
    
    orders = query.order_by(Order.created_at.desc()).offset(skip).limit(limit).all()
    
    result = []
    for order in orders:
        order_dict = order.to_dict()
        items = db.query(OrderItem).filter(OrderItem.order_id == order.order_id).all()
        order_dict["items"] = [item.to_dict() for item in items]
        result.append(order_dict)
    
    return result


@router.get("/orders/user/{user_id}")
def get_user_orders(user_id: int, db: Session = Depends(get_db)):
    """Get all orders for a specific user"""
    orders = db.query(Order).filter(Order.user_id == user_id).order_by(Order.created_at.desc()).all()
    
    result = []
    for order in orders:
        order_dict = order.to_dict()
        items = db.query(OrderItem).filter(OrderItem.order_id == order.order_id).all()
        order_dict["items"] = [item.to_dict() for item in items]
        result.append(order_dict)
    
    return result


@router.put("/orders/{order_id}/status")
def update_order_status(
    order_id: str,
    status_update: UpdateOrderStatusSchema,
    db: Session = Depends(get_db)
):
    """Update order status"""
    order = db.query(Order).filter(Order.order_id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    
    # Validate status
    valid_statuses = ["pending", "confirmed", "processing", "shipped", "delivered", "cancelled"]
    if status_update.status not in valid_statuses:
        raise HTTPException(status_code=400, detail="Invalid status")
    
    order.status = status_update.status
    db.commit()
    db.refresh(order)
    
    return order.to_dict()


@router.delete("/orders/{order_id}")
async def cancel_order(order_id: str, db: Session = Depends(get_db)):
    """Cancel an order and restore inventory"""
    order = db.query(Order).filter(Order.order_id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    
    if order.status in ["shipped", "delivered"]:
        raise HTTPException(status_code=400, detail="Cannot cancel order that is already shipped or delivered")
    
    # Get order items
    items = db.query(OrderItem).filter(OrderItem.order_id == order_id).all()
    
    # Restore inventory
    async with httpx.AsyncClient() as client:
        for item in items:
            try:
                await client.post(
                    f"{INVENTORY_SERVICE_URL}/inventory/update/{item.product_id}",
                    json={
                        "quantity_change": item.quantity,
                        "reason": "order_cancelled",
                        "order_id": order_id
                    }
                )
            except httpx.HTTPError:
                pass  # Continue even if inventory update fails
    
    # Update order status
    order.status = "cancelled"
    db.commit()
    
    return {"message": "Order cancelled successfully", "orderId": order_id}


@router.get("/users/{user_id}")
def get_user(user_id: int, db: Session = Depends(get_db)):
    """Get user details"""
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    return user.to_dict()


@router.get("/users")
def get_all_users(skip: int = 0, limit: int = 100, db: Session = Depends(get_db)):
    """Get all users"""
    users = db.query(User).offset(skip).limit(limit).all()
    return [user.to_dict() for user in users]