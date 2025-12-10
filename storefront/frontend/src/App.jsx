import React, { useState, useEffect } from 'react';
import { BrowserRouter as Router, Routes, Route } from 'react-router-dom';
import Navbar from './components/Navbar';
import ProductList from './components/ProductList';
import Cart from './components/Cart';
import Checkout from './components/Checkout';
import OrderTracking from './components/OrderTracking';
import Admin from './components/Admin';

function App() {
  const [cartItems, setCartItems] = useState([]);

  // Load cart from localStorage on mount
  useEffect(() => {
    const savedCart = localStorage.getItem('cart');
    if (savedCart) {
      setCartItems(JSON.parse(savedCart));
    }
  }, []);

  // Save cart to localStorage whenever it changes
  useEffect(() => {
    localStorage.setItem('cart', JSON.stringify(cartItems));
  }, [cartItems]);

  // Add product to cart
  const handleAddToCart = (product) => {
    const existingItem = cartItems.find(item => item.id === product.id);
    
    if (existingItem) {
      // Increase quantity if product already in cart
      setCartItems(cartItems.map(item =>
        item.id === product.id
          ? { ...item, quantity: item.quantity + 1 }
          : item
      ));
    } else {
      // Add new product to cart
      setCartItems([...cartItems, { ...product, quantity: 1 }]);
    }

    // Show success notification
    showNotification(`${product.name} added to cart!`);
  };

  // Update quantity of item in cart
  const handleUpdateQuantity = (productId, newQuantity) => {
    if (newQuantity <= 0) {
      handleRemoveItem(productId);
      return;
    }
    
    setCartItems(cartItems.map(item =>
      item.id === productId
        ? { ...item, quantity: newQuantity }
        : item
    ));
  };

  // Remove item from cart
  const handleRemoveItem = (productId) => {
    const item = cartItems.find(item => item.id === productId);
    setCartItems(cartItems.filter(item => item.id !== productId));
    showNotification(`${item.name} removed from cart`);
  };

  // Place order and clear cart
  const handlePlaceOrder = async (orderData) => {
    setCartItems([]);
    localStorage.removeItem('cart');
  };

  // Show notification (simple implementation)
  const showNotification = (message) => {
    // You can replace this with a proper toast notification library
    const notification = document.createElement('div');
    notification.className = 'fixed top-20 right-4 bg-green-500 text-white px-6 py-3 rounded-lg shadow-lg z-50 animate-fade-in';
    notification.textContent = message;
    document.body.appendChild(notification);
    
    setTimeout(() => {
      notification.remove();
    }, 3000);
  };

  // Calculate total cart item count
  const cartItemCount = cartItems.reduce((total, item) => total + item.quantity, 0);

  return (
    <Router>
      <Routes>
        {/* Admin Route - No Navbar */}
        <Route path="/admin" element={<Admin />} />
        
        {/* Regular Routes - With Navbar */}
        <Route path="/*" element={
          <div className="min-h-screen bg-gray-50">
            <Navbar cartItemCount={cartItemCount} />
            
            <Routes>
              <Route 
                path="/" 
                element={<ProductList onAddToCart={handleAddToCart} />} 
              />
              
              <Route 
                path="/cart" 
                element={
                  <Cart 
                    cartItems={cartItems}
                    onUpdateQuantity={handleUpdateQuantity}
                    onRemoveItem={handleRemoveItem}
                  />
                } 
              />
              
              <Route 
                path="/checkout" 
                element={
                  <Checkout 
                    cartItems={cartItems}
                    onPlaceOrder={handlePlaceOrder}
                  />
                } 
              />
              
              <Route 
                path="/track" 
                element={<OrderTracking />} 
              />
            </Routes>
          </div>
        } />
      </Routes>
    </Router>
  );
}

export default App;