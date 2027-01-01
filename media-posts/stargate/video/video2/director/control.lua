-- Plays the scene of one clip of clips.lua (picked by clip.lua, written by record.sh).
---@type string
local CLIP_NAME = require("clip")
require(require("clips")[CLIP_NAME].scene)
