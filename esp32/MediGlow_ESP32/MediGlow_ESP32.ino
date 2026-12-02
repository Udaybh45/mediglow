/*
 * MediGlow - Smart Medicine Reminder & Monitoring System
 * ESP32 Firmware with Firebase Realtime Database + NTP + Offline Resilience
 *
 * Required Arduino Libraries (install via Arduino IDE Library Manager):
 * 1. Firebase Arduino Client Library for ESP8266 and ESP32 (by Mobizt) -> Firebase_ESP_Client
 *
 * Board: ESP32 Dev Module (ESP32 Arduino Core 2.x or 3.x)
 */

#include <WiFi.h>
#include <time.h>
#include <Firebase_ESP_Client.h>
#include "addons/TokenHelper.h"
#include "addons/RTDBHelper.h"
#include "secrets.h"

// =========================================================
// MODE SELECTION
// =========================================================
// Set to true ONLY when you want to run your original 5-step offline hardware test.
// Set to false for normal MediGlow Firebase + NTP medicine reminder operation.
#define HARDWARE_TEST_MODE false

// =========================================================
// HARDWARE PIN CONFIGURATION (KEEP UNCHANGED)
// =========================================================
const int ledPins[4] = {18, 19, 21, 22}; // Compartments 1, 2, 3, 4
const int BUZZER_PIN = 23;               // Buzzer GPIO 23

// =========================================================
// FUTURE MAGNETIC REED SWITCH SENSORS (CONFIGURABLE)
// =========================================================
// Leave false until sensor wiring & GPIOs are confirmed.
// Do NOT treat opening a compartment as proof that medicine was swallowed.
#define ENABLE_REED_SENSORS false
// Example when wired later (do not use 18,19,21,22,23):
// const int reedPins[4] = {25, 26, 27, 32};

// =========================================================
// ALERT PATTERN TIMING CONSTANTS (NON-BLOCKING)
// =========================================================
const unsigned long BLINK_INTERVAL = 500;
const unsigned long BUZZER_CUT_ON_TIME = 1000;
const unsigned long BUZZER_CUT_OFF_TIME = 1000;
const unsigned long BUZZER_NORMAL_ON_TIME = 200;
const unsigned long BUZZER_NORMAL_CYCLE = 1000;

// =========================================================
// SYNC INTERVALS (NON-BLOCKING)
// =========================================================
const unsigned long WIFI_RETRY_INTERVAL = 15000;
const unsigned long SCHEDULE_SYNC_INTERVAL = 10000;
const unsigned long COMMAND_POLL_INTERVAL = 1500;
const unsigned long HEARTBEAT_INTERVAL = 15000;
const unsigned long SCHEDULE_CHECK_INTERVAL = 1000;

// =========================================================
// DATA STRUCTURES
// =========================================================
const int MAX_SCHEDULES = 16;

struct MedicineSchedule {
  bool valid;
  String id;
  String medicineName;
  int compartment;      // 1..4
  bool enabled;
  int hour;             // 0..23
  int minute;           // 0..59
  int reminderType;     // 1 = before_breakfast, 2 = after_breakfast, 3 = normal
  unsigned long durationMs;
  bool days[8];         // Index 1..7 (1=Mon ... 7=Sun, matching Dart DateTime.weekday)
  long lastTriggeredMinuteKey;
};

MedicineSchedule schedules[MAX_SCHEDULES];
int scheduleCount = 0;

// =========================================================
// FIREBASE OBJECTS
// =========================================================
FirebaseData fbdo;
FirebaseAuth auth;
FirebaseConfig config;
bool firebaseInitialized = false;

// =========================================================
// ACTIVE ALERT STATE
// =========================================================
bool alertActive = false;
int activeCompartment = 0;   // 1..4
int activeReminderType = 0;  // 1, 2, 3
String activeMedicineName = "";
unsigned long activeDurationMs = 10000;
unsigned long alertStartMs = 0;
unsigned long previousBlinkMs = 0;
bool ledState = false;

// =========================================================
// TIMERS
// =========================================================
unsigned long lastWifiAttemptMs = 0;
unsigned long lastScheduleSyncMs = 0;
unsigned long lastCommandPollMs = 0;
unsigned long lastHeartbeatMs = 0;
unsigned long lastScheduleCheckMs = 0;
bool ntpSynced = false;

