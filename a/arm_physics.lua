-- Figura arm movement for the current "model.bbmodel".
-- Uses the actual named groups in the model: root.RightArm and root.LeftArm.
-- No Blockbench animation is required.

local model = models.model
local root = model and model.root

local rightArm = root and root.RightArm
local leftArm = root and root.LeftArm

local function safeSetVisible(part, visible)
    if part then
        part:setVisible(visible)
    end
end

local function safeCopyArmRotation(target, source)
    if target and source then
        local rot = source:getOriginRot()
        if rot then
            target:setRot(rot)
        end
    end
end

function events.render(delta, context)
    -- Hide the vanilla arms in third person; show them in first person.
    local firstPerson = context == "FIRST_PERSON"

    safeSetVisible(vanilla_model.RIGHT_ARM, firstPerson)
    safeSetVisible(vanilla_model.RIGHT_SLEEVE, firstPerson)
    safeSetVisible(vanilla_model.LEFT_ARM, firstPerson)
    safeSetVisible(vanilla_model.LEFT_SLEEVE, firstPerson)

    -- Drive the avatar's named arms from the player's vanilla arm pose.
    safeCopyArmRotation(rightArm, vanilla_model.RIGHT_ARM)
    safeCopyArmRotation(leftArm, vanilla_model.LEFT_ARM)
end
