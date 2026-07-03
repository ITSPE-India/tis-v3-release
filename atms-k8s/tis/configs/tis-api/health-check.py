from grpc import insecure_channel, RpcError, StatusCode
from autogen.utmc.traffic_signal_pb2_grpc import TrafficSignalStub
from autogen.utmc.requests_pb2 import DataReadReq
from autogen.common.requests_pb2 import PageData
import requests
import sys
import datetime

current_time = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
channel = insecure_channel("localhost:50051")
stub = TrafficSignalStub(channel)
log_file = "/itspe-logs/tis-grpc-resart.log"
creds = [
    ("auth-licence", "ccT0F804bU8093N3900I5ff4Sfe49Ob58aS3b"),
    ("auth-client", "LSCL"),
]
try:
    res = stub.GetStatic(
        DataReadReq(
            system_code_number=[],
            page=PageData(  # To limit number of responses, optional, defaults to page_num 1, and page_len 20
                page_num=1, page_len=5
            )
        ),
        metadata=creds,
        timeout=5
    )
    print(res)

except RpcError as e:
    if e.code() in [StatusCode.DEADLINE_EXCEEDED, StatusCode.UNAVAILABLE]:
        data = "grpc hangs going to restart docker service\n"
        with open(log_file, "a") as file:
            file.write(f"{current_time} {str(e.code())}\n")  # Convert error code to string before writing
            file.write(f"{current_time} {data}")
        sys.exit(1)
    else:
        with open(log_file, "a") as file:
            file.write(f"{current_time} Note Handled error\n")
            file.write(f"{current_time} Error: {str(e.code())} - {e.details()}\n")
            file.write(f"{current_time} Grpc Error Not Handled, Not restarting docker service\n")
# try:
#     req = requests.get('http://localhost:7000/utmc/detector/static', headers={"auth-licence": "ccT0F804bU8093N3900I5ff4Sfe49Ob58aS3b","auth-client": "LSCL"}, timeout=10)
#     print(req.text)
# except requests.exceptions.Timeout as e:
#     with open(log_file, "a") as file:
#         file.write(f"{current_time} {e}")
#     sys.exit(1)
# except Exception as e:
#     with open(log_file, "a") as file:
#         file.write(f"{current_time} Note Handled error\n")
#         file.write(f"{current_time} Error: {e}\n")
