import socket
import time
import sys

server_address = ('localhost', 50055)

try:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.connect(server_address)
    print("Connected to the server successfully")
except ConnectionRefusedError:
    print("Connection refused. Server is not running or port is not reachable.")
    sys.exit(1)
except Exception as e:
    print(f"Error: {e}")
    sys.exit(1)
