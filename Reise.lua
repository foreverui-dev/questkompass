-- Questkompass: unterwegs schneller ans Ziel. Abgabe-Reihenfolge, Flugmeister- und Ruhestein-Hinweis,
-- Ankunftszeit aus deinem gelernten Tempo und der Hörkompass (Töne zeigen die Richtung zum Fokus).
local _, QK = ...
local R = QK:Modul("Reise")
local L = QK.L

QK.STANDARD.flugHinweis = true       -- bekannter Flugpunkt im Tooltip der Quest
QK.STANDARD.ruhesteinHinweis = false -- Chat: „Ruhestein lohnt sich: 4 Abgaben in …“ (leise ab Werk)
QK.STANDARD.hoerKompass = false      -- Richtungstöne zum Fokus
QK.STANDARD.entfernungAnsage = false -- Entfernung zum Fokus ansagen (Vorlesen)

---------------------------------------------------------------------------
-- Tempo lernen (für die Ankunftszeit auch im Stehen)
---------------------------------------------------------------------------
function R:TempoMessen()
  local t = QK.Zahl(GetUnitSpeed and GetUnitSpeed("player"))
  if not t or t <= 0 then return end
  QK.char.tempo = QK.char.tempo or {}
  local art = (IsMounted and IsMounted()) and "reit" or "lauf"
  local alt = QK.char.tempo[art]
  QK.char.tempo[art] = alt and (alt * 0.9 + t * 0.1) or t
end

---------------------------------------------------------------------------
-- Abgabe-Reihenfolge: nur fertige Quests, kürzester Weg
---------------------------------------------------------------------------
function R:Abgaben()
  local fertig = 0
  for _, q in ipairs(QK.Compat:Questlog()) do if q.fertig then fertig = fertig + 1 end end
  if fertig == 0 then QK:Meldung(L"Keine fertigen Quests zum Abgeben.") return end
  QK.Navigation:RoutePlanen(true)
end

---------------------------------------------------------------------------
-- Flugmeister: bekannte Flugpunkte merken
---------------------------------------------------------------------------
local function Flugpunkte()
  local f = QK.Text(UnitFactionGroup and UnitFactionGroup("player")) or "?"
  QK.root.flug = QK.root.flug or {}
  QK.root.flug[f] = QK.root.flug[f] or {}
  return QK.root.flug[f]
end

function R:FlugpunkteLernen()
  local liste = Flugpunkte()
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and GetTaxiMapID then
    local ok, knoten = pcall(C_TaxiMap.GetAllTaxiNodes, GetTaxiMapID())
    if ok and type(knoten) == "table" then
      for _, k in ipairs(knoten) do
        local name = QK.Text(k.name)
        local zustand = QK.Zahl(k.state)
        -- 0 = aktuell, 1 = erreichbar (Enum.FlightPathState)
        if name and (zustand == 0 or zustand == 1) then liste[name] = true end
      end
      return
    end
  end
  for i = 1, (QK.Zahl(NumTaxiNodes and NumTaxiNodes()) or 0) do
    local name = QK.Text(TaxiNodeName(i))
    local typ = QK.Text(TaxiNodeGetType and TaxiNodeGetType(i))
    if name and (typ == "CURRENT" or typ == "REACHABLE") then liste[name] = true end
  end
end

-- Bekannter Flugpunkt in einem Gebiet (Name wie „Seenhain, Rotkammgebirge“)
function R:Flugpunkt(gebiet)
  if not gebiet or gebiet == "" then return nil end
  local treffer
  for name in pairs(Flugpunkte()) do
    if name:find(gebiet, 1, true) and (not treffer or name < treffer) then treffer = name end
  end
  return treffer
end

---------------------------------------------------------------------------
-- Ruhestein: lohnt er sich für die Abgaben?
---------------------------------------------------------------------------
function R:Gebunden()
  QK.char.ruhestein = { ort = QK.Text(GetBindLocation and GetBindLocation()), zone = QK.Text(GetRealZoneText and GetRealZoneText()) }
end

function R:Ruhestein()
  local r = QK.char.ruhestein
  if not r or not r.zone then return nil end
  local hier = QK.Text(GetRealZoneText and GetRealZoneText())
  if hier == r.zone then return nil end
  local n = 0
  for _, q in ipairs(QK.Compat:Questlog()) do
    local gebiet = q.gebiet and QK:GebietName(q.gebiet)
    if q.fertig and (gebiet == r.zone or q.zone == r.zone) then n = n + 1 end
  end
  if n == 0 then return nil end
  return n, r.ort or r.zone, r.zone
end

local gemeldetBei = 0
function R:RuhesteinPruefen()
  if not QK.db.ruhesteinHinweis then return end
  local n, ort = self:Ruhestein()
  if n and n >= 3 and n > gemeldetBei then
    gemeldetBei = n
    QK:Meldung(L"Ruhestein lohnt sich: %d fertige Quests warten in %s.", n, ort)
  elseif not n then
    gemeldetBei = 0
  end
end

---------------------------------------------------------------------------
-- Hörkompass: links, rechts oder geradeaus als Ton, schneller je näher
---------------------------------------------------------------------------
local TON = {
  vorne = (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175,
  links = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856,
  rechts = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) or 857,
}
R.TON = TON

