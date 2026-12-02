#ifndef MEDIGLOW_SECRETS_H
#define MEDIGLOW_SECRETS_H

// =========================================================
// 1. 2.4 GHz WI-FI CREDENTIALS (REPLACE WITH YOUR OWN)
// =========================================================
// Keep this file private and NEVER commit real passwords to GitHub.
#define WIFI_SSID "Redmi Note 14 Pro 5G"
#define WIFI_PASSWORD "udayBH@45"

// =========================================================
// 2. FIREBASE PROJECT & REALTIME DATABASE CONFIG
// =========================================================
// Web/Android API Key from Firebase Project Settings (or google-services.json)
#define FIREBASE_API_KEY "AIzaSyDTqeKzP7v8HtDUqregg-BvVQPi0Vx_5tw"

// Your Firebase Realtime Database URL (without trailing slash)
#define DATABASE_URL "https://mediglow-e4699-default-rtdb.firebaseio.com"

// Sign in with the SAME MediGlow email & password you created in the mobile app
// so Firebase Realtime Database security rules allow secure read/write access.
#define FIREBASE_USER_EMAIL "udayhallikeri2021@gmail.com"
#define FIREBASE_USER_PASSWORD "udayBH@45"

// Device ID in Firebase: /devices/mediGlow01
#define DEVICE_ID "mediGlow01"

// =========================================================
// 3. TIMEZONE SETTINGS (NTP)
// =========================================================
// Default: India Standard Time (UTC+5:30 = 5*3600 + 30*60 = 19800 seconds)
#define GMT_OFFSET_SEC 19800L
#define DAYLIGHT_OFFSET_SEC 0

#endif
