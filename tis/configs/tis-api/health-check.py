from grpc import insecure_channel, RpcError, StatusCode
from autogen.utmc.traffic_signal_pb2_grpc import TrafficSignalStub
from autogen.utmc.requests_pb2 import DataReadReq
from autogen.common.requests_pb2 import PageData
import sys
import datetime
import re

# ----------------------------
# Config
# ----------------------------
current_time = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
channel = insecure_channel("localhost:50051")
stub = TrafficSignalStub(channel)
grpc_timeout = 5
creds = [
    ("auth-licence", "ccT0F804bU8093N3900I5ff4Sfe49Ob58aS3b"),
    ("auth-client", "LSCL"),
]

# MySQL PoolError pattern
ERROR_PATTERN = re.compile(
    r'mysql\.connector\.errors\.PoolError: Failed getting connection; pool exhausted'
)

# Error log file path
ERROR_LOG_FILE = "/opt/error.log"
GRPC_LOG_FILE = "/itspe-logs/tis-grpc-resart.log"

# ----------------------------
# Function to check logs for PoolError
# ----------------------------
def check_mysql_pool_error(log_path):
    try:
        with open(log_path, "r") as f:
            for line in f:
                if ERROR_PATTERN.search(line):
                    print(f"Unhealthy: MySQL connection pool exhausted detected in logs")
                    sys.exit(1)
    except Exception as e:
        print(f"Unhealthy: cannot read log file ({e})")
        sys.exit(1)

# ----------------------------
# Check for MySQL pool errors first
# ----------------------------
check_mysql_pool_error(ERROR_LOG_FILE)

# ----------------------------
# gRPC call
# ----------------------------
try:
    res = stub.GetStatic(
        DataReadReq(
            system_code_number=[],
            page=PageData(page_num=1, page_len=5)
        ),
        metadata=creds,
        timeout=grpc_timeout
    )
    print(res)

except RpcError as e:
    if e.code() in [StatusCode.DEADLINE_EXCEEDED, StatusCode.UNAVAILABLE]:
        data = "grpc hangs going to restart docker service\n"
        with open(GRPC_LOG_FILE, "a") as file:
            file.write(f"{current_time} {str(e.code())}\n")
            file.write(f"{current_time} {data}")
        sys.exit(1)
    else:
        with open(GRPC_LOG_FILE, "a") as file:
            file.write(f"{current_time} Note Handled error\n")
            file.write(f"{current_time} Error: {str(e.code())} - {e.details()}\n")
            file.write(f"{current_time} Grpc Error Not Handled, Not restarting docker service\n")
