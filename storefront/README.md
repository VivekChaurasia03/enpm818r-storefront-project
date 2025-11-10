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

## 📝 License

MIT