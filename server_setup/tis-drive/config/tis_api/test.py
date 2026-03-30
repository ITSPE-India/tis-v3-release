from mysql.connector import connect
from configparser import ConfigParser
import json

db = connect(
    host='192.168.0.118',
    user='root',
    password='itspe',
    database='htms',
    port=3306
)
cur = db.cursor()

cur.execute("SELECT id FROM user_login WHERE HistoricDate IS NULL")
users = cur.fetchall()

for user in users:
    uid = user[0]
    print(f"Updating user id {uid}")
    cur.execute("SELECT role_id, GROUP_CONCAT(module_id SEPARATOR ',') FROM mapping_user WHERE user_id='%s' GROUP BY user_id"%(uid))
    user_modules = cur.fetchall()
    # print(user_modules)
    for um in user_modules:
        rid = um[0]
        mid = um[1] if um[1] is not None else um[1]
        
        cur.execute("DELETE FROM htms_authentication_config WHERE UserID='%s'"%(uid))
        db.commit()
        
        cur.execute(f"SELECT `PageID`, RoleID, UserID, `status`, `list_view`, `add_view`, `edit_view`, `delete_view`, `additional_view` FROM htms_authentication_config WHERE RoleID={rid} AND UserID=0")
        pdata = cur.fetchall()
        if pdata is not None:
            cur.execute(f"INSERT INTO htms_authentication_config(`PageID`, `RoleID`, `UserID`, `status`, `list_view`, `add_view`, `edit_view`, `delete_view`, `additional_view`) SELECT `PageID`, RoleID, {uid}, `status`, `list_view`, `add_view`, `edit_view`, `delete_view`, `additional_view` FROM htms_authentication_config WHERE RoleID={rid} AND UserID=0")
            db.commit()
            break
        else:
            if mid is not None:
                cur.execute("SELECT id, AdditionalPageRef FROM htms_authentication WHERE Module IN (%s)"%(mid))
            else:
                cur.execute("SELECT id, AdditionalPageRef FROM htms_authentication")
            pages = cur.fetchall()
            query = "INSERT INTO htms_authentication_config(`PageID`, `RoleID`, `UserID`, `status`, `list_view`, `add_view`, `edit_view`, `delete_view`, `additional_view`) VALUES "
            
            for page in pages:
                pid = page[0]
                aref = page[1]
                aview = {}
                if aref is not None:
                    aref = json.loads(aref)
                    for dt in aref:
                        if 'key' in dt: aview[dt['key']] = '1'
                        
                aview = None if len(aview) == 0 else json.dumps(aview)
                query += f'({pid}, {rid}, {uid}, 1, 1, 1, 1, 1, \'{aview}\'),'
            query=query[:-1]

            cur.execute(query)
            db.commit()


cur.close()
db.close()
