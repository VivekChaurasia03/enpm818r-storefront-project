from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime
import httpx
import os
import hashlib
import smtplib
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from .database import get_db
from .models import Admin, Order, OrderItem
from pydantic import BaseModel, EmailStr
import logging
router = APIRouter()

INVENTORY_SERVICE_URL = os.getenv("INVENTORY_SERVICE_URL", "http://localhost:5002/api")
DELIVERY_SERVICE_URL = os.getenv("DELIVERY_SERVICE_URL", "http://localhost:5003/api")

# Email configuration
SMTP_SERVER = os.getenv("SMTP_SERVER", "smtp.gmail.com")
SMTP_PORT = int(os.getenv("SMTP_PORT", "587"))
SMTP_USER = os.getenv("SMTP_USER", "")
SMTP_PASSWORD = os.getenv("SMTP_PASSWORD", "")
FROM_EMAIL = os.getenv("FROM_EMAIL", "noreply@storefront.com")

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

class AdminLoginSchema(BaseModel):
    email: EmailStr
    password: str

class AdminOrderUpdateSchema(BaseModel):
    status: str


# Helper Functions
def generate_order_id():
    """Generate unique order ID"""
    timestamp = int(datetime.now().timestamp() * 1000)
    return f"ORD-2024-{timestamp}"


def hash_password(password: str) -> str:
    """Hash password using SHA-256"""
    return hashlib.sha256(password.encode()).hexdigest()


def verify_admin(admin_id: int, db: Session) -> Admin:
    """Verify if admin exists"""
    admin = db.query(Admin).filter(Admin.id == admin_id).first()
    if not admin:
        raise HTTPException(status_code=403, detail="Admin access required")
    return admin


def send_email(to_email: str, subject: str, body: str):
    """Send email notification"""
    if not SMTP_USER or not SMTP_PASSWORD:
        print(f"Email not configured - would send: {subject} to {to_email}")
        return
    
    try:
        msg = MIMEMultipart()
        msg['From'] = FROM_EMAIL
        msg['To'] = to_email
        msg['Subject'] = subject
        
        msg.attach(MIMEText(body, 'plain'))
        
        server = smtplib.SMTP(SMTP_SERVER, SMTP_PORT)
        server.starttls()
        server.login(SMTP_USER, SMTP_PASSWORD)
        text = msg.as_string()
        server.sendmail(FROM_EMAIL, to_email, text)
        server.quit()
        
        print(f"Email sent successfully to {to_email}")
    except Exception as e:
        print(f"Failed to send email to {to_email}: {e}")


