-- Questkompass: Anbindung an das ForeverUI-Addon (Hub), wenn es installiert ist.
-- Meldet Questkompass mit Kurzinfo an und legt einen Baustein „Quests“ in die Infoleiste.
-- Die Akzentfarbe übernimmt ForeverUIPlugin.lua. Ohne ForeverUI passiert hier nichts.
local _, QK = ...
local V = QK:Modul("Verbund")
local L = QK.L

-- Kurzinfo für die Kachel und die Infoleiste: „5 Quests, 2 fertig“
function V:Kurzinfo()
  local log = QK.Compat:Questlog()
  local fertig = 0
  for _, q in ipairs(log) do if q.fertig then fertig = fertig + 1 end end
  local t = (L"%d Quests, %d fertig"):format(#log, fertig)
  local g, a = QK.Guides and QK.Guides:Aktiv()
  if g then t = t .. " · " .. (L"Guide %d/%d"):format(a.schritt, #g.schritte) end
  return t
end

function V:Hub() return type(_G.ForeverUI) == "table" and _G.ForeverUI or nil end

function V:Anmelden()
  local daten = {
    id = "questkompass", titel = "Questkompass", version = QK.version,
    oeffnen = function() QK.Gebiet:Umschalten() end,
    einstellungenOeffnen = function() QK.Assistent:Oeffnen(QK.SEITE_EINSTELLUNGEN, true) end,
    info = function() return V:Kurzinfo() end,
  }
  local hub = self:Hub()
  if hub and hub.Anmelden then
    pcall(hub.Anmelden, hub, daten)
  else
    _G.ForeverUIAnmeldungen = _G.ForeverUIAnmeldungen or {}
    table.insert(_G.ForeverUIAnmeldungen, daten)
  end
end

-- Baustein „Quests“ in der Infoleiste des Hubs
function V:Infoleiste()
  local hub = self:Hub()
  local I = hub and hub.Infoleiste
  if not (I and type(I.BAUSTEINE) == "table") then return false end
  for _, b in ipairs(I.BAUSTEINE) do if b.id == "questkompass" then return true end end
  table.insert(I.BAUSTEINE, {
    id = "questkompass", name = "Quests",
    wert = function() return V:Kurzinfo() end,
    klick = function() QK.Gebiet:Umschalten() end,
  })
  return true
end

function V:Start()
  self:Anmelden()
  C_Timer.After(2, function()
    if V:Hub() then QK:Sicher("ForeverUI", V.Infoleiste, V) end
  end)
end