// =========================================================
// HARDWARE TEST MODE VARIABLES (PRESERVED)
// =========================================================
const int TOTAL_TEST_STEPS = 5;
const unsigned long STEP_DELAY[TOTAL_TEST_STEPS] = {5000, 15000, 10000, 10000, 10000};
const int STEP_COMPARTMENT[TOTAL_TEST_STEPS] = {0, 0, 1, 2, 3};
const int STEP_TYPE[TOTAL_TEST_STEPS] = {1, 2, 3, 3, 3};
const unsigned long TEST_ALERT_DURATION = 10000;
int testCurrentStep = 0;
bool testFinished = false;
unsigned long testWaitStartMs = 0;

// =========================================================
// HELPER FUNCTIONS
// =========================================================
int parseReminderType(const String& typeStr) {
  if (typeStr == "before_breakfast") return 1;
  if (typeStr == "after_breakfast") return 2;
  return 3; // "normal"
}

String reminderTypeToString(int typeCode) {
  if (typeCode == 1) return "before_breakfast";
  if (typeCode == 2) return "after_breakfast";
  return "normal";
}

String deviceBasePath() {
  return String("/devices/") + DEVICE_ID;
}

void turnOffAllOutputs() {
  for (int i = 0; i < 4; i++) {
    digitalWrite(ledPins[i], LOW);
  }
  digitalWrite(BUZZER_PIN, LOW);
  ledState = false;
}

void publishDeviceStatus(bool isAlertActive, int comp, int typeCode, const String& medName) {
  if (!firebaseInitialized || WiFi.status() != WL_CONNECTED || !Firebase.ready()) {
    return;
  }

  FirebaseJson statusJson;
  statusJson.set("activeCompartment", comp);
  statusJson.set("activeMedicineName", medName);
  statusJson.set("activeReminderType", isAlertActive ? reminderTypeToString(typeCode) : "none");
  statusJson.set("alertActive", isAlertActive);
  statusJson.set("lastUpdated/.sv", "timestamp");

  Firebase.RTDB.setJSON(&fbdo, deviceBasePath() + "/status", &statusJson);
}

void publishHeartbeat() {
  if (!firebaseInitialized || WiFi.status() != WL_CONNECTED || !Firebase.ready()) {
    return;
  }

  FirebaseJson connJson;
  connJson.set("online", true);
  connJson.set("lastSeen/.sv", "timestamp");
  connJson.set("ipAddress", WiFi.localIP().toString());

  if (Firebase.RTDB.updateNode(&fbdo, deviceBasePath() + "/connection", &connJson)) {
    Serial.println("[Firebase] Heartbeat sent.");
  } else {
    Serial.print("[Firebase] Heartbeat error: ");
    Serial.println(fbdo.errorReason());
  }
}

void startAlert(int compartment, int reminderType, const String& medName, unsigned long durationMs) {
  if (compartment < 1 || compartment > 4) return;

  turnOffAllOutputs();

  alertActive = true;
  activeCompartment = compartment;
  activeReminderType = reminderType;
  activeMedicineName = medName;
  activeDurationMs = (durationMs >= 3000) ? durationMs : 10000;
  alertStartMs = millis();
  previousBlinkMs = alertStartMs;
  ledState = false;

  Serial.println("----------------------------------");
  Serial.print("[ALERT START] Medicine: ");
  Serial.println(medName);
  Serial.print("Compartment: ");
  Serial.print(compartment);
  Serial.print(" | Type: ");
  Serial.println(reminderTypeToString(reminderType));

  publishDeviceStatus(true, activeCompartment, activeReminderType, activeMedicineName);
}

void stopAlert(const char* reason) {
  if (!alertActive) return;

  turnOffAllOutputs();
  Serial.print("[ALERT STOPPED] ");
  Serial.println(reason);

  alertActive = false;
  activeCompartment = 0;
  activeReminderType = 0;
  activeMedicineName = "";

  publishDeviceStatus(false, 0, 0, "");
}

