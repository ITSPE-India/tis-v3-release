from autogen.common.authentication_pb2 import AuthRequest
from autogen.utmc.requests_pb2 import DataReadReq
from autogen.common.requests_pb2 import PageData
from autogen.utmc.detector_pb2_grpc import DetectorStub
from autogen.utmc.detector_pb2 import PutDynamicReq, DynamicData
from grpc import insecure_channel
from google.protobuf.timestamp_pb2 import Timestamp
from datetime import datetime, timedelta
from configparser import ConfigParser


# Connection to API
channel = insecure_channel("tis_api_api:50051")
#channel = insecure_channel("10.105.104.130:50051")
#channel = insecure_channel("10.105.104.103:50051")
#channel = insecure_channel("10.0.5.25:50051")
#channel = insecure_channel("localhost:50051")

from autogen.utmc.traffic_signal_pb2_grpc import TrafficSignalStub

stub = DetectorStub(channel)
creds = [
    ("auth-licence", "ccT0F804bU8093N3900I5ff4Sfe49Ob58aS3b"),
    ("auth-client", "LSCL"),
]

to_date = Timestamp()
from_date = Timestamp()

to_date.FromDatetime(datetime.now())
from_date.FromDatetime(datetime(1900, 1, 1))


res = stub.GetStatic(
    DataReadReq(to_date=to_date, from_date=from_date, system_code_number=[]),
    metadata=creds,
)  #
print(res)

ts_stub = TrafficSignalStub(channel)
details = ts_stub.GetStatic(
    DataReadReq(
        system_code_number=[],
        page=PageData(
            page_len=900,
        ),
        history=False,
    ),
    metadata=creds
)
print(details)
