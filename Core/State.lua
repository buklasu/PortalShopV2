local _, ns = ...

local NOTICE_SECONDS = 12

local pending = false
local notice

function ns.TipsOnly()
  return ns.db.profile.tipsOnly == true
end

function ns.Changed()
  if pending then return end
  pending = true
  C_Timer.After(0, function()
    pending = false
    ns.addon:SendMessage(ns.CHANGED)
  end)
end

function ns.Notify(text, tone, seconds, action)
  if not text then
    notice = nil
  else
    seconds = seconds or NOTICE_SECONDS
    notice = { text = text, tone = tone or "info", expires = GetTime() + seconds, action = action }
    C_Timer.After(seconds + 0.1, ns.Changed)
  end
  ns.Changed()
end

function ns.CurrentNotice()
  if notice and GetTime() > notice.expires then notice = nil end
  return notice
end
