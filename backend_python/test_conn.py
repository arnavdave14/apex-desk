from zk import ZK
import sys

# Try with password 0 first
try:
    zk = ZK('192.168.1.35', port=5005, timeout=5, password=0)
    conn = zk.connect()
    print('SUCCESS! Connected to ZKTeco device with default password!')
    print('Firmware Version:', conn.get_firmware_version())
    conn.disconnect()
except Exception as e:
    print('Error with password 0:', e)
    
    # Try without password
    try:
        zk2 = ZK('192.168.1.35', port=5005, timeout=5)
        conn2 = zk2.connect()
        print('SUCCESS! Connected to ZKTeco device without password!')
        print('Firmware Version:', conn2.get_firmware_version())
        conn2.disconnect()
    except Exception as e2:
        print('Error without password:', e2)
