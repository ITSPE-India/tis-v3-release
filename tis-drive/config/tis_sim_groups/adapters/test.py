import pandas as pd
import xml.etree.ElementTree as ETree
import collections
import json

def return_edges_od_rou(sumo_updation_output_path=''):
    od2trips_filepath = f'{sumo_updation_output_path}/od2trips.cfg'
    """
    with open(od2trips_filepath, "r") as f:
        rd = f.read()
        line = rd.replace('od-amitran-files', 'tazrelation-files')
        f.close()

    with open(od2trips_filepath, "w") as f:
        f.write(line)
        f.close()
    cmd = f'/usr/local/bin/od2trips -c {od2trips_filepath}'
    os.system(cmd)

    cmd = f'/usr/local/bin/marouter -n {sumo_updation_output_path}/network0.xml -a {sumo_updation_output_path}/taz.add.xml -r {sumo_updation_output_path}/trips.xml  --output {sumo_updation_output_path}/Routes.Rou_od.xml -v true --log {sumo_updation_output_path}/log$
    os.system(cmd)
    
    txt=f'python {sumo_config}/tools/xml/xml2csv.py {sumo_updation_output_path}/Routes.Rou_od.xml'
    os.system(txt)
    """
    df_route=pd.read_csv(f'{sumo_updation_output_path}/Routes.Rou_od.csv',sep=';')
    df_od=pd.read_csv(f'{sumo_updation_output_path}/od.csv',sep=';')
    #find the od with max flow
    df_od=df_od[df_od.tazRelation_count == df_od.tazRelation_count.max()]
    edge=collections.defaultdict(list)
    #find the list of edges with probability.tazRelation_from;tazRelation_to
    df_route = df_route.reset_index() 
    #print(df_od['tazRelation_from'].iloc[0])
    for index, row in df_route.iterrows():
        #print(index, row)
        if str(df_od['tazRelation_from'].iloc[0])== str(row['vehicle_fromTaz']) and str(df_od['tazRelation_to'].iloc[0])==str(row['vehicle_toTaz']):
            #route_edges;route_probability
            print('f',str(df_od['tazRelation_from'].iloc[0]), 'ft', str(row['vehicle_fromTaz']), str(df_od['tazRelation_to'].iloc[0]), str(row['vehicle_toTaz']), str(row['route_edges']), row['route_probability'])
            for x in str(row['route_edges']).split(' '):
                edge[x].append(row['route_probability'])

    dominant_route_filepath = f'{sumo_updation_output_path}/dominantroute.json'
    with open(dominant_route_filepath, "w") as f:
        f.write(json.dumps(edge))
        f.close()
    print(f'dominant route output: {edge}')

#return_edges_od_rou('/usr/local/lib/python3.7/site-packages/algorithms/sumo_updation/Sumo_Files_base')

with open(f'/usr/local/lib/python3.7/site-packages/algorithms/sumo_updation/Sumo_Files/0.sumocfg', "r") as f:
    lines = f.readlines()
print(lines)
with open(f'/usr/local/lib/python3.7/site-packages/algorithms/sumo_updation/Sumo_Files//0.sumocfg', "w") as f:
    for line in lines:
        if not line.strip("\n").strip().startswith("<lateral-resolution"):
            f.write(line)
