-- Alerts: a sound, the taskbar flash and a raid-warning style message, each optional.
local _, ns = ...
local Alerts = {}
ns.Alerts = Alerts

local last = 0

-- kind: "deal" (something to buy), "info"
function Alerts.Notify(text, kind)
    local s = ns.db and ns.db.settings or {}
    if kind == "deal" then
        local now = GetTime()
        if now - last < 2 then return end  -- a burst of finds is one alert
        last = now
        if s.sound and SOUNDKIT then
            PlaySound(SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK or 8959, "Master")
        end
        if s.flash and FlashClientIcon then FlashClientIcon() end
        if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            RaidNotice_AddMessage(RaidWarningFrame, "|cffffd700GoldMaster|r: " .. text, ChatTypeInfo["RAID_WARNING"])
        end
    end
    ns.print(text)
end
