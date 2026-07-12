fx_version 'cerulean'
game 'gta5'

name 'gp-phone'
description 'Controller-first smartphone: press D-pad Up, navigate with the D-pad. Messages, contacts, bank and settings — no mouse.'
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
