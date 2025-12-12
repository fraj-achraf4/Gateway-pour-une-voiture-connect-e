# 🚗 Connected Car IoT System

A comprehensive IoT solution simulating a connected vehicle architecture. This project integrates embedded systems (STM32), an edge gateway (Raspberry Pi), Cloud messaging (HiveMQ MQTT), and a cross-platform mobile application (Flutter) to monitor and control vehicle functions in real-time.

## 📋 Table of Contents
- [Architecture Overview](#-architecture-overview)
- [Hardware Required](#-hardware-required)
- [Software & Technologies](#-software--technologies)
- [Features](#-features)
- [System Communication Flow](#-system-communication-flow)
- [Setup & Installation](#-setup--installation)

## 🏗 Architecture Overview

The system is divided into four main layers:
1.  **Vehicle ECU (STM32F4):** Simulates sensors (Temperature) and actuators (AC/Fans). Communicates via CAN Bus.
2.  **Vehicle Gateway (STM32F7):** Acts as a bridge between the internal CAN Bus and Ethernet (UDP).
3.  **Edge Gateway (Raspberry Pi):** Bridges the local UDP network to the Internet via MQTT (TLS/SSL).
4.  **User Interface (Flutter):** A mobile app to monitor data and send remote commands.

## 🛠 Hardware Required
* **STM32F407 Discovery** (Simulating the ECU).
* **STM32F746 Discovery** (Gateway with Ethernet capabilities).
* **Raspberry Pi 3/4** (Python Bridge).
* **CAN Transceivers** (x2) (e.g., TJA1050 or SN65HVD230).
* **Router/Switch** (Local Network).
* Android/iOS Smartphone.

## 💻 Software & Technologies
* **Embedded C:** STM32 HAL Library, FreeRTOS (optional), LwIP (UDP Stack).
* **Python:** Socket programming, Paho-MQTT client.
* **Dart/Flutter:** Mobile application with `mqtt_client` and clean UI state management.
* **Cloud:** HiveMQ Cloud Broker (MQTT over TLS).
* **Protocols:** CAN Bus (Controller Area Network), UDP, MQTT.

## ✨ Features
* **Real-time Monitoring:** Live temperature readings from the STM32F4 displayed on the mobile app.
* **Remote Control:** Control 3-speed fans and A/C system via the mobile app.
* **Protocol Translation:** Seamless conversion from CAN frames -> UDP Packets -> MQTT Messages.
* **Robust Connectivity:**
    * Auto-reconnection logic in Flutter.
    * Secure TLS connection to HiveMQ Cloud.
    * Debouncing logic for physical buttons on the ECU.
* **State Synchronization:** LED states on the dashboard sync automatically with physical LEDs on the board.

## 🔄 System Communication Flow

1.  **Sensor Data (Temp):**
    `STM32F4 (CAN)` ➡️ `STM32F7 (UDP)` ➡️ `Raspberry Pi (MQTT)` ➡️ `HiveMQ Cloud` ➡️ `Flutter App`

2.  **Remote Commands (Fan Control):**
    `Flutter App (MQTT)` ➡️ `HiveMQ Cloud` ➡️ `Raspberry Pi (UDP)` ➡️ `STM32F7 (CAN)` ➡️ `STM32F4 (GPIO)`

## 🚀 Setup & Installation

### 1. Firmware (STM32)
* **STM32F4:** Open the project in STM32CubeIDE. Flash the board. Ensure CAN pins are connected to the transceiver.
* **STM32F7:** Configure the IP address in `main.c` to match your local subnet. Flash the board.

### 2. Edge Gateway (Raspberry Pi)
Ensure Python 3 is installed. Install the MQTT library:
```bash
pip install paho-mqtt