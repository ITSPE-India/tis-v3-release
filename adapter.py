import requests
import json
from mysql.connector import connect
from configparser import ConfigParser
import os, sys

BASE_PATH = sys.argv[1]
configfile = f"{BASE_PATH}/config.ini"
parser = ConfigParser()
parser.read(configfile)

tis_api_url = parser.get('ALERTS', 'tis_api_url')

cong_threshold = float(parser.get('ALERTS', 'cong_threshold', fallback=0.6))
cache = f"{BASE_PATH}/{parser.get('ALERTS', 'cache', fallback='cache_cong.json')}"

if not os.path.exists(cache):
    f = open(cache, "w")
    f.close()

f = open(cache, 'r')
current_alerts = f.read()
current_alerts = {} if current_alerts == '' else json.loads(current_alerts)

db = connect(
    user=parser.get("ALERTS", "db_username"),
    password=parser.get("ALERTS", "db_pass"),
    host=parser.get("ALERTS", "db_host"),
    database=parser.get("ALERTS", "db_name"),
    port=int(parser.get("ALERTS", "db_port")),
)
cur = db.cursor(dictionary=True)

try:
    cur.execute("SELECT utmc_transport_link_data_dynamic.SystemCodeNumber, DegreeOfSaturation, utmc_transport_link_static.ShortDescription, utmc_traffic_signal_static.ShortDescription as SignalName FROM utmc_transport_link_data_dynamic INNER JOIN utmc_transport_link_static ON utmc_transport_link_static.SystemCodeNumber = utmc_transport_link_data_dynamic.SystemCodeNumber INNER JOIN utmc_traffic_signal_static ON utmc_traffic_signal_static.SystemCodeNumber = utmc_transport_link_static.TransportLinkReference WHERE utmc_transport_link_data_dynamic.HistoricDate IS NULL AND utmc_transport_link_data_dynamic.Reality='Real' AND utmc_transport_link_data_dynamic.DegreeOfSaturation IS NOT NULL")
    linkdata = cur.fetchall()

    # print(linkdata)
    # print(current_alerts)

    for ld in linkdata:
        dos = float(ld['DegreeOfSaturation'])
        scn = ld['SystemCodeNumber']
        if dos >= cong_threshold:
            if scn not in current_alerts:
                name = ld['ShortDescription']
                junc_name = ld['SignalName']

                payload = json.dumps({
                    "system_code_number": scn,
                    "comment": f'High Congestion ({round(dos,2)}) detected in {junc_name}: {name}',
                    "object_type_id": 1,
                    "type_id": 4,
                    "priority": 3,
                    "status": 1
                })
                headers = {
                    'auth-licence': 'ccT0F804bU8093N3900I5ff4Sfe49Ob58aS3b',
                    'auth-client': 'LSCL',
                    'Content-Type': 'application/json'
                }

                url = f"{tis_api_url}/utmc/alert/create/static"
                response = requests.request("PUT", url, headers=headers, data=payload)
                res = json.loads(response.text)
                print(scn, res, 'created alert')
                if 'id' in res:
                    current_alerts[scn] = res['id']
        else:
            if scn in current_alerts:
                aid = int(current_alerts[scn])
                payload = json.dumps({
                    "id": aid,
                    "status": 0
                })
                headers = {
                    'auth-licence': 'ccT0F804bU8093N3900I5ff4Sfe49Ob58aS3b',
                    'auth-client': 'LSCL',
                    'Content-Type': 'application/json'
                }

                url = f"{tis_api_url}/utmc/alert/{aid}/static"
                response = requests.request("PUT", url, headers=headers, data=payload)
                res = json.loads(response.text)
                print(scn, res, 'closed alert')

                del current_alerts[scn]

    f = open(cache, "w")
    f.write(json.dumps(current_alerts))
    f.close()
except Exception as e:
    print(e)
finally:
    cur.close()
    db.close()

