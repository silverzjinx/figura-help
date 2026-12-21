-- for non arm stuff
--==============================================================================
-- setup
--==============================================================================

require("libs.GSAnimBlend")
local anims = require("libs.EZAnims")
fourArms = anims:addBBModel(animations.model)

animations.model.crouch:setBlendTime(0)