void updateActiveAlertOutputs() {
  if (!alertActive) return;

  unsigned long currentTime = millis();
  unsigned long elapsed = currentTime - alertStartMs;
  int ledIndex = activeCompartment - 1;

  if (activeReminderType == 1) {
    // Type 1: Before breakfast -> Steady LED + Continuous buzzer
    digitalWrite(ledPins[ledIndex], HIGH);
    digitalWrite(BUZZER_PIN, HIGH);
  } else if (activeReminderType == 2) {
    // Type 2: After breakfast -> Blinking LED + 1s ON / 1s OFF buzzer
    if (currentTime - previousBlinkMs >= BLINK_INTERVAL) {
      previousBlinkMs = currentTime;
      ledState = !ledState;
      digitalWrite(ledPins[ledIndex], ledState ? HIGH : LOW);
    }

    unsigned long cycle = BUZZER_CUT_ON_TIME + BUZZER_CUT_OFF_TIME;
    digitalWrite(BUZZER_PIN, (elapsed % cycle < BUZZER_CUT_ON_TIME) ? HIGH : LOW);
  } else {
    // Type 3: Normal reminder -> Blinking LED + Short beep
    if (currentTime - previousBlinkMs >= BLINK_INTERVAL) {
      previousBlinkMs = currentTime;
      ledState = !ledState;
      digitalWrite(ledPins[ledIndex], ledState ? HIGH : LOW);
    }

    digitalWrite(BUZZER_PIN, (elapsed % BUZZER_NORMAL_CYCLE < BUZZER_NORMAL_ON_TIME) ? HIGH : LOW);
  }

  if (elapsed >= activeDurationMs) {
    stopAlert("Duration completed");
  }
}

// =========================================================
// WIFI, NTP & FIREBASE CONNECTION
// =========================================================
void connectWiFiInitial() {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.println("Connecting to 2.4 GHz Wi-Fi...");

  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED && attempts < 30) {
    delay(500);
    Serial.print(".");
    attempts++;
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    Serial.print("Wi-Fi connected! IP: ");
    Serial.println(WiFi.localIP());
  } else {
    Serial.println("Wi-Fi not ready yet; will retry automatically in background.");
  }
}

void initNTP() {
  configTime(GMT_OFFSET_SEC, DAYLIGHT_OFFSET_SEC, "pool.ntp.org", "time.nist.gov");
  struct tm timeinfo;
  if (getLocalTime(&timeinfo, 5000)) {
    ntpSynced = true;
    Serial.printf("NTP time synced: %04d-%02d-%02d %02d:%02d:%02d\n",
                  timeinfo.tm_year + 1900,
                  timeinfo.tm_mon + 1,
                  timeinfo.tm_mday,
                  timeinfo.tm_hour,
                  timeinfo.tm_min,
                  timeinfo.tm_sec);
  } else {
    Serial.println("Waiting for NTP time sync...");
  }
}

void initFirebase() {
  config.api_key = FIREBASE_API_KEY;
  config.database_url = DATABASE_URL;

  auth.user.email = FIREBASE_USER_EMAIL;
  auth.user.password = FIREBASE_USER_PASSWORD;

  config.token_status_callback = tokenStatusCallback;
  config.timeout.serverResponse = 10 * 1000;

  Firebase.begin(&config, &auth);
  Firebase.reconnectNetwork(true);
  firebaseInitialized = true;
  Serial.println("[Firebase] Client initialized.");
}

