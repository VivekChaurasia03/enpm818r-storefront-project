import React from 'react';

function CartItem({ item, onUpdateQuantity, onRemove }) {
  const handleQuantityChange = (newQuantity) => {
    if (newQuantity < 1) return;
    onUpdateQuantity(item.id, newQuantity);
  };

  return (
    <div className="flex items-center bg-white p-5 rounded-xl shadow-md hover:shadow-xl transition-shadow duration-300 mb-4 border border-gray-100">
      {/* Product Image */}
      <img 
        src={item.image} 
        alt={item.name}
        className="w-28 h-28 object-cover rounded-lg mr-5 shadow-sm"
      />

      {/* Product Info */}
      <div className="flex-1">
        <h3 className="text-xl font-bold text-slate-800 mb-1">
          {item.name}
        </h3>
        <p className="text-gray-500 text-sm mb-2">SKU: {item.sku}</p>
        <p className="text-green-600 text-2xl font-bold">
          ${item.price.toFixed(2)} 
          <span className="text-sm text-gray-500 font-normal ml-2">each</span>
        </p>
      </div>

      {/* Quantity Controls */}
      <div className="flex flex-col items-end space-y-3">
        {/* Quantity Adjuster */}
        <div className="flex items-center space-x-3 bg-gray-50 rounded-lg px-4 py-2 border border-gray-200">
          <button 
            onClick={() => handleQuantityChange(item.quantity - 1)}
            className="w-9 h-9 flex items-center justify-center bg-white border-2 border-blue-500 text-blue-600 rounded-lg hover:bg-blue-500 hover:text-white transition-all duration-300 font-bold text-lg active:scale-95"
            aria-label="Decrease quantity"
          >
            -
          </button>
          
          <span className="text-xl font-bold text-slate-800 w-12 text-center">
            {item.quantity}
          </span>
          
          <button 
            onClick={() => handleQuantityChange(item.quantity + 1)}
            className="w-9 h-9 flex items-center justify-center bg-white border-2 border-blue-500 text-blue-600 rounded-lg hover:bg-blue-500 hover:text-white transition-all duration-300 font-bold text-lg active:scale-95"
            aria-label="Increase quantity"
          >
            +
          </button>
        </div>

        {/* Subtotal */}
        <div className="text-right">
          <p className="text-sm text-gray-500">Subtotal</p>
          <p className="text-2xl font-bold text-slate-800">
            ${(item.price * item.quantity).toFixed(2)}
          </p>
        </div>

        {/* Remove Button */}
        <button 
          onClick={() => onRemove(item.id)}
          className="text-red-600 hover:text-red-800 font-semibold flex items-center space-x-2 transition-colors duration-300 hover:bg-red-50 px-3 py-1 rounded-lg"
        >
          <svg 
            className="w-5 h-5" 
            fill="none" 
            stroke="currentColor" 
            viewBox="0 0 24 24"
          >
            <path 
              strokeLinecap="round" 
              strokeLinejoin="round" 
              strokeWidth={2} 
              d="M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16" 
            />
          </svg>
          <span>Remove</span>
        </button>
      </div>
    </div>
  );
}

export default CartItem;