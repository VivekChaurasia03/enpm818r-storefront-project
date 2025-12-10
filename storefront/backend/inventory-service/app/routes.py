from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from typing import List, Optional
from .database import get_db
from .models import Product, InventoryChange
from pydantic import BaseModel

router = APIRouter()

# Pydantic schemas
class ProductCreate(BaseModel):
    name: str
    description: Optional[str] = None
    price: float
    image: Optional[str] = None
    category: Optional[str] = None
    stock: int = 0
    sku: str

class ProductUpdate(BaseModel):
    name: Optional[str] = None
    description: Optional[str] = None
    price: Optional[float] = None
    image: Optional[str] = None
    category: Optional[str] = None
    stock: Optional[int] = None
    sku: Optional[str] = None

class StockUpdate(BaseModel):
    quantity_change: int
    reason: str
    order_id: Optional[str] = None


# Routes

@router.get("/")
def root():
    return {"service": "Inventory Service", "status": "running", "version": "1.0.0"}


@router.get("/products")
def get_all_products(
    skip: int = 0,
    limit: int = 100,
    category: Optional[str] = None,
    db: Session = Depends(get_db)
):
    """Get all products with optional filtering"""
    query = db.query(Product)
    
    if category:
        query = query.filter(Product.category == category)
    
    products = query.offset(skip).limit(limit).all()
    return [product.to_dict() for product in products]


@router.get("/products/{product_id}")
def get_product(product_id: int, db: Session = Depends(get_db)):
    """Get a single product by ID"""
    product = db.query(Product).filter(Product.id == product_id).first()
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    return product.to_dict()


@router.get("/products/sku/{sku}")
def get_product_by_sku(sku: str, db: Session = Depends(get_db)):
    """Get a product by SKU"""
    product = db.query(Product).filter(Product.sku == sku).first()
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    return product.to_dict()


@router.post("/products")
def create_product(product: ProductCreate, db: Session = Depends(get_db)):
    """Create a new product"""
    # Check if SKU already exists
    existing = db.query(Product).filter(Product.sku == product.sku).first()
    if existing:
        raise HTTPException(status_code=400, detail="SKU already exists")
    
    db_product = Product(**product.dict())
    db.add(db_product)
    db.commit()
    db.refresh(db_product)
    return db_product.to_dict()


@router.put("/products/{product_id}")
def update_product(product_id: int, product: ProductUpdate, db: Session = Depends(get_db)):
    """Update a product"""
    db_product = db.query(Product).filter(Product.id == product_id).first()
    if not db_product:
        raise HTTPException(status_code=404, detail="Product not found")
    
    update_data = product.dict(exclude_unset=True)
    for key, value in update_data.items():
        setattr(db_product, key, value)
    
    db.commit()
    db.refresh(db_product)
    return db_product.to_dict()


@router.delete("/products/{product_id}")
def delete_product(product_id: int, db: Session = Depends(get_db)):
    """Delete a product"""
    db_product = db.query(Product).filter(Product.id == product_id).first()
    if not db_product:
        raise HTTPException(status_code=404, detail="Product not found")
    
    db.delete(db_product)
    db.commit()
    return {"message": "Product deleted successfully"}


@router.get("/products/search")
def search_products(
    q: str = Query(..., min_length=1),
    db: Session = Depends(get_db)
):
    """Search products by name or description"""
    search_term = f"%{q}%"
    products = db.query(Product).filter(
        (Product.name.like(search_term)) | 
        (Product.description.like(search_term))
    ).all()
    return [product.to_dict() for product in products]


@router.get("/inventory/check/{product_id}")
def check_stock(
    product_id: int,
    quantity: int = Query(1, ge=1),
    db: Session = Depends(get_db)
):
    """Check if product has sufficient stock"""
    product = db.query(Product).filter(Product.id == product_id).first()
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    
    return {
        "product_id": product_id,
        "available": product.stock >= quantity,
        "current_stock": product.stock,
        "requested_quantity": quantity
    }


@router.post("/inventory/update/{product_id}")
def update_stock(
    product_id: int,
    stock_update: StockUpdate,
    db: Session = Depends(get_db)
):
    """Update product stock"""
    product = db.query(Product).filter(Product.id == product_id).first()
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    
    previous_stock = product.stock
    new_stock = previous_stock + stock_update.quantity_change
    
    if new_stock < 0:
        raise HTTPException(status_code=400, detail="Insufficient stock")
    
    # Update product stock
    product.stock = new_stock
    
    # Log inventory change
    inventory_change = InventoryChange(
        product_id=product_id,
        order_id=stock_update.order_id,
        quantity_change=stock_update.quantity_change,
        previous_stock=previous_stock,
        new_stock=new_stock,
        reason=stock_update.reason
    )
    
    db.add(inventory_change)
    db.commit()
    db.refresh(product)
    
    return {
        "message": "Stock updated successfully",
        "product": product.to_dict(),
        "change": inventory_change.to_dict()
    }


@router.get("/inventory/history/{product_id}")
def get_inventory_history(product_id: int, db: Session = Depends(get_db)):
    """Get inventory change history for a product"""
    product = db.query(Product).filter(Product.id == product_id).first()
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    
    changes = db.query(InventoryChange).filter(
        InventoryChange.product_id == product_id
    ).order_by(InventoryChange.created_at.desc()).all()
    
    return {
        "product_id": product_id,
        "product_name": product.name,
        "current_stock": product.stock,
        "history": [change.to_dict() for change in changes]
    }