-- Richtung als Wort: winkel im Uhrzeigersinn relativ zur Blickrichtung
function R.Seite(winkel)
  local w = winkel % (2 * math.pi)
  if w > math.pi then w = w - 2 * math.pi end
  if math.abs(w) < 0.35 then return "vorne" end
  return w > 0 and "rechts" or "links"
end

-- Winkel und Entfernung zum Fokus (eigener Wegpunkt zuerst)
local function FokusRichtung()
  local wp = QK.Navigation and QK.Navigation:WegpunktHier()
  if wp then
    local x, y = QK.Navigation:WegpunktHier()
    return QK.Kompass:RichtungZuPunkt(x, y)
  end
  local id = QK.Compat:Fokus()
  if id then return QK.Kompass:Richtung(id) end
end

local naechster, letzteSeite = 0, nil
function R:Hoeren(jetzt)
  if not QK.db.hoerKompass or (InCombatLockdown and InCombatLockdown()) then return end
  if jetzt < naechster then return end
  QK.Kompass:Auffrischen(jetzt)
  local winkel, d = FokusRichtung()
  if not winkel or not d then naechster = jetzt + 3 return end
  if d < 8 then naechster = jetzt + 5 return end
  local seite = R.Seite(winkel)
  pcall(PlaySound, TON[seite], "Master")
  if seite ~= letzteSeite and QK.db.vorlesen then
    QK:Sprechen(({ vorne = L"geradeaus", links = L"links", rechts = L"rechts" })[seite])
  end
  letzteSeite = seite
  naechster = jetzt + math.max(0.4, math.min(2.5, d / 60))
end

function R:HoerkompassUmschalten()
  QK.db.hoerKompass = not QK.db.hoerKompass
  QK:Meldung(QK.db.hoerKompass and L"Hörkompass an: Töne zeigen die Richtung zur Fokus-Quest." or L"Hörkompass aus.")
end

-- Entfernungsansage: sagt beim Näherkommen 200, 100 und 50 Meter an
local STUFEN = { 200, 100, 50, 20 }
local letzteStufe
function R:Ansagen(jetzt)
  if not (QK.db.entfernungAnsage and QK.db.vorlesen) then return end
  local _, d = FokusRichtung()
  if not d then letzteStufe = nil return end
  local m = d * 0.9144
  local stufe
  for _, s in ipairs(STUFEN) do if m <= s then stufe = s end end
  if stufe and letzteStufe and stufe < letzteStufe then QK:Sprechen((L"noch %d Meter"):format(stufe)) end
  letzteStufe = stufe or 1e9
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
function R:Start()
  local uhr, takt = CreateFrame("Frame"), 0
  uhr:SetScript("OnUpdate", function(_, el)
    takt = takt + (el or 0)
    if takt < 0.2 then return end
    takt = 0
    local jetzt = GetTime()
    QK:Sicher("Tempo", R.TempoMessen, R)
    QK:Sicher("Hörkompass", R.Hoeren, R, jetzt)
    QK:Sicher("Ansage", R.Ansagen, R, jetzt)
  end)
  QK:Ereignis("TAXIMAP_OPENED", function() QK:Sicher("Flugpunkte", R.FlugpunkteLernen, R) end)
  QK:Ereignis("HEARTHSTONE_BOUND", function() R:Gebunden() end)
  QK:Ereignis("PLAYER_ENTERING_WORLD", function()
    if not QK.char.ruhestein and GetBindLocation then
      QK.char.ruhestein = { ort = QK.Text(GetBindLocation()) }
    end
  end)
  local geplant = false
  QK:Ereignis("QUEST_LOG_UPDATE", function()
    if geplant then return end
    geplant = true
    C_Timer.After(1, function() geplant = false; QK:Sicher("Ruhestein", R.RuhesteinPruefen, R) end)
  end)
  QK:Haken("listentipp", function(tooltip, q)
    if not QK.db.flugHinweis then return end
    local gebiet = q.gebiet and QK:GebietName(q.gebiet) or q.zone
    if gebiet and gebiet ~= QK.Text(GetRealZoneText and GetRealZoneText()) then
      local f = R:Flugpunkt(gebiet)
      if f then tooltip:AddDoubleLine(L"Flugpunkt", f, 0.6, 0.6, 0.6, 0.85, 0.85, 0.85) end
    end
  end)
  QK:Haken("menue", function(q)
    if q.fertig then return { { L"Alle Abgaben planen (kürzester Weg)", function() R:Abgaben() end } } end
  end)
end

QK:Befehl({ "abgaben", "turnins" }, function() R:Abgaben() end, L"/qk abgaben – fertige Quests auf dem kürzesten Weg abgeben")
QK:Befehl({ "ruhestein", "hearth" }, function()
  local n, ort = R:Ruhestein()
  if n then QK:Meldung(L"Ruhestein: %d fertige Quests warten in %s.", n, ort)
  else QK:Meldung(L"Der Ruhestein bringt gerade keine Abgaben.") end
end, L"/qk ruhestein – lohnt sich der Ruhestein für deine Abgaben?")
QK:Befehl({ "hoerkompass", "audiocompass" }, function() R:HoerkompassUmschalten() end, L"/qk hoerkompass – Richtungstöne zur Fokus-Quest")
QK.tasten.hoerkompass = function() R:HoerkompassUmschalten() end
QK.tasten.abgaben = function() R:Abgaben() end
