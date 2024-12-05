from fastapi import APIRouter, Request, Response, Query, File, UploadFile, HTTPException

from itspelogger import Logger
from itspe_utils.helpers.redis_conn import RedisConnection
from redis.cluster import RedisCluster,ClusterNode
from configparser import ConfigParser
import zstandard


logger = Logger(__name__)

conf = ConfigParser()
conf.read("config.ini")

rco = RedisConnection('config.ini')
redis_conn = rco.get_connection()
redis_subscriber = redis_conn.pubsub()
redis_conn.config_set('notify-keyspace-events', 'KEA')
redis_host = conf.get('REDIS', 'host')
redis_port = conf.get('REDIS', 'port')
is_cluster = conf.getint('REDIS', 'is_cluster', fallback=0)
redis_nodes = []
if is_cluster == 1:
    rhost = redis_host.split(',')
    rport = redis_port.split(',')
    for i in range(len(rhost)):
        redis_nodes.append(ClusterNode(rhost[i], int(rport[i])))

out=[]
garage_id=''
print(redis_conn.get(f'tis/gps_live_data/all/0'))
try:
    if garage_id is None or garage_id == '':
        segments = redis_conn.get('tis/gps_live_data_segments/all')
        if segments is not None:
            print(segments)
            retrieved_segments = [redis_conn.get(f'tis/gps_live_data/all/{i}') for i in range(int(segments.decode()))]
            print(retrieved_segments)
            if retrieved_segments is not None:
                reconstructed_data = b''.join(retrieved_segments)
                decompressed_data = zstandard.decompress(reconstructed_data)
                out = decompressed_data.decode('utf-8')
    else:
        garage_id = garage_id.split(',')
        segment_keys = [f'tis/gps_live_data_segments/{d}' for d in garage_id]
        if is_cluster == 0:
            depot_wise_segment_counts = redis_conn.mget(segment_keys)
        else:
            depot_wise_segment_counts = fetch_keys_matching_pattern(redis_nodes, segment_keys)
        
        retrieved_segments = []
        for s in range(len(segment_keys)):
            garage_id = segment_keys[s].split('/')[-1]
            depot_segments = depot_wise_segment_counts[s]
            if depot_segments is not None:
                __rsegments = [redis_conn.get(f'tis/gps_live_data/{garage_id}/{i}') for i in range(int(depot_segments.decode()))]
                reconstructed_data = b''.join(__rsegments)
                decompressed_data = zstandard.decompress(reconstructed_data)
                out += json.loads(decompressed_data.decode('utf-8'))
        out = json.dumps(out)
except Exception as ex:
    import traceback
    logger.error(f'error: {ex} | traceback: {traceback.format_exc()}')
    raise HTTPException(status_code=404, detail=f"error {ex}")
print(out)
