@echo off
chcp 65001 >nul
python -m pip install -r requirements.txt
start "" http://127.0.0.1:5050
python app.py
