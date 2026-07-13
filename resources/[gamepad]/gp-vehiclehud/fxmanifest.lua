fx_version 'cerulean'
game 'gta5'

name 'gp-vehiclehud'
description 'In-car HUD (speedometer, fuel, engine health, seatbelt, street + compass) that fades in when you sit in a vehicle, plus a standalone fuel & gas-station refuelling system'
version '0.1.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

shared_script 'config.lua'
client_script 'client.lua'
server_script 'server.lua'
