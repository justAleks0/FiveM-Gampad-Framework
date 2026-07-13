fx_version 'cerulean'
game 'gta5'

name 'pillbox_hospital'
description 'Clean walk-in interior for the Central LS Medical Center (re-activates the vanilla rc12b hospital, debris removed). By jobscraft.'
version '1.2.0'

this_is_a_map 'yes'

-- Interior archetype definitions for the streamed models (models under stream/
-- are auto-streamed; this registers the .ytyp so the interior archetypes exist)
data_file 'DLC_ITYP_REQUEST' 'stream/v_int_40.ytyp'

-- Swaps the destroyed/mission variants for the clean interior and places it
client_script 'ipl.lua'
