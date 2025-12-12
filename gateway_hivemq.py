import socket
import json
import threading
import sys
import struct
import ssl
import paho.mqtt.client as mqtt

# ==========================================
# --- 1. CONFIGURATION HIVEMQ ---
# ==========================================
MQTT_BROKER = "********************.s1.eu.hivemq.cloud"
MQTT_PORT   = 8883
MQTT_USER   = "*******"
MQTT_PASS   = "**********"

# Topics
TOPIC_TEMP  = "voiture/temperature"
TOPIC_LEDS  = "voiture/leds"
TOPIC_CMD   = "voiture/commande"

# ==========================================
# --- 2. CONFIGURATION UDP (Locale) ---
# ==========================================
UDP_IP_PI = "192.168.5.100"      
UDP_PORT  = 5005

# Adresse du STM32 
current_stm32_ip = "192.168.5.10"
current_stm32_port = 5000

# ==========================================
# --- 3. INITIALISATION SOCKET UDP ---
# ==========================================
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)

try:
    sock.bind((UDP_IP_PI, UDP_PORT))
    print(f"[INIT] UDP Bridge started on {UDP_IP_PI}:{UDP_PORT}")
except Exception as e:
    print(f"[ERROR UDP] Cannot bind to {UDP_IP_PI} : {e}")
    sys.exit()

# ==========================================
# --- 4. FONCTIONS MQTT ---
# ==========================================

def on_connect(client, userdata, flags, rc):
    if rc == 0:
        print(f"[MQTT] Connected to HiveMQ Cloud!")
        client.subscribe(TOPIC_CMD)
        print(f"[MQTT] Listening on: {TOPIC_CMD}")
    else:
        print(f"[MQTT] Connection error. Code: {rc}")

def on_message(client, userdata, msg):
    global current_stm32_ip, current_stm32_port
    
    try:
        # 1. Read text message (decode with UTF-8)
        payload = msg.payload.decode("utf-8", errors='ignore').strip()
        print(f"[CLOUD RECEIVED] Raw message: '{payload}'")
        
        # 2. Parse the text to extract numbers
        parts = payload.split()
        
        if len(parts) >= 2:
            action = int(parts[0])  # ex: 2
            etat = int(parts[1])    # ex: 1
            
            # 3. Check if we have target address
            if current_stm32_ip:
                # 4. Convert to binary (2 bytes: 'BB')
                packet = struct.pack('BB', action, etat)
                
                sock.sendto(packet, (current_stm32_ip, current_stm32_port))
                print(f"   >>> [UDP SEND -> STM32] To {current_stm32_ip} | Action:{action}, State:{etat}")
            else:
                print("[ERROR] Unknown STM32 address. Wait for temperature message.")
        else:
            print(f"[FORMAT ERROR] Message '{payload}' is not in 'Action State' format (ex: 2 1)")

    except ValueError:
        print("[ERROR] Received data are not numbers.")
    except Exception as e:
        print(f"[PROCESSING ERROR] {e}")

# ==========================================
# --- 5. CONFIGURATION CLIENT MQTT ---
# ==========================================
client = mqtt.Client()

# SSL Security (Required for HiveMQ)
context = ssl.create_default_context()
client.tls_set_context(context)

client.username_pw_set(MQTT_USER, MQTT_PASS)
client.on_connect = on_connect
client.on_message = on_message

# ==========================================
# --- 6. STARTUP ---
# ==========================================
print(f"[INIT] Connecting to HiveMQ Cloud...")
try:
    client.connect(MQTT_BROKER, MQTT_PORT, 60)
    client.loop_start() 
except Exception as e:
    print(f"[CRITICAL ERROR] Cannot reach HiveMQ: {e}")
    sys.exit()

# ==========================================
# --- 7. MAIN LOOP (UDP RECEPTION) ---
# ==========================================
def main_loop():
    global current_stm32_ip, current_stm32_port
    
    print("--- CLOUD GATEWAY ACTIVE ---")
    
    while True:
        try:
            # Wait for data from STM32
            data, addr = sock.recvfrom(1024)
            
            # Update target IP for responses
            current_stm32_ip = addr[0]
            current_stm32_port = 5000
            
            msg = data.decode('utf-8', errors='ignore').strip()
            
            # Handle JSON data from STM32
            try:
                # Look for JSON start and end
                if msg.startswith('{') and msg.endswith('}'):
                    json_data = json.loads(msg)
                    
                    if "t" in json_data:
                        val = json_data['t']
                        client.publish(TOPIC_TEMP, str(val))
                        print(f"[STM32 -> CLOUD] Temperature: {val}°C")
                        
                    elif "l" in json_data:
                        client.publish(TOPIC_LEDS, json.dumps(json_data))
                        print(f"[STM32 -> CLOUD] LED states updated")
                else:
                    pass  # Ignore non-JSON messages
                
            except json.JSONDecodeError:
                pass  # Ignore parsing errors
                
        except KeyboardInterrupt:
            print("\nStopping program.")
            client.loop_stop()
            sys.exit()
        except Exception as e:
            print(f"[LOOP ERROR] {e}")

if __name__ == "__main__":
    main_loop()