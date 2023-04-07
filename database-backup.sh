#!/bin/bash
#----------------------------------------
# Want to do befor execute script
#----------------------------------------
# 1. Enable log-bin in mysql server and restart mysql 
# 2. edit the Backup path to desired path
#----------------------------------------


#----------------------------------------
# OPTIONS
#----------------------------------------
USER='root'       # MySQL User
PASSWORD='itspe' # MySQL Password
DAYS_TO_KEEP=15    # 0 to keep forever
GZIP=1            # 1 = Compress
BACKUP_PATH='/opt/mysql-dump/biharshariff-atcs'
BIN_LOG_PATH='/var/log/mysql'
#----------------------------------------




# Create the backup folder
if [ ! -d $BACKUP_PATH ]; then
  mkdir -p $BACKUP_PATH
  chown -R mysql:root $BACKUP_PATH
fi

# Get list of database names
databases=`mysql -u $USER -p$PASSWORD -e "SHOW DATABASES;" | tr -d "|" | grep -v Database`

for db in $databases; do
        if [ $db == 'information_schema' ] || [ $db == 'performance_schema' ] || [ $db == 'mysql' ] || [ $db == 'sys' ]; then
            echo "Skipping database: $db"
            continue
        fi

        date=$(date -I)

        if ls $BACKUP_PATH/*sql.gz >/dev/null 2>&1; then
          echo "creating incrimental backup"
          last_bin_file=$(ls -lrt /var/log/mysql | grep "mysql-bin" | tail -n 1 | awk '{print $9}')
          mysql -u root -p$PASSWORD -e "FLUSH BINARY LOGS;"
          mysqlbinlog $BIN_LOG_PATH/$last_bin_file > $BACKUP_PATH/$date-$db.sql
          gzip $BACKUP_PATH/$date-$db.sql
        else
          echo "Backing up database: $db with compression"
          mysqldump --flush-logs -u $USER -p$PASSWORD --databases $db | gzip -c > $BACKUP_PATH/$date-$db.sql.gz
        fi
done

# Delete old backups
if [ "$DAYS_TO_KEEP" -gt 0 ] ; then
  echo "Deleting backups older than $DAYS_TO_KEEP days"
  find $BACKUP_PATH/* -mtime +$DAYS_TO_KEEP -exec rm {} \;
fi
