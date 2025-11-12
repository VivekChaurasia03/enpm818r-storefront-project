# Storefront Microservices Platform

Cloud-native storefront application built with microservices architecture, deployed on AWS EKS with Kubernetes.

## 🏗️ Architecture
```
Frontend (React + Vite + Tailwind) → Nginx → Backend Microservices → MySQL
```

### Services:
- **Frontend**: React web application (Port 3000)
- **Inventory Service**: Product catalog management (Port 5002)
- **Orders Service**: Order processing (Port 5001)
- **Delivery Service**: Shipment tracking (Port 5003)
- **MySQL Database**: Shared database (Port 3307)

## 📋 Prerequisites

- Docker Desktop
- Git

## 🚀 Quick Start

### 1. Clone Repository
```bash
git clone <repository-url>
cd storefront
```

### 2. Start All Services
```bash
docker-compose up -d --build
```

### 3. Access Application
- **Frontend**: http://localhost:3000
- **Inventory API**: http://localhost:5002/api
- **Orders API**: http://localhost:5001/api
- **Delivery API**: http://localhost:5003/api

### 4. Stop Services
```bash
docker-compose down
```

### 5. Stop and Remove All Data
```bash
docker-compose down -v
```

## 📁 Project Structure
```
storefront/
├── docker-compose.yml       # Docker orchestration
├── init.sql                 # Database initialization
├── README.md               
│
├── frontend/                # React frontend
│   ├── src/
│   ├── Dockerfile
│   └── nginx.conf
│
├── backend/                 # Backend microservices
│   ├── inventory-service/
│   ├── orders-service/
│   └── delivery-service/
│
└── k8s/                    # Kubernetes manifests
    └── *.yaml
```

## 🧪 Testing

### Check Service Health
```bash
# All services
curl http://localhost:5002/health
curl http://localhost:5001/health
curl http://localhost:5003/health
```

### View Logs
```bash
docker logs inventory-service
docker logs orders-service
docker logs delivery-service
docker logs storefront-frontend
```

### Access Database
```bash
docker exec -it storefront-mysql mysql -uroot -proot storefront_db
```

## 🔧 Development

### Frontend Development
```bash
cd frontend
npm install
npm run dev
```

### Backend Development
```bash
cd backend/inventory-service
python -m venv venv
source venv/bin/activate  # Windows: venv\Scripts\activate
pip install -r requirements.txt
python -m app.main
```

## 📊 Database Schema

- **products**: Product catalog
- **users**: User information
- **orders**: Order records
- **order_items**: Order line items
- **deliveries**: Delivery tracking
- **inventory_changes**: Stock change history
- **admins**: Admin user accounts

## 🔐 Admin Access

The system includes an admin dashboard for order management.

**Default Admin Credentials:**
- Email: `admin@storefront.com`
- Password: `admin123`

**Admin Features:**
- View all orders
- Update order status
- Automatic email notifications to customers
- Order tracking management

**Access:** Navigate to `/admin` on the frontend

## 📧 Email Notifications

The system sends automated email notifications when order status changes.

**To Enable Real Email Notifications:**

**Setup Gmail for Class Project (Recommended):**

**Step 1: Setup Gmail App Password**
1. Enable 2-factor authentication on your Google account
2. Go to Google Account → Security → App passwords
3. Generate password for "Mail" (you'll get a 16-character code)
4. **Important**: Use the App Password, NOT your regular Gmail password

**Step 2: Update Configuration**
The `docker-compose.yml` is already configured for Gmail. Update these values:

```yaml
environment:
  SMTP_SERVER: smtp.gmail.com           # ✅ Already set
  SMTP_PORT: 587                        # ✅ Already set  
  SMTP_USER: your-actual-email@gmail.com     # 📝 Replace this
  SMTP_PASSWORD: abcd-efgh-ijkl-mnop         # 📝 Replace with App Password
  FROM_EMAIL: your-actual-email@gmail.com    # 📝 Replace this
```

**Step 3: Restart Containers**
```bash
docker-compose up -d --build
```

**Step 4: Test Email Flow**
1. Place order with real email address (yours or classmate's)
2. Login to admin: `admin@storefront.com` / `admin123`  
3. Update order status → Real email sent to customer!

**Gmail Limits:**
- **500 emails/day free** (perfect for class demo)
- **Real emails sent** to actual inboxes
- **No additional signup required** (use existing Gmail)

**Important:** Docker containers get environment variables from `docker-compose.yml`, not `.env` files.

**Email Triggers:**
- Order confirmed
- Order shipped (creates delivery tracking)
- Order delivered
- Order failed (restores inventory)

## 🔄 Order Status Flow

**Business Logic - Linear Status Progression:**

```
pending → confirmed → shipped → delivered
    ↓
  failed
```

**Status Transitions:**
- **pending**: Can move to `confirmed` or `failed` only
- **confirmed**: Can only move to `shipped` (no going back)
- **shipped**: Can only move to `delivered` (no going back)  
- **delivered**: Final state (no changes allowed)
- **failed**: Final state (no changes allowed)

**Admin Dashboard:**
- Dropdown shows only valid next statuses
- Final states (delivered/failed) are disabled
- Cannot skip steps in the progression

## 🛒 Features

### Customer Features
- Browse product catalog
- Add items to cart
- Guest checkout (no account required)
- Order tracking by Order ID
- Automatic email notifications

### Admin Features
- Admin login/dashboard
- View all orders with filtering
- Update order status
- Automatic inventory management
- Email notification system
- Delivery tracking integration

### System Features
- Microservices architecture
- Real-time inventory management
- Cross-service communication
- Database initialization with seed data
- Docker containerization
- Health check endpoints

## 🚢 Deployment

### Local (Docker Compose)
```bash
docker-compose up -d
```

### AWS EKS (Kubernetes)
```bash
kubectl apply -f k8s/
```

## 🛠️ Tech Stack

**Frontend:**
- React 18
- Vite
- Tailwind CSS
- React Router
- Axios

**Backend:**
- FastAPI (Python)
- SQLAlchemy
- MySQL 8.0
- Pydantic

**Infrastructure:**
- Docker
- Docker Compose
- Kubernetes
- AWS EKS
- Nginx

## 👥 Team

ENPM818R - Fall 2025 Group Project