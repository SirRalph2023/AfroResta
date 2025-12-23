-- ============================================================================
-- UBUNTU RESTO - Complete Database Schema
-- PostgreSQL 15+ with TimescaleDB extension for time-series data
-- ============================================================================

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "postgis";  -- For GPS coordinates
CREATE EXTENSION IF NOT EXISTS "pg_trgm";  -- For text search
CREATE EXTENSION IF NOT EXISTS "timescaledb";  -- For time-series data

-- ============================================================================
-- CORE AUTHENTICATION & AUTHORIZATION
-- ============================================================================

CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email VARCHAR(255) UNIQUE NOT NULL,
    phone VARCHAR(20) UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    role VARCHAR(50) NOT NULL CHECK (role IN ('owner', 'manager', 'waiter', 'chef', 'cashier', 'cleaner')),
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NOT NULL,
    face_encoding TEXT,  -- Base64 encoded face recognition data
    fingerprint_hash VARCHAR(255),
    trust_score INTEGER DEFAULT 75 CHECK (trust_score BETWEEN 0 AND 100),
    status VARCHAR(20) DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'terminated')),
    last_login TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE user_sessions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    device_id VARCHAR(255),
    ip_address INET,
    gps_location GEOGRAPHY(POINT, 4326),
    login_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    logout_time TIMESTAMP,
    session_token TEXT NOT NULL,
    is_active BOOLEAN DEFAULT TRUE
);

-- ============================================================================
-- RESTAURANT MANAGEMENT
-- ============================================================================

CREATE TABLE restaurants (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    owner_id UUID REFERENCES users(id) ON DELETE RESTRICT,
    name VARCHAR(255) NOT NULL,
    legal_name VARCHAR(255),
    registration_number VARCHAR(100),
    vat_number VARCHAR(50),
    address TEXT NOT NULL,
    city VARCHAR(100),
    province VARCHAR(100),
    country VARCHAR(100) DEFAULT 'South Africa',
    postal_code VARCHAR(20),
    gps_location GEOGRAPHY(POINT, 4326),
    phone VARCHAR(20),
    email VARCHAR(255),
    website VARCHAR(255),
    timezone VARCHAR(50) DEFAULT 'Africa/Johannesburg',
    currency VARCHAR(3) DEFAULT 'ZAR',
    license_tier VARCHAR(20) DEFAULT 'startup' CHECK (license_tier IN ('startup', 'growth', 'enterprise')),
    license_expiry DATE,
    is_active BOOLEAN DEFAULT TRUE,
    settings JSONB DEFAULT '{}',  -- Store configuration as JSON
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE restaurant_staff (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    role VARCHAR(50) NOT NULL,
    hourly_rate DECIMAL(10, 2),
    base_salary DECIMAL(10, 2),
    employment_type VARCHAR(20) CHECK (employment_type IN ('permanent', 'part-time', 'casual', 'contractor')),
    start_date DATE NOT NULL,
    end_date DATE,
    is_active BOOLEAN DEFAULT TRUE,
    permissions JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(restaurant_id, user_id)
);

CREATE TABLE restaurant_tables (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    table_number VARCHAR(20) NOT NULL,
    table_name VARCHAR(100),
    capacity INTEGER NOT NULL,
    section VARCHAR(50),  -- e.g., 'indoor', 'patio', 'bar', 'vip'
    x_position INTEGER,  -- For floor plan visualization
    y_position INTEGER,
    qr_code TEXT UNIQUE,  -- For QR menu access
    status VARCHAR(20) DEFAULT 'available' CHECK (status IN ('available', 'occupied', 'reserved', 'cleaning', 'out-of-service')),
    is_active BOOLEAN DEFAULT TRUE,
    UNIQUE(restaurant_id, table_number)
);

-- ============================================================================
-- MENU MANAGEMENT
-- ============================================================================

CREATE TABLE menu_categories (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    description TEXT,
    display_order INTEGER DEFAULT 0,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE menu_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    category_id UUID REFERENCES menu_categories(id) ON DELETE SET NULL,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    price DECIMAL(10, 2) NOT NULL,
    cost DECIMAL(10, 2),  -- Cost to make (for profit margin calculation)
    sku VARCHAR(100),
    barcode VARCHAR(100),
    image_url TEXT,
    preparation_time INTEGER,  -- In minutes
    calories INTEGER,
    is_vegetarian BOOLEAN DEFAULT FALSE,
    is_vegan BOOLEAN DEFAULT FALSE,
    is_gluten_free BOOLEAN DEFAULT FALSE,
    is_halal BOOLEAN DEFAULT FALSE,
    allergens TEXT[],  -- Array of allergens
    tags TEXT[],  -- e.g., ['spicy', 'chef-special', 'popular']
    ai_description TEXT,  -- AI-generated marketing description
    is_available BOOLEAN DEFAULT TRUE,
    display_order INTEGER DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE menu_item_modifiers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    menu_item_id UUID REFERENCES menu_items(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,  -- e.g., 'Extra Cheese', 'No Onions'
    price_adjustment DECIMAL(10, 2) DEFAULT 0.00,
    is_required BOOLEAN DEFAULT FALSE,
    display_order INTEGER DEFAULT 0
);

CREATE TABLE menu_item_recipes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    menu_item_id UUID REFERENCES menu_items(id) ON DELETE CASCADE,
    stock_item_id UUID,  -- Reference to stock (created later)
    quantity DECIMAL(10, 3) NOT NULL,
    unit VARCHAR(20) NOT NULL,  -- 'g', 'ml', 'pieces', etc.
    notes TEXT
);

-- ============================================================================
-- ORDERS & BILLING
-- ============================================================================

CREATE TABLE orders (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE RESTRICT,
    table_id UUID REFERENCES restaurant_tables(id) ON DELETE SET NULL,
    order_number VARCHAR(50) UNIQUE NOT NULL,
    waiter_id UUID REFERENCES users(id) ON DELETE SET NULL,
    customer_id UUID,  -- Reference to customers (created later)
    order_type VARCHAR(20) NOT NULL CHECK (order_type IN ('dine-in', 'takeaway', 'delivery', 'online')),
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'preparing', 'ready', 'served', 'billed', 'paid', 'cancelled', 'voided')),
    subtotal DECIMAL(10, 2) DEFAULT 0.00,
    tax_amount DECIMAL(10, 2) DEFAULT 0.00,
    discount_amount DECIMAL(10, 2) DEFAULT 0.00,
    tip_amount DECIMAL(10, 2) DEFAULT 0.00,
    total_amount DECIMAL(10, 2) NOT NULL,
    guests_count INTEGER DEFAULT 1,
    special_instructions TEXT,
    seated_at TIMESTAMP,
    ordered_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    served_at TIMESTAMP,
    billed_at TIMESTAMP,
    paid_at TIMESTAMP,
    blockchain_hash VARCHAR(255) UNIQUE,  -- For transaction immutability
    previous_hash VARCHAR(255),  -- Link to previous transaction (blockchain)
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE order_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
    menu_item_id UUID REFERENCES menu_items(id) ON DELETE RESTRICT,
    quantity INTEGER NOT NULL DEFAULT 1,
    unit_price DECIMAL(10, 2) NOT NULL,
    subtotal DECIMAL(10, 2) NOT NULL,
    modifications JSONB DEFAULT '[]',  -- Array of modifier IDs and names
    special_instructions TEXT,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'preparing', 'ready', 'served', 'cancelled')),
    sent_to_kitchen_at TIMESTAMP,
    prepared_at TIMESTAMP,
    served_at TIMESTAMP,
    prepared_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE order_status_history (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
    from_status VARCHAR(20),
    to_status VARCHAR(20) NOT NULL,
    changed_by UUID REFERENCES users(id) ON DELETE SET NULL,
    reason TEXT,
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- PAYMENTS
-- ============================================================================

CREATE TABLE payments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID REFERENCES orders(id) ON DELETE RESTRICT,
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE RESTRICT,
    amount DECIMAL(10, 2) NOT NULL,
    currency VARCHAR(3) DEFAULT 'ZAR',
    method VARCHAR(50) NOT NULL CHECK (method IN ('cash', 'card', 'mobile-money', 'bank-transfer', 'crypto', 'voucher', 'account')),
    provider VARCHAR(100),  -- e.g., 'Visa', 'M-Pesa', 'Bitcoin'
    reference VARCHAR(255),
    transaction_id VARCHAR(255) UNIQUE,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'failed', 'refunded', 'cancelled')),
    processed_by UUID REFERENCES users(id) ON DELETE SET NULL,
    blockchain_hash VARCHAR(255) UNIQUE,
    previous_hash VARCHAR(255),
    metadata JSONB DEFAULT '{}',  -- Store provider-specific data
    processed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE payment_splits (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    payment_id UUID REFERENCES payments(id) ON DELETE CASCADE,
    customer_id UUID,  -- For bill splitting
    amount DECIMAL(10, 2) NOT NULL,
    method VARCHAR(50) NOT NULL,
    status VARCHAR(20) DEFAULT 'pending'
);

