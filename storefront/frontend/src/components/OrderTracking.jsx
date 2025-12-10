import React, { useState } from 'react';
import { ordersService, deliveryService } from '../services/api';

function OrderTracking() {
  const [searchQuery, setSearchQuery] = useState('');
  const [searchType, setSearchType] = useState('order'); // 'order' or 'tracking'
  const [loading, setLoading] = useState(false);
  const [result, setResult] = useState(null);
  const [error, setError] = useState('');

  const handleSearch = async (e) => {
    e.preventDefault();
    
    if (!searchQuery.trim()) {
      setError('Please enter an order ID or tracking number');
      return;
    }

    setLoading(true);
    setError('');
    setResult(null);

    try {
      let response;
      if (searchType === 'order') {
        response = await ordersService.getOrderById(searchQuery.trim());
      } else {
        response = await deliveryService.trackByNumber(searchQuery.trim());
      }
      
      setResult(response.data);
    } catch (err) {
      setError(searchType === 'order' ? 'Order not found' : 'Tracking information not found');
      console.error('Search error:', err);
    } finally {
      setLoading(false);
    }
  };

  const getStatusColor = (status) => {
    const colors = {
      pending: 'bg-yellow-100 text-yellow-800',
      confirmed: 'bg-blue-100 text-blue-800',
      shipped: 'bg-purple-100 text-purple-800',
      delivered: 'bg-green-100 text-green-800',
      failed: 'bg-red-100 text-red-800',
      order_received: 'bg-blue-100 text-blue-800',
      in_transit: 'bg-purple-100 text-purple-800',
      out_for_delivery: 'bg-orange-100 text-orange-800'
    };
    return colors[status] || 'bg-gray-100 text-gray-800';
  };

  const formatCurrency = (amount) => {
    return new Intl.NumberFormat('en-US', {
      style: 'currency',
      currency: 'USD'
    }).format(amount);
  };

  return (
    <div className="min-h-screen bg-gray-50 py-12">
      <div className="max-w-4xl mx-auto px-4 sm:px-6 lg:px-8">
        <div className="text-center mb-8">
          <h1 className="text-4xl font-bold text-gray-900 mb-4">Track Your Order</h1>
          <p className="text-xl text-gray-600">
            Enter your order ID or tracking number to see the latest status
          </p>
        </div>

        {/* Search Form */}
        <div className="bg-white rounded-lg shadow-md p-6 mb-8">
          <form onSubmit={handleSearch}>
            <div className="flex flex-col md:flex-row gap-4 mb-4">
              <div className="flex-1">
                <label className="block text-sm font-medium text-gray-700 mb-2">
                  Search by:
                </label>
                <select
                  value={searchType}
                  onChange={(e) => setSearchType(e.target.value)}
                  className="block w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-blue-500 focus:border-blue-500"
                >
                  <option value="order">Order ID</option>
                  <option value="tracking">Tracking Number</option>
                </select>
              </div>
              
              <div className="flex-2">
                <label className="block text-sm font-medium text-gray-700 mb-2">
                  {searchType === 'order' ? 'Order ID' : 'Tracking Number'}
                </label>
                <input
                  type="text"
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  placeholder={searchType === 'order' ? 'e.g., ORD-2024-123456789' : 'e.g., TRK-ABC123DEF456'}
                  className="block w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-blue-500 focus:border-blue-500"
                />
              </div>
            </div>
            
            <button
              type="submit"
              disabled={loading}
              className={`w-full ${loading ? 'bg-gray-400 cursor-not-allowed' : 'bg-blue-600 hover:bg-blue-700'} text-white py-3 px-4 rounded-md font-semibold transition-colors`}
            >
              {loading ? 'Searching...' : 'Track Order'}
            </button>
          </form>
        </div>

        {/* Error Message */}
        {error && (
          <div className="bg-red-50 border border-red-200 text-red-600 px-4 py-3 rounded-md mb-6">
            {error}
          </div>
        )}

        {/* Results */}
        {result && (
          <div className="bg-white rounded-lg shadow-md overflow-hidden">
            {searchType === 'order' ? (
              /* Order Information */
              <div>
                <div className="px-6 py-4 bg-gray-50 border-b">
                  <h2 className="text-2xl font-bold text-gray-900">Order Details</h2>
                </div>
                
                <div className="p-6 space-y-6">
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
                    <div>
                      <h3 className="text-lg font-semibold text-gray-900 mb-3">Order Information</h3>
                      <div className="space-y-2">
                        <p><span className="font-medium">Order ID:</span> {result.orderId}</p>
                        <p><span className="font-medium">Date:</span> {new Date(result.createdAt).toLocaleDateString()}</p>
                        <p><span className="font-medium">Total:</span> {formatCurrency(result.totalAmount)}</p>
                        <p><span className="font-medium">Status:</span> 
                          <span className={`ml-2 inline-flex px-2 py-1 text-xs font-semibold rounded-full ${getStatusColor(result.status)}`}>
                            {result.status}
                          </span>
                        </p>
                      </div>
                    </div>
                    
                    <div>
                      <h3 className="text-lg font-semibold text-gray-900 mb-3">Customer Information</h3>
                      <div className="space-y-2">
                        <p><span className="font-medium">Name:</span> {result.userName}</p>
                        <p><span className="font-medium">Email:</span> {result.userEmail}</p>
                        {result.shippingAddress && (
                          <div>
                            <span className="font-medium">Address:</span>
                            <p className="text-sm text-gray-600 mt-1">
                              {result.shippingAddress.street}<br/>
                              {result.shippingAddress.city}, {result.shippingAddress.state} {result.shippingAddress.zipCode}
                            </p>
                          </div>
                        )}
                      </div>
                    </div>
                  </div>

                  {/* Items */}
                  {result.items && result.items.length > 0 && (
                    <div>
                      <h3 className="text-lg font-semibold text-gray-900 mb-3">Order Items</h3>
                      <div className="space-y-3">
                        {result.items.map((item, index) => (
                          <div key={index} className="flex justify-between items-center py-2 border-b border-gray-200 last:border-b-0">
                            <div>
                              <p className="font-medium">{item.productName}</p>
                              <p className="text-sm text-gray-600">Quantity: {item.quantity}</p>
                            </div>
                            <p className="font-semibold">{formatCurrency(item.subtotal)}</p>
                          </div>
                        ))}
                      </div>
                    </div>
                  )}

                  {result.status === 'shipped' && (
                    <div className="bg-blue-50 border border-blue-200 rounded-md p-4">
                      <p className="text-blue-800">
                        <strong>Your order has been shipped!</strong> You should receive tracking information via email shortly. 
                        You can also track your package directly on the carrier's website.
                      </p>
                    </div>
                  )}
                </div>
              </div>
            ) : (
              /* Tracking Information */
              <div>
                <div className="px-6 py-4 bg-gray-50 border-b">
                  <h2 className="text-2xl font-bold text-gray-900">Tracking Details</h2>
                </div>
                
                <div className="p-6 space-y-6">
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
                    <div>
                      <h3 className="text-lg font-semibold text-gray-900 mb-3">Shipment Information</h3>
                      <div className="space-y-2">
                        <p><span className="font-medium">Tracking Number:</span> {result.trackingNumber}</p>
                        <p><span className="font-medium">Carrier:</span> {result.carrier}</p>
                        <p><span className="font-medium">Service:</span> {result.carrierService}</p>
                        <p><span className="font-medium">Status:</span> 
                          <span className={`ml-2 inline-flex px-2 py-1 text-xs font-semibold rounded-full ${getStatusColor(result.status)}`}>
                            {result.status.replace(/_/g, ' ')}
                          </span>
                        </p>
                        {result.estimatedDelivery && (
                          <p><span className="font-medium">Estimated Delivery:</span> {new Date(result.estimatedDelivery).toLocaleDateString()}</p>
                        )}
                        {result.actualDelivery && (
                          <p><span className="font-medium">Delivered:</span> {new Date(result.actualDelivery).toLocaleDateString()}</p>
                        )}
                      </div>
                    </div>
                    
                    <div>
                      <h3 className="text-lg font-semibold text-gray-900 mb-3">Route</h3>
                      <div className="space-y-2">
                        {result.origin && (
                          <p><span className="font-medium">From:</span> {result.origin.city}, {result.origin.state}</p>
                        )}
                        {result.destination && (
                          <p><span className="font-medium">To:</span> {result.destination.city}, {result.destination.state}</p>
                        )}
                      </div>
                    </div>
                  </div>

                  {/* Tracking Events */}
                  {result.events && result.events.length > 0 && (
                    <div>
                      <h3 className="text-lg font-semibold text-gray-900 mb-3">Tracking History</h3>
                      <div className="space-y-4">
                        {result.events.map((event, index) => (
                          <div key={index} className="flex items-start space-x-3 pb-4 border-b border-gray-200 last:border-b-0">
                            <div className="flex-shrink-0">
                              <div className="w-2 h-2 bg-blue-600 rounded-full mt-2"></div>
                            </div>
                            <div className="flex-1">
                              <p className="font-medium text-gray-900">{event.description}</p>
                              <p className="text-sm text-gray-600">{event.location}</p>
                              <p className="text-xs text-gray-500 mt-1">
                                {new Date(event.timestamp).toLocaleString()}
                              </p>
                            </div>
                          </div>
                        ))}
                      </div>
                    </div>
                  )}
                </div>
              </div>
            )}
          </div>
        )}

        {/* Help Section */}
        <div className="mt-12 bg-white rounded-lg shadow-md p-6">
          <h3 className="text-lg font-semibold text-gray-900 mb-4">Need Help?</h3>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4 text-sm text-gray-600">
            <div>
              <h4 className="font-medium text-gray-900 mb-2">Order ID Format:</h4>
              <p>Order IDs start with "ORD-2024-" followed by numbers (e.g., ORD-2024-1699123456789)</p>
            </div>
            <div>
              <h4 className="font-medium text-gray-900 mb-2">Tracking Numbers:</h4>
              <p>Tracking numbers start with "TRK-" followed by letters and numbers (e.g., TRK-ABC123DEF456)</p>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

export default OrderTracking;