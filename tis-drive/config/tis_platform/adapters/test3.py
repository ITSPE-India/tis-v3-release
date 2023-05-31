from watchdog.events import FileSystemEventHandler
import time
from watchdog.observers import Observer
import os
import copy

class ClosedFileHandler(FileSystemEventHandler):
    def __init__(self):
        self.closed_files = set()
        self.time_threshold = 5

    def on_modified(self, event):
        if event.is_directory:
            return None
        if '/Aggregate/' in event.src_path:
            current_time = time.time()
            #file_time = os.path.getmtime(event.src_path)
            #if current_time - file_time < self.time_threshold:
            self.closed_files.add(event.src_path)

if __name__ == "__main__":
    folder_path = '/data/vasd/upload/root/'
    event_handler = ClosedFileHandler()
    observer = Observer()
    observer.schedule(event_handler, folder_path+'/SPD001', recursive=True)
    observer.schedule(event_handler, folder_path+'/SPD002', recursive=True)
    observer.schedule(event_handler, folder_path+'/SPD003', recursive=True)
    observer.schedule(event_handler, folder_path+'/SPD004', recursive=True)
    observer.schedule(event_handler, folder_path+'/SPD005', recursive=True)
    observer.schedule(event_handler, folder_path+'/SPD007', recursive=True)
    observer.start()
    try:
        while True:
            if event_handler.closed_files:
                __cfl = copy.deepcopy(event_handler.closed_files)
                print(__cfl)
                for fl in event_handler.closed_files:
                   print(fl.replace('jpg','csv'), os.path.exists(fl.replace('jpg','csv')))
                   __cfl.add(fl.replace('jpg','csv'))
                print(__cfl)
                event_handler.closed_files = set()
            time.sleep(5)
    except KeyboardInterrupt:
        observer.stop()
    observer.join()