def get_order_status_email_content(order_id: str, status: str, customer_name: str):
    """Generate email content for order status updates"""
    status_messages = {
        "confirmed": {
            "subject": f"Order Confirmed - {order_id}",
            "body": f"Hello {customer_name},\n\nGreat news! Your order {order_id} has been confirmed and payment has been verified.\n\nWe'll start processing your order soon and notify you when it ships.\n\nThank you for your business!\n\nBest regards,\nStorefront Team"
        },
        "shipped": {
            "subject": f"Order Shipped - {order_id}",
            "body": f"Hello {customer_name},\n\nYour order {order_id} has been shipped! \n\nYou'll receive tracking information shortly. You can also track your package on the carrier's website using your tracking number.\n\nExpected delivery: 3-5 business days\n\nThank you for your business!\n\nBest regards,\nStorefront Team"
        },
        "delivered": {
            "subject": f"Order Delivered - {order_id}",
            "body": f"Hello {customer_name},\n\nGreat news! Your order {order_id} has been delivered.\n\nWe hope you love your purchase! If you have any questions or concerns, please don't hesitate to contact us.\n\nThank you for choosing us!\n\nBest regards,\nStorefront Team"
        },
        "failed": {
            "subject": f"Order Issue - {order_id}",
            "body": f"Hello {customer_name},\n\nWe're sorry to inform you that there was an issue with your order {order_id}.\n\nOur team will contact you shortly to resolve this matter. Any charges will be refunded accordingly.\n\nWe apologize for the inconvenience.\n\nBest regards,\nStorefront Team"
        }
    }
    
    return status_messages.get(status, {
        "subject": f"Order Update - {order_id}",
        "body": f"Hello {customer_name},\n\nYour order {order_id} status has been updated to: {status}\n\nThank you for your business!\n\nBest regards,\nStorefront Team"
    })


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
    logging.error("got new order")
    # Generate order ID
    order_id = generate_order_id()
    
    # Calculate total
    total_amount = sum(item.price * item.quantity for item in order_data.items)
    
    # Check and update inventory
    await check_and_update_inventory(order_data.items, order_id)
    
    # Create order (store customer info directly - no user table needed)
    order = Order(
        order_id=order_id,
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
    
    try:
        async with httpx.AsyncClient() as client:
            await client.post(
                f"{DELIVERY_SERVICE_URL}/delivery",
                json={
                    "orderId": order_id,
                    "carrier": "FedEx",
                    "carrierService": "Express"
                }
            )
    except httpx.HTTPError:
        pass  # Continue even if delivery creation fails
    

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


# User routes removed - using guest checkout only


# Admin Routes

@router.post("/admin/login")
def admin_login(login_data: AdminLoginSchema, db: Session = Depends(get_db)):
    """Admin login"""
    admin = db.query(Admin).filter(Admin.email == login_data.email).first()
    
    if not admin:
        raise HTTPException(status_code=401, detail="Invalid credentials")
    
    # Check password
    if admin.password != hash_password(login_data.password):
        raise HTTPException(status_code=401, detail="Invalid credentials")
    
    return {
        "message": "Login successful",
        "user": admin.to_dict()
    }


@router.get("/admin/orders")
def get_admin_orders(
    skip: int = 0,
    limit: int = 100,
    status: Optional[str] = None,
    admin_id: int = 1,  # Simple admin validation - in real app use JWT
    db: Session = Depends(get_db)
):
    """Get all orders for admin dashboard"""
    # Verify admin
    verify_admin(admin_id, db)
    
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


@router.put("/admin/orders/{order_id}/status")
async def admin_update_order_status(
    order_id: str,
    status_update: AdminOrderUpdateSchema,
    admin_id: int = 1,  # Simple admin validation
    db: Session = Depends(get_db)
):
    """Admin update order status with business logic"""
    # Verify admin
    verify_admin(admin_id, db)
    
    order = db.query(Order).filter(Order.order_id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    
    # Validate status transitions (business logic)
    old_status = order.status
    new_status = status_update.status
    
    # Define valid status transitions
    valid_transitions = {
        "pending": ["confirmed", "failed"],  # Can only confirm or fail from pending
        "confirmed": ["shipped"],            # Once confirmed, can only ship
        "shipped": ["delivered"],            # Once shipped, can only deliver
        "delivered": [],                     # Final state - no transitions
        "failed": []                         # Final state - no transitions
    }
    
    # Check if transition is valid
    if new_status not in valid_transitions.get(old_status, []):
        if old_status == new_status:
            raise HTTPException(status_code=400, detail=f"Order is already {old_status}")
        raise HTTPException(
            status_code=400, 
            detail=f"Cannot change order status from '{old_status}' to '{new_status}'. Valid transitions: {valid_transitions.get(old_status, [])}"
        )
    
    # Handle failed orders - restore inventory (only from pending)
    if new_status == "failed" and old_status == "pending":
        items = db.query(OrderItem).filter(OrderItem.order_id == order_id).all()
        
        # Restore inventory
        async with httpx.AsyncClient() as client:
            for item in items:
                try:
                    await client.post(
                        f"{INVENTORY_SERVICE_URL}/inventory/update/{item.product_id}",
                        json={
                            "quantity_change": item.quantity,
                            "reason": "order_failed",
                            "order_id": order_id
                        }
                    )
                except httpx.HTTPError:
                    pass  # Continue even if inventory update fails
    
    # Create delivery when status changes to shipped
    if status_update.status == "shipped" and old_status != "shipped":
        try:
            async with httpx.AsyncClient() as client:
                await client.post(
                    f"{DELIVERY_SERVICE_URL}/delivery",
                    json={
                        "orderId": order_id,
                        "carrier": "FedEx",
                        "carrierService": "Express"
                    }
                )
        except httpx.HTTPError:
            pass  # Continue even if delivery creation fails
    
    # Update order status
    order.status = status_update.status
    db.commit()
    db.refresh(order)
    
    # Send email notification for important status changes
    if status_update.status in ["confirmed", "shipped", "delivered", "failed"]:
        try:
            email_content = get_order_status_email_content(
                order_id, 
                status_update.status, 
                order.user_name or "Customer"
            )
            send_email(
                order.user_email,
                email_content["subject"],
                email_content["body"]
            )
        except Exception as e:
            print(f"Failed to send email notification: {e}")
    
    return {
        "message": f"Order status updated from {old_status} to {status_update.status}",
        "order": order.to_dict()
    }