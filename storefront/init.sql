-- Create database and select it
CREATE DATABASE IF NOT EXISTS storefront_db
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;
USE storefront_db;

-- OPTIONAL: create an application user (uncomment if you want app user)
-- CREATE USER IF NOT EXISTS 'storefront_user'@'%' IDENTIFIED BY 'storefront_pass';
-- GRANT ALL PRIVILEGES ON storefront_db.* TO 'storefront_user'@'%';
-- FLUSH PRIVILEGES;

-- Products (Inventory)
CREATE TABLE IF NOT EXISTS products (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    price DECIMAL(10,2) NOT NULL,
    image VARCHAR(500),
    category VARCHAR(100),
    stock INT DEFAULT 0,
    sku VARCHAR(100) UNIQUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_category (category),
    INDEX idx_sku (sku)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Inventory changes
CREATE TABLE IF NOT EXISTS inventory_changes (
    id INT AUTO_INCREMENT PRIMARY KEY,
    product_id INT NOT NULL,
    order_id VARCHAR(50),
    quantity_change INT NOT NULL,
    previous_stock INT,
    new_stock INT,
    reason VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE,
    INDEX idx_product_id (product_id),
    INDEX idx_order_id (order_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Users (shared)
CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    name VARCHAR(255),
    phone VARCHAR(20),
    address JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Orders
CREATE TABLE IF NOT EXISTS orders (
    id INT AUTO_INCREMENT PRIMARY KEY,
    order_id VARCHAR(50) UNIQUE NOT NULL,
    user_id INT,
    user_email VARCHAR(255),
    user_name VARCHAR(255),
    shipping_address JSON,
    payment_info JSON,
    total_amount DECIMAL(10,2),
    status VARCHAR(50),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_order_id (order_id),
    INDEX idx_user_id (user_id),
    INDEX idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Order items
CREATE TABLE IF NOT EXISTS order_items (
    id INT AUTO_INCREMENT PRIMARY KEY,
    order_id VARCHAR(50) NOT NULL,
    product_id INT NOT NULL,
    product_name VARCHAR(255),
    quantity INT NOT NULL,
    price_at_purchase DECIMAL(10,2),
    subtotal DECIMAL(10,2),
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE,
    INDEX idx_order_id (order_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Deliveries
CREATE TABLE IF NOT EXISTS deliveries (
    id INT AUTO_INCREMENT PRIMARY KEY,
    delivery_id VARCHAR(50) UNIQUE NOT NULL,
    order_id VARCHAR(50) NOT NULL,
    tracking_number VARCHAR(100) UNIQUE,
    carrier VARCHAR(100),
    carrier_service VARCHAR(100),
    origin JSON,
    destination JSON,
    status VARCHAR(50),
    estimated_delivery TIMESTAMP,
    actual_delivery TIMESTAMP NULL,
    events JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    INDEX idx_order_id (order_id),
    INDEX idx_tracking_number (tracking_number),
    INDEX idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Admins
CREATE TABLE IF NOT EXISTS admins (
    id INT AUTO_INCREMENT PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    password VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Seed products (idempotent on unique sku via ON DUPLICATE KEY)
INSERT INTO products (name, description, price, image, category, stock, sku)
VALUES
('MacBook Pro 16"', 'Powerful laptop for professionals with M3 Pro chip, 16GB RAM, and 512GB SSD', 2499.99, 'https://images.unsplash.com/photo-1496181133206-80ce9b88a853?w=400&h=400&fit=crop', 'Electronics', 15, 'MBP-16-2024'),
('iPhone 15 Pro', 'Latest smartphone with titanium design, A17 Pro chip, and advanced camera system', 999.99, 'https://images.unsplash.com/photo-1678652197831-2d180705cd2c?w=400&h=400&fit=crop', 'Electronics', 30, 'IPH-15-PRO'),
('AirPods Pro', 'Premium wireless earbuds with active noise cancellation and spatial audio', 249.99, 'https://images.unsplash.com/photo-1600294037681-c80b4cb5b434?w=400&h=400&fit=crop', 'Electronics', 50, 'APP-GEN2'),
('iPad Air', 'Versatile tablet for work and creativity with M1 chip and 10.9-inch display', 599.99, 'https://images.unsplash.com/photo-1561154464-82e9adf32764?w=400&h=400&fit=crop', 'Electronics', 20, 'IPAD-AIR-5'),
('Apple Watch Series 9', 'Advanced health and fitness tracking with always-on Retina display', 399.99, 'https://images.unsplash.com/photo-1434494878577-86c23bcb06b9?w=400&h=400&fit=crop', 'Electronics', 25, 'AW-S9'),
('Magic Keyboard', 'Wireless keyboard with numeric keypad and rechargeable battery', 149.99, 'https://images.unsplash.com/photo-1595225476474-87563907a212?w=400&h=400&fit=crop', 'Accessories', 40, 'MK-NUM'),
('Magic Mouse', 'Wireless multi-touch mouse with rechargeable battery', 79.99, 'https://images.unsplash.com/photo-1643829434278-f5a36be79c43?w=400&h=400&fit=crop', 'Accessories', 35, 'MM-2'),
('Studio Display', '27-inch 5K Retina display with built-in camera and speakers', 1599.99, 'https://images.unsplash.com/photo-1527443195645-1133f7f28990?w=400&h=400&fit=crop', 'Electronics', 10, 'SD-27')
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  description = VALUES(description),
  price = VALUES(price),
  image = VALUES(image),
  category = VALUES(category),
  stock = VALUES(stock);

-- Seed admin user (password is hashed 'admin123' using SHA-256)
INSERT INTO admins (email, name, password)
VALUES ('admin@storefront.com', 'Store Admin', SHA2('admin123', 256))
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  password = VALUES(password);
