import pyinotify
import os

def on_new_file(file_path):
    print(file_path.replace('jpg','csv'), os.path.exists(file_path.replace('jpg','csv')))
    print(f'New file detected: {file_path}')

class NewFileHandler(pyinotify.ProcessEvent):
    def __init__(self, callback):
        self.callback = callback

    def process_IN_CLOSE_WRITE(self, event):
        if event.dir:
            return
        self.callback(event.pathname)

if __name__ == "__main__":
    #folder_path = '/data/vasd/upload/root/SPD001/21-01-2023/Aggregate'
    folder_path = '/data/vasd/upload/root'
    event_handler = NewFileHandler(on_new_file)
    wm = pyinotify.WatchManager()
    notifier = pyinotify.Notifier(wm, event_handler)
    wm.add_watch(folder_path, pyinotify.ALL_EVENTS, rec=True)
    notifier.loop()