-- ============================================================================
-- INVENTORY & STOCK MANAGEMENT
-- ============================================================================

CREATE TABLE stock_categories (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    parent_category_id UUID REFERENCES stock_categories(id) ON DELETE SET NULL,
    description TEXT,
    is_active BOOLEAN DEFAULT TRUE
);

CREATE TABLE stock_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    category_id UUID REFERENCES stock_categories(id) ON DELETE SET NULL,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    sku VARCHAR(100),
    barcode VARCHAR(100),
    unit VARCHAR(20) NOT NULL,  -- 'kg', 'liters', 'pieces', etc.
    current_quantity DECIMAL(10, 3) DEFAULT 0.000,
    par_level DECIMAL(10, 3),  -- Minimum stock level
    reorder_point DECIMAL(10, 3),
    reorder_quantity DECIMAL(10, 3),
    unit_cost DECIMAL(10, 2),
    supplier_id UUID,  -- Reference to suppliers (created later)
    storage_location VARCHAR(100),
    expiry_date DATE,
    is_perishable BOOLEAN DEFAULT FALSE,
    shelf_life_days INTEGER,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE stock_movements (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    stock_item_id UUID REFERENCES stock_items(id) ON DELETE CASCADE,
    movement_type VARCHAR(20) NOT NULL CHECK (movement_type IN ('purchase', 'sale', 'waste', 'adjustment', 'transfer', 'return', 'production')),
    quantity DECIMAL(10, 3) NOT NULL,  -- Positive for in, negative for out
    unit_cost DECIMAL(10, 2),
    total_cost DECIMAL(10, 2),
    reference_type VARCHAR(50),  -- 'order', 'grv', 'stock-take', etc.
    reference_id UUID,
    reason TEXT,
    notes TEXT,
    performed_by UUID REFERENCES users(id) ON DELETE SET NULL,
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Make stock_movements a hypertable for time-series optimization
SELECT create_hypertable('stock_movements', 'timestamp', if_not_exists => TRUE);

CREATE TABLE stock_takes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    performed_by UUID REFERENCES users(id) ON DELETE SET NULL,
    start_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    end_time TIMESTAMP,
    status VARCHAR(20) DEFAULT 'in-progress' CHECK (status IN ('in-progress', 'completed', 'cancelled')),
    total_variance_value DECIMAL(10, 2),
    notes TEXT
);

