git init
git sparse-checkout init --cone
git sparse-checkout set config.ini
git remote add origin git@github.com:ITSPE-India/itspe-fast.git
git fetch origin release
git checkout origin/release -- config.ini
