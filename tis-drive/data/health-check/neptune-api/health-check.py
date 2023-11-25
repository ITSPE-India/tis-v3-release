import requests
import sys
import time

time.sleep(10)

def make_request(url):
    try:
        response = requests.get(url)

        # Check if the request was successful (status code 200)
        if response.status_code == 404:
            print(f"{response.status_code}")
        else:
            print("some bad response")
            sys.exit(1)
    except requests.RequestException as e:
       print(f"{e}")
       sys.exit(1)

# Example usage
web = 'http://localhost:8000'
mysql_transit = 'http://localhost:8001'
mysql_htms = 'http://localhost:8002'
psql = 'http://localhost:8003'

make_request(web)
make_request(mysql_transit)
make_request(mysql_htms)
make_request(psql)