CREATE TABLE stock_take_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    stock_take_id UUID REFERENCES stock_takes(id) ON DELETE CASCADE,
    stock_item_id UUID REFERENCES stock_items(id) ON DELETE CASCADE,
    system_quantity DECIMAL(10, 3) NOT NULL,
    counted_quantity DECIMAL(10, 3) NOT NULL,
    variance DECIMAL(10, 3) GENERATED ALWAYS AS (counted_quantity - system_quantity) STORED,
    unit_cost DECIMAL(10, 2),
    variance_value DECIMAL(10, 2) GENERATED ALWAYS AS ((counted_quantity - system_quantity) * unit_cost) STORED,
    notes TEXT,
    counted_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- SUPPLIERS & PURCHASING
-- ============================================================================

CREATE TABLE suppliers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    name VARCHAR(255) NOT NULL,
    contact_person VARCHAR(100),
    email VARCHAR(255),
    phone VARCHAR(20),
    address TEXT,
    city VARCHAR(100),
    country VARCHAR(100),
    tax_number VARCHAR(50),
    payment_terms VARCHAR(100),  -- e.g., '30 days', 'COD'
    account_number VARCHAR(100),
    rating INTEGER CHECK (rating BETWEEN 1 AND 5),
    is_preferred BOOLEAN DEFAULT FALSE,
    is_active BOOLEAN DEFAULT TRUE,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE purchase_orders (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    supplier_id UUID REFERENCES suppliers(id) ON DELETE RESTRICT,
    po_number VARCHAR(50) UNIQUE NOT NULL,
    order_date DATE DEFAULT CURRENT_DATE,
    expected_delivery_date DATE,
    status VARCHAR(20) DEFAULT 'draft' CHECK (status IN ('draft', 'sent', 'confirmed', 'partial', 'received', 'cancelled')),
    subtotal DECIMAL(10, 2) DEFAULT 0.00,
    tax_amount DECIMAL(10, 2) DEFAULT 0.00,
    total_amount DECIMAL(10, 2) NOT NULL,
    created_by UUID REFERENCES users(id) ON DELETE SET NULL,
    approved_by UUID REFERENCES users(id) ON DELETE SET NULL,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE purchase_order_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    purchase_order_id UUID REFERENCES purchase_orders(id) ON DELETE CASCADE,
    stock_item_id UUID REFERENCES stock_items(id) ON DELETE RESTRICT,
    quantity DECIMAL(10, 3) NOT NULL,
    unit VARCHAR(20) NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    total_price DECIMAL(10, 2) NOT NULL,
    received_quantity DECIMAL(10, 3) DEFAULT 0.000,
    notes TEXT
);

CREATE TABLE goods_received_vouchers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    purchase_order_id UUID REFERENCES purchase_orders(id) ON DELETE SET NULL,
    supplier_id UUID REFERENCES suppliers(id) ON DELETE RESTRICT,
    grv_number VARCHAR(50) UNIQUE NOT NULL,
    supplier_invoice_number VARCHAR(100),
    received_date DATE DEFAULT CURRENT_DATE,
    received_by UUID REFERENCES users(id) ON DELETE SET NULL,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'inspected', 'approved', 'disputed', 'returned')),
    total_amount DECIMAL(10, 2),
    discrepancy_notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE grv_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    grv_id UUID REFERENCES goods_received_vouchers(id) ON DELETE CASCADE,
    stock_item_id UUID REFERENCES stock_items(id) ON DELETE RESTRICT,
    ordered_quantity DECIMAL(10, 3),
    received_quantity DECIMAL(10, 3) NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    quality_rating INTEGER CHECK (quality_rating BETWEEN 1 AND 5),
    has_issue BOOLEAN DEFAULT FALSE,
    issue_description TEXT,
    expiry_date DATE,
    batch_number VARCHAR(100)
);

-- ============================================================================
-- CUSTOMER RELATIONSHIP MANAGEMENT
-- ============================================================================

CREATE TABLE customers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    email VARCHAR(255),
    phone VARCHAR(20) UNIQUE,
    whatsapp_number VARCHAR(20),
    date_of_birth DATE,
    gender VARCHAR(20),
    address TEXT,
    city VARCHAR(100),
    dietary_preferences TEXT[],
    allergies TEXT[],
    favorite_items UUID[],  -- Array of menu_item_id
    loyalty_points INTEGER DEFAULT 0,
    total_spent DECIMAL(10, 2) DEFAULT 0.00,
    visit_count INTEGER DEFAULT 0,
    last_visit_date DATE,
    customer_since DATE DEFAULT CURRENT_DATE,
    tier VARCHAR(20) DEFAULT 'bronze' CHECK (tier IN ('bronze', 'silver', 'gold', 'platinum')),
    notes TEXT,
    marketing_consent BOOLEAN DEFAULT FALSE,
    is_blocked BOOLEAN DEFAULT FALSE,
    face_encoding TEXT,  -- For VIP recognition
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE customer_visits (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID REFERENCES customers(id) ON DELETE CASCADE,
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    order_id UUID REFERENCES orders(id) ON DELETE SET NULL,
    visit_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    party_size INTEGER DEFAULT 1,
    table_id UUID REFERENCES restaurant_tables(id) ON DELETE SET NULL,
    duration_minutes INTEGER,
    satisfaction_score INTEGER CHECK (satisfaction_score BETWEEN 1 AND 5),
    ai_sentiment VARCHAR(20),  -- 'very-happy', 'happy', 'neutral', 'unhappy', 'angry'
    notes TEXT
);

