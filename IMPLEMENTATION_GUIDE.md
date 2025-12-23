# 🚀 AFRORESTA - Implementation & Deployment Guide
## Smart Restaurant Manager

### Complete Step-by-Step Setup for African Restaurants

---

## 📋 TABLE OF CONTENTS

1. [Pre-Implementation Checklist](#pre-implementation)
2. [Hardware Requirements](#hardware)
3. [Software Installation](#software)
4. [Database Setup](#database)
5. [Backend Deployment](#backend)
6. [Frontend Deployment](#frontend)
7. [Mobile App Setup](#mobile)
8. [IoT Device Configuration](#iot)
9. [AI Services Setup](#ai)
10. [Payment Integration](#payment)
11. [Testing & Quality Assurance](#testing)
12. [Go-Live Checklist](#go-live)
13. [Post-Launch Support](#support)
14. [Troubleshooting](#troubleshooting)

---

## 🎯 PRE-IMPLEMENTATION CHECKLIST {#pre-implementation}

### Business Requirements

- [ ] Restaurant license & registration documents
- [ ] VAT/Tax registration number
- [ ] Bank account details for payment processing
- [ ] Current POS system data export (if migrating)
- [ ] Current menu with prices & descriptions
- [ ] Staff list with roles & contact details
- [ ] Supplier list with contact information

### Technical Requirements

- [ ] Stable internet connection (minimum 10 Mbps)
- [ ] 4G/5G backup connection
- [ ] Power backup (UPS or generator)
- [ ] Router with WiFi capability
- [ ] Ethernet cables (Cat6 recommended)

### Timeline Planning

```
Week 1: Planning & Hardware Procurement
Week 2: Installation & Data Migration
Week 3: Staff Training & Testing
Week 4: Soft Launch (Parallel Run)
Week 5: Full Launch & Optimization
```

---

## 🖥️ HARDWARE REQUIREMENTS {#hardware}

### Minimum Setup (Budget: ~R35,000)

#### POS Terminal

- **Device**: Samsung Galaxy Tab A8 or similar (R3,500)
- **Mount**: Tablet stand with lock (R500)
- **Cash Drawer**: Star Micronics mPOP (R6,000)
- **Receipt Printer**: Built into mPOP
- **Barcode Scanner**: USB wired scanner (R800)

#### Kitchen Display

- **Device**: 10" Android tablet (R2,500)
- **Mount**: Wall mount with weatherproof case (R600)

#### Cameras

- **2x IP Cameras**: Hikvision DS-2CD1043G0 (R2,000 each)
- **Network Video Recorder**: 4-channel NVR (R3,500)
- **Camera cables**: Cat6 with POE (R500)

#### Networking

- **Router**: Huawei B535 4G+ with WiFi (R2,500)
- **Network Switch**: 8-port POE switch (R1,800)
- **Cables**: Cat6 ethernet (R300)

#### Backup Power

- **UPS**: 1500VA online UPS (R4,000)

**Total Minimum Setup: R34,000**

---

### Recommended Setup (Budget: ~R75,000)

Add to minimum setup:

- **2x Additional POS Terminals** (R7,000)
- **2x Additional Cameras** (R4,000)
- **Kitchen Printer**: Star TSP650 (R4,500)
- **5x IoT Sensors**: Weight + temperature (R7,500)
- **Biometric Clock-in**: Fingerprint reader (R3,000)
- **Upgraded UPS**: 3000VA (additional R4,000)

**Total Recommended Setup: R75,000**

---

## 💾 SOFTWARE INSTALLATION {#software}

### 1. Server Setup (Ubuntu 22.04 LTS)

```bash
# Update system
sudo apt update && sudo apt upgrade -y

# Install Node.js 20.x
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs

# Install PostgreSQL 15
sudo sh -c 'echo "deb http://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" > /etc/apt/sources.list.d/pgdg.list'
wget --quiet -O - https://www.postgresql.org/media/keys/ACCC4CF8.asc | sudo apt-key add -
sudo apt update
sudo apt install -y postgresql-15 postgresql-contrib-15

# Install Redis
sudo apt install -y redis-server

# Install PM2 (Process Manager)
sudo npm install -g pm2

# Install Nginx (Reverse Proxy)
sudo apt install -y nginx

# Install Certbot (SSL Certificates)
sudo apt install -y certbot python3-certbot-nginx
```

---

## 🗄️ DATABASE SETUP {#database}

### 1. Create Database

```bash
# Switch to postgres user
sudo -u postgres psql

# Create database and user
CREATE DATABASE ubuntu_resto_db;
CREATE USER ubuntu_resto WITH ENCRYPTED PASSWORD 'your_secure_password';
GRANT ALL PRIVILEGES ON DATABASE ubuntu_resto_db TO ubuntu_resto;

# Enable extensions
\c ubuntu_resto_db
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "postgis";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

# Install TimescaleDB (for time-series data)
sudo add-apt-repository ppa:timescale/timescaledb-ppa
sudo apt update
sudo apt install timescaledb-postgresql-15
sudo timescaledb-tune --quiet --yes

# Restart PostgreSQL
sudo systemctl restart postgresql
```

### 2. Import Schema

```bash
# From your project directory
psql -U ubuntu_resto -d ubuntu_resto_db -f DATABASE_SCHEMA.sql
```

### 3. Create Demo Data (Optional)

```sql
-- Create demo restaurant
SELECT create_demo_restaurant('owner@restaurant.com', 'The Ubuntu Kitchen');

-- Verify creation
SELECT * FROM restaurants;
SELECT * FROM users WHERE role = 'owner';
```

---

## 🔧 BACKEND DEPLOYMENT {#backend}

### 1. Clone & Setup

```bash
# Navigate to project directory
cd /var/www
sudo git clone <your-repo-url> afroresta
cd afroresta/afroresta-backend

# Install dependencies
npm install

# Setup environment
cp .env.example .env
nano .env  # Edit with your configuration
```

### 2. Environment Configuration (.env)

```env
NODE_ENV=production
PORT=3000
API_PREFIX=api/v1

# Database
DB_HOST=localhost
DB_PORT=5432
DB_USERNAME=ubuntu_resto
DB_PASSWORD=your_secure_password
DB_DATABASE=ubuntu_resto_db

# Generate secure JWT secret
JWT_SECRET=<generate with: openssl rand -base64 64>
JWT_EXPIRES_IN=7d

# Payment (get from providers)
STRIPE_SECRET_KEY=sk_live_...
YOCO_SECRET_KEY=sk_live_...

# AI Services
OPENAI_API_KEY=sk-...

# Twilio (SMS/WhatsApp)
TWILIO_ACCOUNT_SID=AC...
TWILIO_AUTH_TOKEN=...
TWILIO_PHONE_NUMBER=+27...
```

### 3. Build & Start

```bash
# Build TypeScript
npm run build

# Start with PM2
pm2 start dist/main.js --name afroresta-api
pm2 save
pm2 startup
```

### 4. Nginx Configuration

```nginx
# /etc/nginx/sites-available/afroresta
server {
    listen 80;
    server_name api.afroresta.com;

    location / {
        proxy_pass http://localhost:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_cache_bypass $http_upgrade;
    }

    # WebSocket support
    location /socket.io/ {
        proxy_pass http://localhost:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
```

```bash
# Enable site
sudo ln -s /etc/nginx/sites-available/afroresta /etc/nginx/sites-enabled/
sudo nginx -t
sudo systemctl reload nginx

# Setup SSL
sudo certbot --nginx -d api.afroresta.com
```

---

## 🌐 FRONTEND DEPLOYMENT {#frontend}

### 1. Setup Next.js App

```bash
cd /var/www/afroresta/afroresta-frontend

# Install dependencies
npm install

# Configure environment
cp .env.example .env.local
nano .env.local
```

```env
NEXT_PUBLIC_API_URL=https://api.afroresta.com
NEXT_PUBLIC_WS_URL=wss://api.afroresta.com
```

### 2. Build & Deploy

```bash
# Build for production
npm run build

# Start with PM2
pm2 start npm --name afroresta-web -- start
pm2 save
```

### 3. Nginx Configuration

```nginx
# /etc/nginx/sites-available/afroresta-web
server {
    listen 80;
    server_name dashboard.afroresta.com;

    location / {
        proxy_pass http://localhost:3001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_cache_bypass $http_upgrade;
    }
}
```

---

## 📱 MOBILE APP SETUP {#mobile}

### Owner & Staff Apps (React Native)

#### Development Setup

```bash
# Install React Native CLI
npm install -g react-native-cli

# Navigate to mobile project
cd /var/www/afroresta/afroresta-mobile

# Install dependencies
npm install

# iOS (macOS only)
cd ios && pod install && cd ..

# Android
# Open Android Studio and sync project
```

#### Build for Production

**Android APK:**
```bash
cd android
./gradlew assembleRelease
# APK output: android/app/build/outputs/apk/release/app-release.apk
```

**iOS IPA:**
```bash
# Open Xcode
cd ios
open AfroResta.xcworkspace

# Archive and upload to App Store Connect
# Product > Archive > Distribute App
```

---

## 🌡️ IoT DEVICE CONFIGURATION {#iot}

### Weight Sensors

```javascript
// Arduino code for weight sensor
#include "HX711.h"

HX711 scale;

void setup() {
  Serial.begin(9600);
  scale.begin(LOADCELL_DOUT_PIN, LOADCELL_SCK_PIN);
  scale.set_scale(calibration_factor);
  scale.tare();
}

void loop() {
  float weight = scale.get_units(10);
  
  // Send to AfroResta API via MQTT
  String payload = "{\"device_id\":\"SENSOR_001\",\"weight\":" + String(weight) + "}";
  publishMQTT("afroresta/sensors/weight", payload);
  
  delay(5000); // Check every 5 seconds
}
```

### Temperature Sensors

```javascript
// ESP32 code for temperature monitoring
#include <OneWire.h>
#include <DallasTemperature.h>
#include <WiFi.h>
#include <PubSubClient.h>

OneWire oneWire(SENSOR_PIN);
DallasTemperature sensors(&oneWire);

void loop() {
  sensors.requestTemperatures();
  float temp = sensors.getTempCByIndex(0);
  
  if (temp < 2 || temp > 8) {
    // Fridge temperature violation!
    String alert = "{\"device_id\":\"TEMP_001\",\"temp\":" + String(temp) + ",\"alert\":true}";
    publishMQTT("afroresta/sensors/temperature/alert", alert);
  }
  
  delay(60000); // Check every minute
}
```

---

## 🤖 AI SERVICES SETUP {#ai}

### Video Analytics Server

```bash
# Install Python dependencies
cd /var/www/afroresta/afroresta-ai
pip3 install -r requirements.txt

# Install OpenCV and face recognition
pip3 install opencv-python face-recognition tensorflow

# Start video analytics service
pm2 start python3 --name afroresta-ai -- video_analytics.py
```

### Face Recognition Setup

```python
# train_faces.py - Train staff/VIP customer faces
import face_recognition
import pickle

# Load staff images
known_faces = []
known_names = []

for image_path in staff_images:
    image = face_recognition.load_image_file(image_path)
    encoding = face_recognition.face_encodings(image)[0]
    known_faces.append(encoding)
    known_names.append(staff_name)

# Save encodings
with open('known_faces.pkl', 'wb') as f:
    pickle.dump({'encodings': known_faces, 'names': known_names}, f)
```

---

## 💳 PAYMENT INTEGRATION {#payment}

### Yoco Setup (South Africa)

```typescript
// payments/yoco.service.ts
import axios from 'axios';

export class YocoService {
  async createPayment(amount: number, reference: string) {
    const response = await axios.post('https://online.yoco.com/v1/charges/', {
      amount: amount * 100, // Convert to cents
      currency: 'ZAR',
      metadata: {
        reference,
        source: 'afroresta'
      }
    }, {
      headers: {
        'Authorization': `Bearer ${process.env.YOCO_SECRET_KEY}`
      }
    });

    return response.data;
  }
}
```

### M-Pesa Setup (Kenya, Tanzania, Mozambique)

```typescript
// payments/mpesa.service.ts
export class MpesaService {
  async initiateSTKPush(phone: string, amount: number, accountRef: string) {
    // Get OAuth token
    const token = await this.getAccessToken();

    // Initiate STK Push
    const response = await axios.post(
      'https://api.safaricom.co.ke/mpesa/stkpush/v1/processrequest',
      {
        BusinessShortCode: process.env.MPESA_SHORTCODE,
        Password: this.generatePassword(),
        Timestamp: this.getTimestamp(),
        TransactionType: 'CustomerPayBillOnline',
        Amount: amount,
        PartyA: phone,
        PartyB: process.env.MPESA_SHORTCODE,
        PhoneNumber: phone,
        CallBackURL: process.env.MPESA_CALLBACK_URL,
        AccountReference: accountRef,
        TransactionDesc: 'AfroResta Payment'
      },
      {
        headers: {
          'Authorization': `Bearer ${token}`
        }
      }
    );

    return response.data;
  }
}
```

---

## ✅ TESTING & QA {#testing}

### Pre-Launch Testing Checklist

#### Functionality Tests

- [ ] User registration & login
- [ ] Order creation (dine-in, takeaway, delivery)
- [ ] Payment processing (all methods)
- [ ] Menu item availability toggle
- [ ] Stock deduction on order
- [ ] Staff clock-in/out
- [ ] Table assignment & transfer
- [ ] Bill splitting
- [ ] Void/refund authorization
- [ ] Real-time dashboard updates

#### AI Supervisor Tests

- [ ] Void anomaly detection (create 5 voids in 10 mins)
- [ ] Kitchen delay alert (delay order >30 mins)
- [ ] Customer wait time (leave order in "pending" >15 mins)
- [ ] Stock variance detection
- [ ] Temperature sensor alerts
- [ ] Face recognition accuracy

#### Performance Tests

- [ ] Load test: 50 concurrent orders
- [ ] Real-time latency: <100ms for dashboard updates
- [ ] Database query performance: <50ms for common queries
- [ ] API response time: <200ms for 95th percentile

#### Security Tests

- [ ] SQL injection attempts
- [ ] XSS vulnerability check
- [ ] Authentication bypass attempts
- [ ] Rate limiting verification
- [ ] Data encryption verification

---

## 🎉 GO-LIVE CHECKLIST {#go-live}

### Day -7: Final Preparation

- [ ] All hardware installed & tested
- [ ] All software deployed & configured
- [ ] Data migration completed
- [ ] Staff training completed (4 hours)
- [ ] Backup old POS system

### Day -1: Soft Launch

- [ ] Run parallel with old system
- [ ] Process 10 test orders
- [ ] Verify all integrations
- [ ] Confirm owner can access dashboard remotely

### Day 0: Go-Live

- [ ] Owner confirms readiness
- [ ] Decommission old POS system
- [ ] Enable all features
- [ ] Monitor dashboard for first 2 hours
- [ ] On-site technician standby

### Day +1 to +7: Stabilization

- [ ] Daily check-in with owner
- [ ] Review AI alerts accuracy
- [ ] Optimize based on feedback
- [ ] Address any bugs immediately

---

## 📞 POST-LAUNCH SUPPORT {#support}

### Support Channels

**Critical Issues (24/7):**

- Phone: +27 XX XXX XXXX
- WhatsApp: +27 XX XXX XXXX
- Emergency SMS: "HELP <issue>"

**General Support:**

- In-App Chat: AI bot + human escalation
- Email: <support@afroresta.com>
- Knowledge Base: help.afroresta.com

### SLA (Service Level Agreement)

| Severity | Response Time | Resolution Time |
|----------|---------------|-----------------|
| Critical (System Down) | 15 minutes | 4 hours |
| High (Payment Issues) | 30 minutes | 8 hours |
| Medium (Feature Bug) | 2 hours | 24 hours |
| Low (Enhancement) | 24 hours | 7 days |

---

## 🔧 TROUBLESHOOTING {#troubleshooting}

### Common Issues & Solutions

#### 1. Dashboard Not Updating in Real-time

```bash
# Check WebSocket connection
pm2 logs afroresta-api | grep "socket"

# Restart API server
pm2 restart afroresta-api
```

#### 2. Payment Processing Fails

```bash
# Check payment provider API keys
curl -X GET https://api.yoco.com/v1/health \
  -H "Authorization: Bearer $YOCO_SECRET_KEY"

# Review payment logs
tail -f /var/log/afroresta/payments.log
```

#### 3. Camera Offline

```bash
# Ping camera
ping <camera-ip>

# Check NVR logs
tail -f /var/log/afroresta/cameras.log

# Restart video analytics
pm2 restart afroresta-ai
```

#### 4. Database Connection Lost

```bash
# Check PostgreSQL status
sudo systemctl status postgresql

# Check connections
sudo -u postgres psql -c "SELECT count(*) FROM pg_stat_activity;"

# Restart if needed
sudo systemctl restart postgresql
pm2 restart afroresta-api
```

#### 5. Load Shedding Mode Not Activating

```bash
# Check Eskom API integration
curl https://developer.sepush.co.za/business/2.0/status \
  -H "Token: $ESKOM_API_KEY"

# Manual activation
# In app: Settings > Load Shedding > Force Activate
```

---

## 📊 MONITORING & MAINTENANCE

### Daily Tasks (Automated)

- Database backup (3 AM)
- Log rotation
- Materialized view refresh
- Security scan

### Weekly Tasks

- Review AI alert accuracy
- Check disk space usage
- Update menu pricing (if needed)
- Review staff performance reports

### Monthly Tasks

- System updates & patches
- Review and renew SSL certificates (auto)
- Customer satisfaction survey
- Owner business review call

---

## 🎓 TRAINING MATERIALS

### Owner Training (2 hours)

1. **Dashboard Navigation** (30 mins)
   - Overview metrics
   - Live camera viewing
   - Alert management
   - Remote controls

2. **Reports & Analytics** (30 mins)
   - Daily sales summary
   - Staff performance
   - Stock levels
   - Customer insights

3. **Mobile App** (30 mins)
   - Download & login
   - Voice commands
   - Remote price changes
   - Emergency protocols

4. **AI Supervisor** (30 mins)
   - Understanding alerts
   - Trust score system
   - Anomaly patterns
   - Taking action

### Staff Training (2 hours per role)

**Waiters:**

- POS terminal basics
- Taking orders
- Table management
- Payment processing
- Handling voids

**Kitchen:**

- KDS operation
- Order prioritization
- Mark items ready
- Waste logging
- Recipe viewing

**Cashiers:**

- Payment methods
- Cash register reconciliation
- Refund processing
- End-of-day cashup

---

## 🚀 SCALING GUIDE

### Adding Additional Locations

```bash
# Create new restaurant in system
POST /api/v1/restaurants
{
  "name": "Ubuntu Kitchen - Branch 2",
  "ownerId": "<existing-owner-id>",
  "address": "...",
  ...
}

# Replicate hardware setup
# Link to same owner account
# Train new staff
```

### Performance Optimization

```sql
-- Add indexes for slow queries
CREATE INDEX CONCURRENTLY idx_orders_restaurant_date 
ON orders(restaurant_id, created_at DESC);

-- Partition large tables by month
CREATE TABLE orders_2025_01 PARTITION OF orders
FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');
```

---

## 📄 LICENSE & SUPPORT

**Commercial License**

- Included with subscription
- Source code access
- Priority support
- Free updates

**Contact:**

- Sales: <sales@afroresta.com>
- Support: <support@afroresta.com>
- Emergency: +27 XX XXX XXXX (24/7)

---

## ✨ CONGRATULATIONS!

Your AfroResta system is now fully deployed and operational.

This system empowers you to run your restaurant efficiently, profitably, and with complete visibility—no supervisor needed.

**Welcome to the future of restaurant management! 🍽️🚀**
