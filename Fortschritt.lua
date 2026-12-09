-- Questkompass: Fortschritt. Tagesplan, Spielzeit-Planer, Stufen-Zeitleiste, Ruf-Ziele, fertige Gebiete,
-- Wochenrückblick, Twinks im Gebiet, Post-Hinweis und Abenteuer-Statistik. Reiter „Fortschritt“ im Questbuch.
local _, QK = ...
local F = QK:Modul("Fortschritt")
local L = QK.L

QK.STANDARD.tagesplan = false        -- Tagesplan beim ersten Einloggen des Tages im Chat
QK.STANDARD.gebietFertig = false     -- Meldung, wenn ein Gebiet ganz erledigt ist
QK.STANDARD.postHinweis = false      -- am Briefkasten: was deine Twinks brauchen

local function Schluessel() return QK.Twinks and QK.Twinks.Schluessel() or (UnitName("player") or "?") end

---------------------------------------------------------------------------
-- Tagesplan und Spielzeit
---------------------------------------------------------------------------
function F:Tagesplan()
  local ziel = (QK.db.tagesziel and QK.db.tagesziel > 0) and QK.db.tagesziel or 8
  local heute = QK.Extras and QK.Extras:Heute() or 0
  local rest = math.max(0, ziel - heute)
  local gebiet = QK:AktuellesGebiet()
  local name = gebiet and QK:GebietName(gebiet)
  local fertig, offen, taeglich = 0, 0, 0
  for _, q in ipairs(QK.Compat:Questlog()) do
    if q.fertig then fertig = fertig + 1 else offen = offen + 1 end
    if q.haeufigkeit == 1 or q.haeufigkeit == "daily" then taeglich = taeglich + 1 end
  end
  local t = { (L"Heute: %d von %d Quests geschafft"):format(heute, ziel) }
  if rest > 0 then t[#t + 1] = (L"noch %d"):format(rest) end
  if fertig > 0 then t[#t + 1] = (L"%d warten aufs Abgeben"):format(fertig) end
  if name then t[#t + 1] = (L"%d offen, Gebiet %s"):format(offen, name) end
  if taeglich > 0 then t[#t + 1] = (L"%d tägliche"):format(taeglich) end
  local stufe = QK.Zahl(UnitLevel("player")) or 1
  local schnitt = QK.Planer and QK.Planer:Schnitt() or 0
  local fehlt = (QK.Zahl(UnitXPMax("player")) or 0) - (QK.Zahl(UnitXP("player")) or 0)
  if schnitt > 0 and fehlt > 0 then
    t[#t + 1] = (L"etwa %d Quests bis Stufe %d"):format(math.ceil(fehlt / schnitt), stufe + 1)
  end
  return table.concat(t, ", ") .. "."
end

function F:TagesplanMelden(immer)
  local tag = date("%Y-%m-%d")
  if not immer and (not QK.db.tagesplan or QK.char.tagesplanTag == tag) then return end
  QK.char.tagesplanTag = tag
  QK:Meldung(self:Tagesplan())
end

-- Was passt in die restliche Spielzeit (Minuten)?
function F:Spielzeit(minuten)
  minuten = tonumber(minuten)
  if not minuten or minuten <= 0 then return nil end
  local sek = minuten * 60
  local kandidaten = {}
  for _, q in ipairs(QK.Compat:Questlog()) do
    local d = QK.Kompass:Entfernung(q.id)
    local tempo = QK:Tempo() or 7
    local weg = d and d / tempo or 120
    local rest = (QK.Lernen and QK.Lernen:QuestRest(q)) or (q.fertig and 0) or 300
    kandidaten[#kandidaten + 1] = { q = q, dauer = weg + rest + 30 }
  end
  table.sort(kandidaten, function(a, b) return a.dauer < b.dauer end)
  local passt, summe = {}, 0
  for _, k in ipairs(kandidaten) do
    if summe + k.dauer <= sek then passt[#passt + 1] = k.q.titel; summe = summe + k.dauer end
  end
  QK.char.sitzungsziel = { bis = time() + sek, quests = #passt }
  return passt, summe
end

function F:SpielzeitMelden(minuten)
  local passt = self:Spielzeit(minuten)
  if not passt then QK:Meldung(L"/qk zeit 30 – wie viele Minuten hast du noch?") return end
  if #passt == 0 then QK:Meldung(L"In %d Minuten wird wohl keine Quest fertig. Vielleicht Abgaben?", minuten) return end
  QK:Meldung(L"In %d Minuten schaffst du etwa: %s", tonumber(minuten), table.concat(passt, ", "))
end

---------------------------------------------------------------------------
-- Stufen-Zeitleiste (kontoweit)
---------------------------------------------------------------------------
local function Zeitleiste()
  QK.root.zeitleiste = QK.root.zeitleiste or {}
  local key = Schluessel()
  QK.root.zeitleiste[key] = QK.root.zeitleiste[key] or {}
  return QK.root.zeitleiste[key]
end

function F:StufeErreicht(stufe)
  stufe = tonumber(stufe) or QK.Zahl(UnitLevel("player"))
  if not stufe then return end
  Zeitleiste()[stufe] = time()
end

function F:ZeitleisteZeilen()
  local z = Zeitleiste()
  local stufen = {}
  for s in pairs(z) do stufen[#stufen + 1] = s end
  table.sort(stufen)
  local zeilen = {}
  for i, s in ipairs(stufen) do
    local dauer = i > 1 and (z[s] - z[stufen[i - 1]]) or nil
    zeilen[#zeilen + 1] = { stufe = s, zeit = z[s], dauer = dauer }
  end
  return zeilen
end

---------------------------------------------------------------------------
-- Ruf-Ziele
---------------------------------------------------------------------------
function F:RufZiele()
  local liste = {}
  if not (QK.Planer and GetFactionInfoByID) then return liste end
  for _, r in ipairs(QK.Planer:Ruf()) do
    local ok, name, _, standing, unten, oben, wert = pcall(GetFactionInfoByID, r.fraktion)
    if ok and name and oben and wert then
      local fehlt = oben - wert
      local naechste = _G["FACTION_STANDING_LABEL" .. ((standing or 4) + 1)]
      liste[#liste + 1] = { name = QK.Text(name) or QK:FraktionName(r.fraktion), fehlt = fehlt, naechste = naechste,
        bringt = r.bereit + r.offen, reicht = (r.bereit + r.offen) >= fehlt }
    end
  end
  return liste
end

---------------------------------------------------------------------------
-- Gebiet abgeschlossen
---------------------------------------------------------------------------
function F:GebietPruefen()
  local gebiet = QK:AktuellesGebiet()
  if not gebiet or not QK.Gebiet then return end
  QK.char.gebieteFertig = QK.char.gebieteFertig or {}
  if QK.char.gebieteFertig[gebiet] then return end
  local liste = QK.Gebiet:Liste(gebiet)
  if #liste < 5 then return end
  for _, q in ipairs(liste) do if q.status ~= 3 then return end end
  QK.char.gebieteFertig[gebiet] = time()
  if QK.db.gebietFertig then QK:Meldung(L"Gebiet abgeschlossen: Du hast alle %d Quests in %s erledigt!", #liste, QK:GebietName(gebiet)) end
end

---------------------------------------------------------------------------
-- Wochenrückblick
---------------------------------------------------------------------------
function F:Woche()
  local seit = time() - 7 * 86400
  local r = { quests = 0, ep = 0, gold = 0 }
  for _, e in ipairs(QK.char.tagebuch or {}) do
    if (e.zeit or 0) >= seit then
      r.quests = r.quests + 1
      r.ep = r.ep + (e.ep or 0)
      r.gold = r.gold + (e.gold or 0)
      if e.dauer and (not r.schnellste or e.dauer < r.schnellste.dauer) then r.schnellste = e end
    end
  end
  return r
end

function F:WocheText()
  local r = self:Woche()
  if r.quests == 0 then return L"Diese Woche noch keine Quest abgegeben." end
  local t = (L"Die letzten 7 Tage: %d Quests, %s"):format(r.quests, QK:EPText(r.ep) or "0 EP")
  if r.gold > 0 then t = t .. ", " .. QK:GeldText(r.gold) end
  if r.schnellste then t = t .. ". " .. (L"Schnellste: %s in %s"):format(r.schnellste.name or "?", QK:DauerText(r.schnellste.dauer)) end
  return t .. "."
end

---------------------------------------------------------------------------
-- Twinks im aktuellen Gebiet: wer hat hier wie viel erledigt?
---------------------------------------------------------------------------
function F:Twinks(gebiet)
  gebiet = gebiet or QK:AktuellesGebiet()
  local liste = {}
  if not gebiet then return liste end
  local ids = QK:QuestsImGebiet(gebiet)
  local ich = Schluessel()
  for key, c in pairs(QK.root.charaktere or {}) do
    if key ~= ich and c.erledigt then
      local n = 0
      for _, id in ipairs(ids) do if c.erledigt[id] then n = n + 1 end end
      liste[#liste + 1] = { name = c.name, stufe = c.stufe, n = n, gesamt = #ids }
    end
  end
  table.sort(liste, function(a, b) return a.n > b.n end)
  return liste
end

---------------------------------------------------------------------------
-- Post: Gegenstände, die Twinks für Quests brauchen
---------------------------------------------------------------------------
function F:Post()
  local treffer = {}
  local num = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local link = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
  if not num or not link then return treffer end
  local ich = Schluessel()
  local gesehen = {}
  for tasche = 0, 4 do
    for platz = 1, (QK.Zahl(num(tasche)) or 0) do
      local l = link(tasche, platz)
      local name = l and QK.Text(QK.Compat.ItemInfo(l))
      local k = name and name:lower()
      if k and not gesehen[k] then
        gesehen[k] = true
        for key, c in pairs(QK.root.charaktere or {}) do
          if key ~= ich and c.brauche and c.brauche[k] then
            for _, e in ipairs(c.brauche[k]) do
              if not e[5] then treffer[#treffer + 1] = { wer = c.name, was = name, quest = e[2] } break end
            end
          end
        end
      end
    end
  end
  return treffer
end

function F:PostZeigen(immer)
  if not immer and not QK.db.postHinweis then return end
  local t = self:Post()
  for _, e in ipairs(t) do QK:Meldung(L"%s braucht %s für „%s“.", e.wer, e.was, e.quest or "?") end
  if t[1] and SendMailNameEditBox and SendMailNameEditBox.GetText and SendMailNameEditBox:GetText() == "" then
    SendMailNameEditBox:SetText(t[1].wer)
  end
  if immer and #t == 0 then QK:Meldung(L"Keiner deiner Twinks braucht etwas aus deinen Taschen.") end
end

---------------------------------------------------------------------------
-- Reiter „Fortschritt“
---------------------------------------------------------------------------
local function Ueberschrift(e, text) e[#e + 1] = { text = QK.gold .. text .. "|r" } end

local function Aufbau()
  local e = {}
  Ueberschrift(e, L"Heute")
  e[#e + 1] = { text = F:Tagesplan(), farbe = QK.farben.hell }
  e[#e + 1] = { text = F:WocheText(), farbe = QK.farben.grau }
  local rufe = F:RufZiele()
  if #rufe > 0 then
    Ueberschrift(e, L"Ruf-Ziele")
    for _, r in ipairs(rufe) do
      e[#e + 1] = { text = r.name, rechts = (L"noch %d bis %s, Quests bringen %d"):format(r.fehlt, r.naechste or "?", r.bringt),
        farbe = r.reicht and QK.farben.gruen or QK.farben.hell }
    end
  end
  local tw = F:Twinks()
  if #tw > 0 then
    Ueberschrift(e, L"Twinks in diesem Gebiet")
    for _, t in ipairs(tw) do e[#e + 1] = { text = ("%s (%d)"):format(t.name or "?", t.stufe or 0), rechts = ("%d/%d"):format(t.n, t.gesamt) } end
  end
  local fertig = {}
  for id, zeit in pairs(QK.char.gebieteFertig or {}) do fertig[#fertig + 1] = { id = id, zeit = zeit } end
  if #fertig > 0 then
    Ueberschrift(e, L"Abgeschlossene Gebiete")
    for _, g in ipairs(fertig) do e[#e + 1] = { symbol = "✓", text = QK:GebietName(g.id) or "?", rechts = date("%d.%m.%Y", g.zeit) } end
  end
  local z = QK.Lernen and QK.Lernen.Daten().zaehler or {}
  Ueberschrift(e, L"Abenteuer")
  e[#e + 1] = { text = L"Quest-Gegner besiegt", rechts = tostring(z.monster or 0) }
  e[#e + 1] = { text = L"Questgegenstände gesammelt", rechts = tostring((z.item or 0) + (z.object or 0)) }
  e[#e + 1] = { text = L"Abgegebene Quests", rechts = tostring(#(QK.char.tagebuch or {})) }
  local zl = F:ZeitleisteZeilen()
  if #zl > 0 then
    Ueberschrift(e, L"Stufen-Zeitleiste")
    for i = #zl, 1, -1 do
      local s = zl[i]
      e[#e + 1] = { text = (L"Stufe %d"):format(s.stufe), rechts = date("%d.%m.%Y", s.zeit) .. (s.dauer and (" · " .. QK:DauerText(s.dauer)) or "") }
    end
  end
  QK.Gebiet.Zeichnen(e)
end

QK.Gebiet:ReiterHinzufuegen("fortschritt", L"Fortschritt", Aufbau)

function F:Start()
  QK:Ereignis("PLAYER_LEVEL_UP", function(stufe) F:StufeErreicht(stufe) end)
  QK:Ereignis("PLAYER_ENTERING_WORLD", function()
    if not next(Zeitleiste()) then F:StufeErreicht() end
    C_Timer.After(8, function() QK:Sicher("Tagesplan", F.TagesplanMelden, F) end)
  end)
  QK:Ereignis("MAIL_SHOW", function() C_Timer.After(0.5, function() QK:Sicher("Post", F.PostZeigen, F) end) end)
  local geplant = false
  QK:Ereignis("QUEST_TURNED_IN", function()
    if geplant then return end
    geplant = true
    C_Timer.After(2, function() geplant = false; QK:Sicher("Gebiet fertig", F.GebietPruefen, F) end)
  end)
end

QK:Befehl({ "tagesplan", "dayplan" }, function() F:TagesplanMelden(true) end, L"/qk tagesplan – Vorschlag für heute")
QK:Befehl({ "woche", "week" }, function() QK:Meldung(F:WocheText()) end, L"/qk woche – Wochenrückblick")
QK:Befehl({ "zeit", "time" }, function(rest) F:SpielzeitMelden(rest) end, L"/qk zeit 30 – was passt in deine restliche Spielzeit?")
QK:Befehl({ "fortschritt", "progress" }, function() QK.Gebiet:Reiter("fortschritt") end, L"/qk fortschritt – Ruf, Twinks, Gebiete und Zeitleiste")
QK:Befehl({ "post", "mail" }, function() F:PostZeigen(true) end, L"/qk post – was deine Twinks aus deinen Taschen brauchen")