// =========================================================
// READ SCHEDULES & COMMANDS FROM FIREBASE
// =========================================================
void syncSchedulesFromFirebase() {
  if (!firebaseInitialized || WiFi.status() != WL_CONNECTED || !Firebase.ready()) {
    return;
  }

  String path = deviceBasePath() + "/schedule";
  if (!Firebase.RTDB.getJSON(&fbdo, path)) {
    if (fbdo.httpCode() != 404) {
      Serial.print("[Firebase] Schedule read error: ");
      Serial.println(fbdo.errorReason());
    }
    return;
  }

  FirebaseJson& rootJson = fbdo.jsonObject();
  size_t len = rootJson.iteratorBegin();

  // Preserve previous trigger timestamps so we don't double-fire inside the same minute
  String prevIds[MAX_SCHEDULES];
  long prevKeys[MAX_SCHEDULES];
  int prevCount = scheduleCount;
  for (int i = 0; i < prevCount; i++) {
    prevIds[i] = schedules[i].id;
    prevKeys[i] = schedules[i].lastTriggeredMinuteKey;
  }

  scheduleCount = 0;

  for (size_t i = 0; i < len && scheduleCount < MAX_SCHEDULES; i++) {
    int type = 0;
    String key;
    String value;
    rootJson.iteratorGet(i, type, key, value);

    if (type != FirebaseJson::JSON_OBJECT) {
      continue;
    }

    FirebaseJson itemJson;
    itemJson.setJsonData(value);
    FirebaseJsonData data;

    MedicineSchedule slot;
    slot.valid = true;
    slot.id = key;
    slot.medicineName = "Medicine";
    slot.compartment = key.toInt(); // fallback if key is "1".."4"
    slot.enabled = true;
    slot.hour = 0;
    slot.minute = 0;
    slot.reminderType = 3;
    slot.durationMs = 10000;
    slot.lastTriggeredMinuteKey = -1;
    for (int d = 0; d < 8; d++) slot.days[d] = false;

    if (itemJson.get(data, "medicineName")) slot.medicineName = data.stringValue;
    if (itemJson.get(data, "compartment")) slot.compartment = data.intValue;
    if (itemJson.get(data, "enabled")) slot.enabled = data.boolValue;
    if (itemJson.get(data, "hour")) slot.hour = data.intValue;
    if (itemJson.get(data, "minute")) slot.minute = data.intValue;
    if (itemJson.get(data, "reminderType")) {
      slot.reminderType = parseReminderType(data.stringValue);
    }
    if (itemJson.get(data, "durationSeconds")) {
      int secs = data.intValue;
      slot.durationMs = (secs > 0) ? (unsigned long)secs * 1000UL : 10000UL;
    }

    if (itemJson.get(data, "days") && data.typeNum == FirebaseJson::JSON_ARRAY) {
      FirebaseJsonArray daysArr;
      data.getArray(daysArr);
      for (size_t j = 0; j < daysArr.size(); j++) {
        FirebaseJsonData dayVal;
        if (daysArr.get(dayVal, j)) {
          int dayNum = dayVal.intValue;
          if (dayNum >= 1 && dayNum <= 7) {
            slot.days[dayNum] = true;
          }
        }
      }
    } else {
      for (int d = 1; d <= 7; d++) slot.days[d] = true;
    }

    // Restore lastTriggeredMinuteKey for matching schedule ID
    for (int p = 0; p < prevCount; p++) {
      if (prevIds[p] == slot.id) {
        slot.lastTriggeredMinuteKey = prevKeys[p];
        break;
      }
    }

    if (slot.compartment >= 1 && slot.compartment <= 4) {
      schedules[scheduleCount++] = slot;
    }
  }

  rootJson.iteratorEnd();
  Serial.print("[Firebase] Synced schedules: ");
  Serial.println(scheduleCount);
}

void pollCommandsFromFirebase() {
  if (!firebaseInitialized || WiFi.status() != WL_CONNECTED || !Firebase.ready()) {
    return;
  }

  String cmdPath = deviceBasePath() + "/commands";
  if (!Firebase.RTDB.getJSON(&fbdo, cmdPath)) {
    return;
  }

  FirebaseJson& cmdJson = fbdo.jsonObject();
  FirebaseJsonData data;

  bool cmdActive = false;
  if (cmdJson.get(data, "active")) cmdActive = data.boolValue;
  if (!cmdActive) return;

  String action = "none";
  if (cmdJson.get(data, "action")) action = data.stringValue;

  int comp = 1;
  if (cmdJson.get(data, "compartment")) comp = data.intValue;

  String remTypeStr = "normal";
  if (cmdJson.get(data, "reminderType")) remTypeStr = data.stringValue;

  int durationSec = 10;
  if (cmdJson.get(data, "durationSeconds")) durationSec = data.intValue;

  // Clear command flag immediately so it executes once
  FirebaseJson resetJson;
  resetJson.set("active", false);
  resetJson.set("action", "none");
  Firebase.RTDB.updateNode(&fbdo, cmdPath, &resetJson);

  if (action == "stop") {
    stopAlert("Stopped by mobile app command");
  } else if (action == "trigger") {
    startAlert(
      comp,
      parseReminderType(remTypeStr),
      "Remote App Alert",
      (unsigned long)durationSec * 1000UL
    );
  }
}

