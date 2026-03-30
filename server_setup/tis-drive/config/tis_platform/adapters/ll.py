import random
from datetime import datetime, timedelta
from mysql.connector import connect

def main():
    db = connect(
        host='tis_database',
        user='root',
        password='itspe',
        database='htms',
        port=3306
    )
    cur = db.cursor()
    cur.execute("SELECT SystemCodeNumber FROM utmc_transport_link_static WHERE SystemCodeNumber not in ('J001_L01', 'J001_L02', 'J001_L03', 'J002_L01', 'J002_L02', 'J002_L03', 'J002_L04')")
    links = cur.fetchall()
    print(links)
    chars = '0123456789ABCDEF'
    for link in links:
        scn = link[0]
        print(scn)
        profile_id = 'PROFILE_6'

        st = 1
        ref_time = datetime.strptime("2022-01-01 00:00:00", "%Y-%m-%d %H:%M:%S")
        et = 288
        while st <= et:
            flow = random.randint(0,100)
            speed = random.randint(0,100)
            tt = random.randint(0,100)
            color = f"#{''.join(random.sample(chars,6))}"
            congestion_percent = random.randint(0,100) / 100

            print(st)
            start_time = ref_time.strftime("%H:%M:%S")
            end_time = (ref_time + timedelta(seconds=300)).strftime("%H:%M:%S")
            print(start_time, end_time)
            query = f"INSERT INTO utmc_transport_link_profile_data(`ProfileID`, `SystemCodeNumber`, `StartTime`, `EndTime`, `CurrentFlow`, `AverageSpeed`, `LinkTravelTime`, `FlowInterval`, `CongestionPercent`, `Colour`, `Reality`) VALUES ('{profile_id}', '{scn}', '{start_time}', '{end_time}', '{flow}', '{speed}', '{tt}', 5, '{congestion_percent}', '{color}', 'ESTIMATED_CITY')"
            cur.execute(query)
            db.commit()
            
            ref_time = datetime.strptime("2022-01-01 00:00:00", "%Y-%m-%d %H:%M:%S") + timedelta(seconds=st*300)
            st = st+1

    cur.close()
    db.close()

main()