CREATE TABLE customer_feedback (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID REFERENCES customers(id) ON DELETE CASCADE,
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    order_id UUID REFERENCES orders(id) ON DELETE SET NULL,
    rating INTEGER CHECK (rating BETWEEN 1 AND 5),
    food_rating INTEGER CHECK (food_rating BETWEEN 1 AND 5),
    service_rating INTEGER CHECK (service_rating BETWEEN 1 AND 5),
    ambiance_rating INTEGER CHECK (ambiance_rating BETWEEN 1 AND 5),
    comment TEXT,
    is_public BOOLEAN DEFAULT TRUE,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'published', 'hidden', 'flagged')),
    responded_by UUID REFERENCES users(id) ON DELETE SET NULL,
    response TEXT,
    response_date TIMESTAMP,
    submitted_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE loyalty_transactions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID REFERENCES customers(id) ON DELETE CASCADE,
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    transaction_type VARCHAR(20) NOT NULL CHECK (transaction_type IN ('earned', 'redeemed', 'expired', 'adjusted', 'bonus')),
    points INTEGER NOT NULL,
    balance_after INTEGER NOT NULL,
    reference_type VARCHAR(50),  -- 'order', 'birthday', 'referral', etc.
    reference_id UUID,
    description TEXT,
    expires_at DATE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- RESERVATIONS
-- ============================================================================

CREATE TABLE reservations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    customer_id UUID REFERENCES customers(id) ON DELETE SET NULL,
    guest_name VARCHAR(100) NOT NULL,
    guest_phone VARCHAR(20) NOT NULL,
    guest_email VARCHAR(255),
    party_size INTEGER NOT NULL,
    reservation_date DATE NOT NULL,
    reservation_time TIME NOT NULL,
    duration_minutes INTEGER DEFAULT 120,
    table_id UUID REFERENCES restaurant_tables(id) ON DELETE SET NULL,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'seated', 'completed', 'no-show', 'cancelled')),
    special_requests TEXT,
    occasion VARCHAR(50),  -- 'birthday', 'anniversary', 'business', etc.
    confirmation_sent BOOLEAN DEFAULT FALSE,
    reminder_sent BOOLEAN DEFAULT FALSE,
    created_by VARCHAR(50) DEFAULT 'customer',  -- 'customer', 'staff', 'whatsapp-bot', 'phone'
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- STAFF PERFORMANCE & SCHEDULING
-- ============================================================================

CREATE TABLE staff_shifts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    shift_date DATE NOT NULL,
    scheduled_start TIME NOT NULL,
    scheduled_end TIME NOT NULL,
    actual_start TIMESTAMP,
    actual_end TIMESTAMP,
    clock_in_gps GEOGRAPHY(POINT, 4326),
    clock_out_gps GEOGRAPHY(POINT, 4326),
    status VARCHAR(20) DEFAULT 'scheduled' CHECK (status IN ('scheduled', 'confirmed', 'in-progress', 'completed', 'no-show', 'cancelled')),
    break_minutes INTEGER DEFAULT 0,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE staff_performance_metrics (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    date DATE NOT NULL,
    shift_id UUID REFERENCES staff_shifts(id) ON DELETE CASCADE,
    
    -- Sales metrics
    orders_taken INTEGER DEFAULT 0,
    total_sales DECIMAL(10, 2) DEFAULT 0.00,
    average_order_value DECIMAL(10, 2) DEFAULT 0.00,
    upsell_amount DECIMAL(10, 2) DEFAULT 0.00,
    
    -- Service metrics
    customer_satisfaction_score DECIMAL(3, 2),
    complaints_count INTEGER DEFAULT 0,
    compliments_count INTEGER DEFAULT 0,
    table_turnover_rate DECIMAL(5, 2),
    
    -- Financial metrics
    tips_earned DECIMAL(10, 2) DEFAULT 0.00,
    voids_count INTEGER DEFAULT 0,
    voids_amount DECIMAL(10, 2) DEFAULT 0.00,
    discounts_given DECIMAL(10, 2) DEFAULT 0.00,
    
    -- Efficiency metrics
    average_service_time INTEGER,  -- In minutes
    tables_served INTEGER DEFAULT 0,
    items_per_hour DECIMAL(5, 2),
    
    -- Trust score components
    transaction_accuracy_score INTEGER CHECK (transaction_accuracy_score BETWEEN 0 AND 100),
    punctuality_score INTEGER CHECK (punctuality_score BETWEEN 0 AND 100),
    policy_compliance_score INTEGER CHECK (policy_compliance_score BETWEEN 0 AND 100),
    
    -- Overall
    daily_trust_score INTEGER CHECK (daily_trust_score BETWEEN 0 AND 100),
    
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(user_id, date, shift_id)
);