void checkMedicineSchedules() {
  struct tm timeinfo;
  if (!getLocalTime(&timeinfo, 10)) {
    return;
  }
  if (!ntpSynced) {
    ntpSynced = true;
    Serial.println("[NTP] Clock synchronized.");
  }

  // Convert C tm_wday (0=Sun..6=Sat) -> Dart weekday (1=Mon..7=Sun)
  int dartWeekday = (timeinfo.tm_wday == 0) ? 7 : timeinfo.tm_wday;
  long minuteKey = (long)timeinfo.tm_yday * 1440L +
                   (long)timeinfo.tm_hour * 60L +
                   (long)timeinfo.tm_min;

  for (int i = 0; i < scheduleCount; i++) {
    MedicineSchedule& s = schedules[i];
    if (!s.valid || !s.enabled) continue;
    if (!s.days[dartWeekday]) continue;

    if (s.hour == timeinfo.tm_hour &&
        s.minute == timeinfo.tm_min &&
        s.lastTriggeredMinuteKey != minuteKey) {
      s.lastTriggeredMinuteKey = minuteKey;
      startAlert(s.compartment, s.reminderType, s.medicineName, s.durationMs);
      break;
    }
  }
}

// =========================================================
// HARDWARE TEST MODE RUNNER (SEPARATE MODE)
// =========================================================
void runHardwareTestLoop() {
  if (testFinished) return;

  unsigned long currentTime = millis();

  if (!alertActive &&
      testCurrentStep < TOTAL_TEST_STEPS &&
      currentTime - testWaitStartMs >= STEP_DELAY[testCurrentStep]) {
    int comp = STEP_COMPARTMENT[testCurrentStep] + 1;
    int typeCode = STEP_TYPE[testCurrentStep];
    startAlert(comp, typeCode, "Hardware Test", TEST_ALERT_DURATION);
  }

  if (alertActive) {
    updateActiveAlertOutputs();
    if (!alertActive) {
      testCurrentStep++;
      testWaitStartMs = millis();
      if (testCurrentStep >= TOTAL_TEST_STEPS) {
        Serial.println("==================================");
        Serial.println(" ALL FOUR COMPARTMENTS TESTED!");
        Serial.println("==================================");
        testFinished = true;
      }
    }
  }
}

// =========================================================
// SETUP
// =========================================================
void setup() {
  Serial.begin(115200);
  delay(1000);

  Serial.println();
  Serial.println("==================================");
  Serial.println("       MEDIGLOW SYSTEM");
  Serial.println(HARDWARE_TEST_MODE ? "     HARDWARE TESTING MODE" : "   FIREBASE PRODUCTION MODE");
  Serial.println("==================================");

  for (int i = 0; i < 4; i++) {
    pinMode(ledPins[i], OUTPUT);
    digitalWrite(ledPins[i], LOW);
  }
  pinMode(BUZZER_PIN, OUTPUT);
  digitalWrite(BUZZER_PIN, LOW);

#if ENABLE_REED_SENSORS
  // Initialize reed switch GPIOs here once hardware pins are confirmed.
#endif

  connectWiFiInitial();

  if (HARDWARE_TEST_MODE) {
    Serial.println("Hardware test started. First reminder in 5 seconds.");
    testWaitStartMs = millis();
    return;
  }

  initNTP();
  initFirebase();
  syncSchedulesFromFirebase();
  publishHeartbeat();
  publishDeviceStatus(false, 0, 0, "");
}

// =========================================================
// MAIN LOOP (NON-BLOCKING)
// =========================================================
void loop() {
  if (HARDWARE_TEST_MODE) {
    runHardwareTestLoop();
    return;
  }

  unsigned long now = millis();

  // Always keep LED & buzzer timing responsive, even offline
  updateActiveAlertOutputs();

  // Check cached schedules against internal/NTP RTC even if Wi-Fi drops
  if (now - lastScheduleCheckMs >= SCHEDULE_CHECK_INTERVAL) {
    lastScheduleCheckMs = now;
    checkMedicineSchedules();
  }

  // Automatic Wi-Fi reconnect if disconnected
  if (WiFi.status() != WL_CONNECTED) {
    if (now - lastWifiAttemptMs >= WIFI_RETRY_INTERVAL) {
      lastWifiAttemptMs = now;
      Serial.println("[Wi-Fi] Reconnecting...");
      WiFi.disconnect();
      WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    }
    return;
  }

  if (!ntpSynced) {
    initNTP();
  }

  if (now - lastCommandPollMs >= COMMAND_POLL_INTERVAL) {
    lastCommandPollMs = now;
    pollCommandsFromFirebase();
  }

  if (now - lastScheduleSyncMs >= SCHEDULE_SYNC_INTERVAL) {
    lastScheduleSyncMs = now;
    syncSchedulesFromFirebase();
  }

  if (now - lastHeartbeatMs >= HEARTBEAT_INTERVAL) {
    lastHeartbeatMs = now;
    publishHeartbeat();
  }
}
