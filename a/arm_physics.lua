-- Safe arm movement for the current model hierarchy.
-- The model's named arm groups are root.RightArm and root.LeftArm.
-- Extra procedural arm/item code from the previous script referenced
-- nonexistent groups and caused Figura errors.

local root = models.model and models.model.root
local rightArm = root and root.RightArm
local leftArm = root and root.LeftArm

local function getArmRot(part)
    if part then
        return part:getOriginRot()
    end
    return vectors.vec3(0, 0, 0)
end

function events.render(delta, context)
    -- Keep the vanilla arms visible in first person only.
    local firstPerson = context == "FIRST_PERSON"
    vanilla_model.RIGHT_ARM:setVisible(firstPerson)
    vanilla_model.RIGHT_SLEEVE:setVisible(firstPerson)
    vanilla_model.LEFT_ARM:setVisible(firstPerson)
    vanilla_model.LEFT_SLEEVE:setVisible(firstPerson)

    -- If a group is missing, safely skip it rather than throwing an error.
    if rightArm then
        rightArm:setRot(getArmRot(vanilla_model.RIGHT_ARM))
    end

    if leftArm then
        leftArm:setRot(getArmRot(vanilla_model.LEFT_ARM))
    end
end
