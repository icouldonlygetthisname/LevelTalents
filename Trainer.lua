local _, ns = ...

-- Marks class trainer spells for this class's build: green to buy, orange for
-- optional and grey for not needed, using ns.TrainerSkips. Display only: it never
-- trains or blocks anything. Works on every character, enabled or not.

local KINDS = {
    buy = { color = "40ff40", label = "Buy" },
    maybe = { color = "ff9933", label = "Optional" },
    skip = { color = "909090", label = "Not needed" },
}

local byName
local function SkipList()
    if byName == nil then
        byName = false
        local list = ns.TrainerSkips and ns.TrainerSkips[select(2, UnitClass("player"))]
        if list then
            byName = {}
            for _, entry in ipairs(list) do
                local name = entry[1]
                byName[name] = byName[name] or {}
                table.insert(byName[name], entry)
            end
        end
    end
    return byName
end

local function IsClassTrainer()
    if IsTradeskillTrainer and IsTradeskillTrainer() then return false end
    return not (C_Trainer and Enum.TrainerType and C_Trainer.GetTrainerType() == Enum.TrainerType.Pet)
end

-- How the build rates a trainer line: kind, the list entry (nil for buy) and
-- the service type. Lines are matched by name and the level the trainer asks for.
local function Rate(index)
    local list = SkipList()
    if not list then return end
    local name, serviceType, _, reqLevel = GetTrainerServiceInfo(index)
    if not name then return end
    local level = tonumber(reqLevel) or 0
    for _, entry in ipairs(list[name] or {}) do
        if level >= entry[2] and KINDS[entry[3]] then return entry[3], entry, serviceType end
    end
    return "buy", nil, serviceType
end

local function DecorateButton(button, elementData)
    elementData = elementData and (elementData.data or elementData)
    if not elementData or not elementData.skillIndex or not IsClassTrainer() then return end
    local kindName, entry, serviceType = Rate(elementData.skillIndex)
    -- Known spells keep their text, unavailable ones keep their level requirement.
    if not kindName or serviceType ~= "available" then return end
    local kind = KINDS[kindName]
    local name = GetTrainerServiceInfo(elementData.skillIndex)
    button.name:SetText(("|cff%s%s|r"):format(kind.color, name))
    -- Spells to buy keep the trainer's requirement line; the others show why.
    if entry then
        button.subText:SetText(("|cff%s%s: %s|r"):format(kind.color, kind.label, entry[4]))
    end
end

local function Money(copper)
    if GetMoneyString then return GetMoneyString(copper, true) end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function Summarize()
    if not SkipList() or not IsClassTrainer() then return end
    local totals = { buy = { 0, 0 }, maybe = { 0, 0 }, skip = { 0, 0 } }
    for index = 1, GetNumTrainerServices() do
        local kindName, _, serviceType = Rate(index)
        if kindName and serviceType == "available" then
            local t = totals[kindName]
            t[1] = t[1] + 1
            t[2] = t[2] + (GetTrainerServiceCost(index) or 0)
        end
    end
    local parts = {}
    for _, kindName in ipairs({ "buy", "maybe", "skip" }) do
        local t = totals[kindName]
        if t[1] > 0 then
            parts[#parts + 1] = ("|cff%s%s %d|r (%s)"):format(KINDS[kindName].color, KINDS[kindName].label, t[1],
                Money(t[2]))
        end
    end
    if #parts > 0 then
        print("|cff33ff99Level Talents|r: " .. table.concat(parts, ", ") .. ".")
    end
end

local hooked = false
local function Hook()
    if hooked or not ClassTrainerFrame_InitServiceButton then return end
    hooked = true
    hooksecurefunc("ClassTrainerFrame_InitServiceButton", DecorateButton)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("TRAINER_SHOW")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == "Blizzard_TrainerUI" then Hook() end
    else
        Hook()
        -- The list can still be empty when the trainer opens.
        C_Timer.After(0.5, Summarize)
    end
end)