CREATE TABLE staff_tips (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    order_id UUID REFERENCES orders(id) ON DELETE SET NULL,
    amount DECIMAL(10, 2) NOT NULL,
    payment_method VARCHAR(50),
    is_pooled BOOLEAN DEFAULT FALSE,  -- For tip sharing
    distribution_percentage DECIMAL(5, 2) DEFAULT 100.00,
    received_amount DECIMAL(10, 2),
    date DATE DEFAULT CURRENT_DATE,
    paid_out BOOLEAN DEFAULT FALSE,
    paid_out_at TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- IOT SENSORS & MONITORING
-- ============================================================================

CREATE TABLE iot_devices (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    device_type VARCHAR(50) NOT NULL CHECK (device_type IN ('weight-sensor', 'temperature-sensor', 'door-sensor', 'camera', 'motion-sensor', 'humidity-sensor', 'smoke-detector')),
    device_id VARCHAR(100) UNIQUE NOT NULL,
    location VARCHAR(100) NOT NULL,
    stock_item_id UUID REFERENCES stock_items(id) ON DELETE SET NULL,  -- For weight sensors
    calibration_value DECIMAL(10, 3),
    last_reading JSONB,
    last_reading_at TIMESTAMP,
    battery_level INTEGER,
    is_online BOOLEAN DEFAULT TRUE,
    is_active BOOLEAN DEFAULT TRUE,
    installed_at DATE DEFAULT CURRENT_DATE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE sensor_readings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    device_id UUID REFERENCES iot_devices(id) ON DELETE CASCADE,
    reading_type VARCHAR(50) NOT NULL,
    value DECIMAL(10, 3) NOT NULL,
    unit VARCHAR(20),
    threshold_min DECIMAL(10, 3),
    threshold_max DECIMAL(10, 3),
    is_within_threshold BOOLEAN,
    metadata JSONB DEFAULT '{}',
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Make sensor_readings a hypertable
SELECT create_hypertable('sensor_readings', 'timestamp', if_not_exists => TRUE);

-- ============================================================================
-- AI & VIDEO ANALYTICS
-- ============================================================================

CREATE TABLE cameras (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    location VARCHAR(100) NOT NULL,
    ip_address INET,
    rtsp_url TEXT,
    view_type VARCHAR(50) CHECK (view_type IN ('dining-area', 'kitchen', 'cash-register', 'entrance', 'storage', 'parking')),
    ai_enabled BOOLEAN DEFAULT TRUE,
    recording_enabled BOOLEAN DEFAULT TRUE,
    is_online BOOLEAN DEFAULT TRUE,
    last_ping TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE ai_alerts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    alert_type VARCHAR(50) NOT NULL CHECK (alert_type IN (
        'theft-detected', 'unusual-void', 'cash-shortage', 'stock-variance',
        'customer-waiting', 'staff-idle', 'kitchen-delay', 'hygiene-violation',
        'unauthorized-access', 'temperature-alert', 'portion-mismatch',
        'customer-unhappy', 'fight-detected', 'fire-detected'
    )),
    severity VARCHAR(20) NOT NULL CHECK (severity IN ('info', 'warning', 'critical', 'emergency')),
    title VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    camera_id UUID REFERENCES cameras(id) ON DELETE SET NULL,
    video_clip_url TEXT,
    screenshot_url TEXT,
    related_entity_type VARCHAR(50),  -- 'order', 'user', 'stock_item', etc.
    related_entity_id UUID,
    ai_confidence DECIMAL(5, 2),  -- Percentage
    status VARCHAR(20) DEFAULT 'active' CHECK (status IN ('active', 'acknowledged', 'investigating', 'resolved', 'false-positive')),
    acknowledged_by UUID REFERENCES users(id) ON DELETE SET NULL,
    acknowledged_at TIMESTAMP,
    resolved_by UUID REFERENCES users(id) ON DELETE SET NULL,
    resolved_at TIMESTAMP,
    resolution_notes TEXT,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE customer_sentiment_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    camera_id UUID REFERENCES cameras(id) ON DELETE SET NULL,
    customer_id UUID REFERENCES customers(id) ON DELETE SET NULL,
    table_id UUID REFERENCES restaurant_tables(id) ON DELETE SET NULL,
    sentiment VARCHAR(20) NOT NULL CHECK (sentiment IN ('very-happy', 'happy', 'neutral', 'unhappy', 'angry')),
    confidence DECIMAL(5, 2),
    face_encoding TEXT,
    snapshot_url TEXT,
    detected_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- BLOCKCHAIN LEDGER (Immutable Transaction Log)
-- ============================================================================

CREATE TABLE blockchain_ledger (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    block_number BIGSERIAL UNIQUE,
    transaction_type VARCHAR(50) NOT NULL CHECK (transaction_type IN ('order', 'payment', 'void', 'refund', 'discount', 'stock-movement', 'login', 'logout')),
    transaction_id UUID NOT NULL,
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE RESTRICT,
    user_id UUID REFERENCES users(id) ON DELETE RESTRICT,
    data_hash VARCHAR(255) NOT NULL,  -- SHA256 hash of transaction data
    previous_hash VARCHAR(255),
    merkle_root VARCHAR(255),
    nonce BIGINT,
    difficulty INTEGER DEFAULT 1,
    is_verified BOOLEAN DEFAULT TRUE,
    verification_timestamp TIMESTAMP,
    metadata JSONB NOT NULL,  -- Full transaction details
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- DISCOUNTS & PROMOTIONS
-- ============================================================================

CREATE TABLE discounts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    code VARCHAR(50) UNIQUE,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    discount_type VARCHAR(20) NOT NULL CHECK (discount_type IN ('percentage', 'fixed-amount', 'buy-x-get-y', 'free-item')),
    value DECIMAL(10, 2) NOT NULL,
    min_order_amount DECIMAL(10, 2),
    max_discount_amount DECIMAL(10, 2),
    applicable_items UUID[],  -- Array of menu_item_id
    applicable_categories UUID[],  -- Array of category_id
    valid_from TIMESTAMP NOT NULL,
    valid_until TIMESTAMP NOT NULL,
    usage_limit INTEGER,
    usage_count INTEGER DEFAULT 0,
    applicable_days INTEGER[],  -- [0,1,2,3,4,5,6] for Sun-Sat
    applicable_hours VARCHAR(20),  -- e.g., '17:00-21:00'
    is_active BOOLEAN DEFAULT TRUE,
    created_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE discount_usages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    discount_id UUID REFERENCES discounts(id) ON DELETE CASCADE,
    order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
    customer_id UUID REFERENCES customers(id) ON DELETE SET NULL,
    discount_amount DECIMAL(10, 2) NOT NULL,
    used_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- VOIDS & EXCEPTIONS
-- ============================================================================

CREATE TABLE void_transactions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    order_id UUID REFERENCES orders(id) ON DELETE SET NULL,
    order_item_id UUID REFERENCES order_items(id) ON DELETE SET NULL,
    voided_by UUID REFERENCES users(id) ON DELETE SET NULL,
    authorized_by UUID REFERENCES users(id) ON DELETE SET NULL,
    reason VARCHAR(100) NOT NULL,
    detailed_explanation TEXT,
    amount DECIMAL(10, 2) NOT NULL,
    requires_authorization BOOLEAN DEFAULT TRUE,
    is_authorized BOOLEAN DEFAULT FALSE,
    authorization_code VARCHAR(50),
    video_evidence_url TEXT,  -- Automatic recording during void
    ai_anomaly_score DECIMAL(5, 2),  -- 0-100, higher = more suspicious
    voided_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE price_overrides (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
    order_item_id UUID REFERENCES order_items(id) ON DELETE CASCADE,
    original_price DECIMAL(10, 2) NOT NULL,
    override_price DECIMAL(10, 2) NOT NULL,
    reason VARCHAR(100) NOT NULL,
    authorized_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- REPORTS & ANALYTICS (Materialized Views for Performance)
-- ============================================================================

CREATE MATERIALIZED VIEW daily_sales_summary AS
SELECT 
    restaurant_id,
    DATE(created_at) as date,
    COUNT(*) as total_orders,
    SUM(total_amount) as total_revenue,
    AVG(total_amount) as average_order_value,
    SUM(tip_amount) as total_tips,
    SUM(discount_amount) as total_discounts,
    COUNT(DISTINCT customer_id) as unique_customers,
    COUNT(CASE WHEN order_type = 'dine-in' THEN 1 END) as dine_in_orders,
    COUNT(CASE WHEN order_type = 'takeaway' THEN 1 END) as takeaway_orders,
    COUNT(CASE WHEN order_type = 'delivery' THEN 1 END) as delivery_orders,
    COUNT(CASE WHEN status = 'voided' THEN 1 END) as voided_orders
FROM orders
WHERE status IN ('paid', 'voided')
GROUP BY restaurant_id, DATE(created_at);

CREATE MATERIALIZED VIEW top_selling_items AS
SELECT 
    mi.restaurant_id,
    mi.id as menu_item_id,
    mi.name as item_name,
    COUNT(oi.id) as times_ordered,
    SUM(oi.quantity) as total_quantity,
    SUM(oi.subtotal) as total_revenue,
    AVG(oi.unit_price) as average_price
FROM menu_items mi
JOIN order_items oi ON mi.id = oi.menu_item_id
JOIN orders o ON oi.order_id = o.id
WHERE o.status = 'paid' AND o.created_at >= CURRENT_DATE - INTERVAL '30 days'
GROUP BY mi.restaurant_id, mi.id, mi.name;

CREATE MATERIALIZED VIEW staff_performance_summary AS
SELECT 
    u.id as user_id,
    u.first_name || ' ' || u.last_name as staff_name,
    rs.restaurant_id,
    AVG(spm.daily_trust_score) as average_trust_score,
    SUM(spm.total_sales) as total_sales,
    SUM(spm.tips_earned) as total_tips,
    AVG(spm.customer_satisfaction_score) as avg_satisfaction,
    SUM(spm.orders_taken) as total_orders,
    SUM(spm.complaints_count) as total_complaints,
    COUNT(ss.id) as shifts_worked
FROM users u
JOIN restaurant_staff rs ON u.id = rs.user_id
LEFT JOIN staff_performance_metrics spm ON u.id = spm.user_id
LEFT JOIN staff_shifts ss ON u.id = ss.user_id AND ss.status = 'completed'
WHERE spm.date >= CURRENT_DATE - INTERVAL '30 days'
GROUP BY u.id, u.first_name, u.last_name, rs.restaurant_id;

-- ============================================================================
-- INDEXES FOR PERFORMANCE OPTIMIZATION
-- ============================================================================

-- Users & Authentication
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_phone ON users(phone);
CREATE INDEX idx_users_role ON users(role);
CREATE INDEX idx_users_trust_score ON users(trust_score);
CREATE INDEX idx_user_sessions_user_id ON user_sessions(user_id);
CREATE INDEX idx_user_sessions_active ON user_sessions(is_active, login_time);

-- Restaurants
CREATE INDEX idx_restaurants_owner ON restaurants(owner_id);
CREATE INDEX idx_restaurant_staff_restaurant ON restaurant_staff(restaurant_id);
CREATE INDEX idx_restaurant_staff_user ON restaurant_staff(user_id);

-- Orders
CREATE INDEX idx_orders_restaurant ON orders(restaurant_id);
CREATE INDEX idx_orders_waiter ON orders(waiter_id);
CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_orders_created_at ON orders(created_at DESC);
CREATE INDEX idx_orders_number ON orders(order_number);
CREATE INDEX idx_order_items_order ON order_items(order_id);
CREATE INDEX idx_order_items_menu_item ON order_items(menu_item_id);

-- Payments
CREATE INDEX idx_payments_order ON payments(order_id);
CREATE INDEX idx_payments_restaurant ON payments(restaurant_id);
CREATE INDEX idx_payments_status ON payments(status);
CREATE INDEX idx_payments_method ON payments(method);
CREATE INDEX idx_payments_processed_at ON payments(processed_at DESC);

-- Stock
CREATE INDEX idx_stock_items_restaurant ON stock_items(restaurant_id);
CREATE INDEX idx_stock_items_category ON stock_items(category_id);
CREATE INDEX idx_stock_items_low_stock ON stock_items(restaurant_id, current_quantity, par_level) WHERE current_quantity <= par_level;
CREATE INDEX idx_stock_movements_item ON stock_movements(stock_item_id);
CREATE INDEX idx_stock_movements_restaurant ON stock_movements(restaurant_id);
CREATE INDEX idx_stock_movements_timestamp ON stock_movements(timestamp DESC);

-- Customers
CREATE INDEX idx_customers_phone ON customers(phone);
CREATE INDEX idx_customers_email ON customers(email);
CREATE INDEX idx_customers_loyalty ON customers(loyalty_points DESC);
CREATE INDEX idx_customer_visits_customer ON customer_visits(customer_id);
CREATE INDEX idx_customer_visits_restaurant ON customer_visits(restaurant_id);

-- AI & Alerts
CREATE INDEX idx_ai_alerts_restaurant ON ai_alerts(restaurant_id);
CREATE INDEX idx_ai_alerts_severity ON ai_alerts(severity, status);
CREATE INDEX idx_ai_alerts_created ON ai_alerts(created_at DESC);
CREATE INDEX idx_sensor_readings_device ON sensor_readings(device_id);

-- Staff
CREATE INDEX idx_staff_shifts_user ON staff_shifts(user_id);
CREATE INDEX idx_staff_shifts_date ON staff_shifts(shift_date);
CREATE INDEX idx_staff_performance_user ON staff_performance_metrics(user_id);
CREATE INDEX idx_staff_performance_date ON staff_performance_metrics(date DESC);

-- Blockchain
CREATE INDEX idx_blockchain_transaction ON blockchain_ledger(transaction_id);
CREATE INDEX idx_blockchain_block_number ON blockchain_ledger(block_number);
CREATE INDEX idx_blockchain_restaurant ON blockchain_ledger(restaurant_id);

-- GiST index for GPS searches
CREATE INDEX idx_restaurants_location ON restaurants USING GIST(gps_location);
CREATE INDEX idx_user_sessions_location ON user_sessions USING GIST(gps_location);

-- Text search indexes
CREATE INDEX idx_menu_items_search ON menu_items USING gin(to_tsvector('english', name || ' ' || COALESCE(description, '')));
CREATE INDEX idx_customers_search ON customers USING gin(to_tsvector('english', first_name || ' ' || COALESCE(last_name, '')));

-- ============================================================================
-- TRIGGERS FOR AUTOMATIC UPDATES
-- ============================================================================

-- Update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_users_updated_at BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_restaurants_updated_at BEFORE UPDATE ON restaurants
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_orders_updated_at BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_menu_items_updated_at BEFORE UPDATE ON menu_items
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_stock_items_updated_at BEFORE UPDATE ON stock_items
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_customers_updated_at BEFORE UPDATE ON customers
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Auto-update stock quantity on movements
CREATE OR REPLACE FUNCTION update_stock_quantity()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE stock_items 
    SET current_quantity = current_quantity + NEW.quantity,
        updated_at = CURRENT_TIMESTAMP
    WHERE id = NEW.stock_item_id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_stock_quantity AFTER INSERT ON stock_movements
    FOR EACH ROW EXECUTE FUNCTION update_stock_quantity();

-- Auto-update order totals
CREATE OR REPLACE FUNCTION update_order_totals()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE orders 
    SET subtotal = (SELECT COALESCE(SUM(subtotal), 0) FROM order_items WHERE order_id = NEW.order_id),
        total_amount = (SELECT COALESCE(SUM(subtotal), 0) FROM order_items WHERE order_id = NEW.order_id) + COALESCE(NEW.tax_amount, 0) - COALESCE(NEW.discount_amount, 0) + COALESCE(NEW.tip_amount, 0),
        updated_at = CURRENT_TIMESTAMP
    WHERE id = NEW.order_id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_order_totals AFTER INSERT OR UPDATE ON order_items
    FOR EACH ROW EXECUTE FUNCTION update_order_totals();

-- Auto-generate blockchain hash
CREATE OR REPLACE FUNCTION generate_blockchain_hash()
RETURNS TRIGGER AS $$
DECLARE
    hash_input TEXT;
BEGIN
    hash_input := NEW.block_number::TEXT || NEW.transaction_id::TEXT || NEW.metadata::TEXT || COALESCE(NEW.previous_hash, '');
    NEW.data_hash := encode(digest(hash_input, 'sha256'), 'hex');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_generate_blockchain_hash BEFORE INSERT ON blockchain_ledger
    FOR EACH ROW EXECUTE FUNCTION generate_blockchain_hash();

-- ============================================================================
-- VIEWS FOR COMMON QUERIES
-- ============================================================================

-- Active orders with details
CREATE OR REPLACE VIEW active_orders_view AS
SELECT 
    o.id,
    o.order_number,
    o.restaurant_id,
    r.name as restaurant_name,
    o.table_id,
    rt.table_number,
    o.waiter_id,
    u.first_name || ' ' || u.last_name as waiter_name,
    o.order_type,
    o.status,
    o.total_amount,
    o.guests_count,
    o.ordered_at,
    EXTRACT(EPOCH FROM (CURRENT_TIMESTAMP - o.ordered_at))/60 as minutes_elapsed,
    json_agg(json_build_object(
        'item_name', mi.name,
        'quantity', oi.quantity,
        'status', oi.status,
        'modifications', oi.modifications
    )) as items
FROM orders o
JOIN restaurants r ON o.restaurant_id = r.id
LEFT JOIN restaurant_tables rt ON o.table_id = rt.id
LEFT JOIN users u ON o.waiter_id = u.id
LEFT JOIN order_items oi ON o.id = oi.order_id
LEFT JOIN menu_items mi ON oi.menu_item_id = mi.id
WHERE o.status IN ('pending', 'confirmed', 'preparing', 'ready', 'served')
GROUP BY o.id, r.name, rt.table_number, u.first_name, u.last_name;

-- Low stock alert view
CREATE OR REPLACE VIEW low_stock_view AS
SELECT 
    si.id,
    si.restaurant_id,
    r.name as restaurant_name,
    si.name as item_name,
    si.current_quantity,
    si.par_level,
    si.unit,
    si.par_level - si.current_quantity as shortage,
    s.name as supplier_name,
    s.phone as supplier_phone
FROM stock_items si
JOIN restaurants r ON si.restaurant_id = r.id
LEFT JOIN suppliers s ON si.supplier_id = s.id
WHERE si.current_quantity <= si.par_level AND si.is_active = TRUE;

-- Staff performance view
CREATE OR REPLACE VIEW staff_today_view AS
SELECT 
    u.id,
    u.first_name || ' ' || u.last_name as name,
    rs.restaurant_id,
    ss.shift_date,
    ss.actual_start,
    ss.actual_end,
    spm.orders_taken,
    spm.total_sales,
    spm.tips_earned,
    spm.daily_trust_score,
    spm.customer_satisfaction_score
FROM users u
JOIN restaurant_staff rs ON u.id = rs.user_id
LEFT JOIN staff_shifts ss ON u.id = ss.user_id AND ss.shift_date = CURRENT_DATE
LEFT JOIN staff_performance_metrics spm ON u.id = spm.user_id AND spm.date = CURRENT_DATE
WHERE rs.is_active = TRUE;

-- ============================================================================
-- SAMPLE DATA INSERTION FUNCTIONS
-- ============================================================================

-- Function to create demo restaurant
CREATE OR REPLACE FUNCTION create_demo_restaurant(owner_email TEXT, restaurant_name TEXT)
RETURNS UUID AS $$
DECLARE
    owner_uuid UUID;
    restaurant_uuid UUID;
BEGIN
    -- Create owner user
    INSERT INTO users (email, password_hash, role, first_name, last_name, phone)
    VALUES (owner_email, '$2b$10$dummyhash', 'owner', 'Demo', 'Owner', '+27123456789')
    RETURNING id INTO owner_uuid;
    
    -- Create restaurant
    INSERT INTO restaurants (owner_id, name, address, city, country, phone, email)
    VALUES (owner_uuid, restaurant_name, '123 Main Street', 'Johannesburg', 'South Africa', '+27111234567', owner_email)
    RETURNING id INTO restaurant_uuid;
    
    -- Create sample tables
    INSERT INTO restaurant_tables (restaurant_id, table_number, capacity, section)
    VALUES 
        (restaurant_uuid, 'T1', 2, 'indoor'),
        (restaurant_uuid, 'T2', 4, 'indoor'),
        (restaurant_uuid, 'T3', 4, 'indoor'),
        (restaurant_uuid, 'T4', 6, 'indoor'),
        (restaurant_uuid, 'P1', 4, 'patio'),
        (restaurant_uuid, 'P2', 6, 'patio');
    
    RETURN restaurant_uuid;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- SECURITY POLICIES (Row-Level Security)
-- ============================================================================

-- Enable RLS on sensitive tables
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE blockchain_ledger ENABLE ROW LEVEL SECURITY;

-- Policy: Users can only see their own data
CREATE POLICY users_own_data ON users
    FOR ALL
    USING (id = current_setting('app.current_user_id')::UUID);

-- Policy: Owners see all data for their restaurants
CREATE POLICY restaurants_owner_access ON restaurants
    FOR ALL
    USING (owner_id = current_setting('app.current_user_id')::UUID);

-- ============================================================================
-- END OF SCHEMA
-- ============================================================================

-- Refresh materialized views (run daily via cron job)
-- REFRESH MATERIALIZED VIEW CONCURRENTLY daily_sales_summary;
-- REFRESH MATERIALIZED VIEW CONCURRENTLY top_selling_items;
-- REFRESH MATERIALIZED VIEW CONCURRENTLY staff_performance_summary;
