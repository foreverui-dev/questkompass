-- Questkompass: kleine Werkzeuge. Aufgegebene Quests, Questgegenstand-Taste, Ortsnotizen, Bestzeiten,
-- Questlog als Text, Gruppenübersicht, Koordinaten aus dem Chat, Ruhetaste, Gebietsstand auf der
-- Weltkarte, Gebietshinweis und Wecker.
local _, QK = ...
local W = QK:Modul("Werkzeuge")
local L = QK.L

QK.STANDARD.bestzeiten = true        -- Bestzeit im Tooltip der Quest
QK.STANDARD.weltkarteStand = true    -- „34 von 60 Quests“ oben auf der Weltkarte
QK.STANDARD.gebietHinweis = false    -- Chat beim Betreten eines Gebiets
QK.STANDARD.zielVorlesen = false     -- jedes erfüllte Ziel vorlesen (wenn Vorlesen an ist)

---------------------------------------------------------------------------
-- Aufgegebene Quests merken
---------------------------------------------------------------------------
local vorher, abgegeben = nil, {}
function W:LogPruefen()
  local jetzt = {}
  for _, q in ipairs(QK.Compat:Questlog()) do jetzt[q.id] = q.titel end
  if vorher then
    for id, titel in pairs(vorher) do
      if not jetzt[id] and not abgegeben[id] and not QK.Compat:IstErledigt(id) then
        QK.char.aufgegeben = QK.char.aufgegeben or {}
        QK.char.aufgegeben[id] = { titel = titel, zeit = time() }
      end
    end
  end
  for id in pairs(jetzt) do if QK.char.aufgegeben then QK.char.aufgegeben[id] = nil end end
  vorher = jetzt
end

function W:Aufgegeben()
  local liste = {}
  for id, e in pairs(QK.char.aufgegeben or {}) do liste[#liste + 1] = { id = id, titel = e.titel, zeit = e.zeit } end
  table.sort(liste, function(a, b) return a.zeit > b.zeit end)
  return liste
end

---------------------------------------------------------------------------
-- Questgegenstand-Taste: benutzt den Gegenstand der nächsten Quest
---------------------------------------------------------------------------
local taste
function W:TasteAuffrischen()
  if InCombatLockdown and InCombatLockdown() then W.offen = true return end
  W.offen = false
  if not taste then
    taste = CreateFrame("Button", "QuestkompassItemTaste", UIParent, "SecureActionButtonTemplate")
    taste:RegisterForClicks("AnyUp", "AnyDown")
    taste:Hide()
  end
  local bester, abstand
  local fokus = QK.Compat:Fokus()
  for _, q in ipairs(QK.Compat:Questlog()) do
    local link = QK.Compat:Gegenstand(q)
    if link then
      local d = (q.id == fokus) and -1 or (QK.Kompass:Entfernung(q.id) or 99999)
      if not abstand or d < abstand then bester, abstand = link, d end
    end
  end
  taste:SetAttribute("type", bester and "item" or nil)
  taste:SetAttribute("item", bester and (bester:match("item:%d+") or bester) or nil)
  W.tasteLink = bester
end

---------------------------------------------------------------------------
-- Ortsnotizen: eine Notiz an der eigenen Position, Erinnerung in der Nähe
---------------------------------------------------------------------------
local function Ortsnotizen() QK.char.ortsnotizen = QK.char.ortsnotizen or {}; return QK.char.ortsnotizen end

function W:OrtsnotizSetzen(text)
  local karte = QK.Kompass:Karte()
  local x, y = QK.Kompass:Spieler()
  if not karte or not x then QK:Meldung(L"Deine Position ist hier nicht bekannt.") return end
  local liste = Ortsnotizen()
  if text == "-" then
    for i, n in ipairs(liste) do
      if n.karte == karte and QK.Kompass:Abstand(x, y, n.x, n.y) < 40 then
        table.remove(liste, i)
        QK:Meldung(L"Ortsnotiz gelöscht: %s", n.text)
        return
      end
    end
    QK:Meldung(L"Hier ist keine Ortsnotiz.")
    return
  end
  liste[#liste + 1] = { karte = karte, x = x, y = y, text = text }
  QK:Meldung(L"Ortsnotiz gespeichert. Questkompass erinnert dich, wenn du wieder hier bist.")
end

local erinnert = {}
function W:OrtsnotizenPruefen()
  local karte = QK.Kompass:Karte()
  local x, y = QK.Kompass:Spieler()
  if not karte or not x then return end
  for i, n in ipairs(Ortsnotizen()) do
    local nah = n.karte == karte and QK.Kompass:Abstand(x, y, n.x, n.y) < 30
    if nah and not erinnert[i] then
      erinnert[i] = true
      QK:Meldung(L"Ortsnotiz: %s", n.text)
      if QK.db.vorlesen then QK:Sprechen(n.text) end
    elseif not nah and erinnert[i] and n.karte == karte and QK.Kompass:Abstand(x, y, n.x, n.y) > 80 then
      erinnert[i] = nil
    end
  end
end

---------------------------------------------------------------------------
-- Bestzeiten je Quest (kontoweit)
---------------------------------------------------------------------------
function W:Abgabe(id)
  if not id then return end
  abgegeben[id] = true
  local buch = QK.char.tagebuch or {}
  local e = buch[#buch]
  if e and e.id == id and e.dauer then
    QK.root.bestzeit = QK.root.bestzeit or {}
    local alt = QK.root.bestzeit[id]
    if not alt or e.dauer < alt then QK.root.bestzeit[id] = e.dauer end
  end
end

function W:Bestzeit(id) return QK.root.bestzeit and QK.root.bestzeit[id] end

---------------------------------------------------------------------------
-- Questlog als Text und Gruppenübersicht
---------------------------------------------------------------------------
function W:LogText()
  local t = { (L"Questlog von %s (%d Quests)"):format(UnitName("player") or "?", #QK.Compat:Questlog()) }
  for _, q in ipairs(QK.Compat:Questlog()) do
    local teile = {}
    for _, z in ipairs(q.ziele) do
      teile[#teile + 1] = (z.ist and z.soll) and ("%s %d/%d"):format(z.text, z.ist, z.soll) or z.text
    end
    t[#t + 1] = ("[%s] %s%s%s"):format(tostring(q.stufe or "?"), q.titel, q.fertig and (" – " .. L"fertig") or "",
      (#teile > 0 and not q.fertig) and (": " .. table.concat(teile, ", ")) or "")
  end
  return table.concat(t, "\n")
end

function W:GruppeZeilen()
  local zeilen = {}
  local f = QK.Gruppe and QK.Gruppe.fortschritt or {}
  local titel = QK.Compat.titel or {}
  for name, quests in pairs(f) do
    local teile = {}
    for id, wert in pairs(quests) do
      teile[#teile + 1] = ("%s %s"):format(titel[id] or ((QK:Quest(id) or {}).name) or ("#" .. id), wert == "F" and L"fertig" or wert)
    end
    table.sort(teile)
    zeilen[#zeilen + 1] = name .. ": " .. (#teile > 0 and table.concat(teile, ", ") or "–")
  end
  table.sort(zeilen)
  return zeilen
end

---------------------------------------------------------------------------
-- Koordinaten aus dem Chat
---------------------------------------------------------------------------
function W.KoordinatenSuchen(text)
  if type(text) ~= "string" then return nil end
  for a, b in text:gmatch("(%d%d?[%.,]?%d*)[%s,/]+(%d%d?[%.,]?%d*)") do
    local x, y = tonumber((a:gsub(",", "."))), tonumber((b:gsub(",", ".")))
    if x and y and x > 0 and x < 100 and y > 0 and y < 100 and (a:find("[%.,]") or b:find("[%.,]")) then return x, y end
  end
end

local function ChatFilter(_, _, text, absender)
  local x, y = W.KoordinatenSuchen(QK.Text(text))
  if x then W.chatPunkt = { x = x, y = y, von = absender, karte = QK.Kompass:Karte() } end
  return false
end

function W:ChatWeg()
  local p = W.chatPunkt
  if not p or not p.karte then QK:Meldung(L"Im Chat standen noch keine Koordinaten.") return end
  QK.Navigation:WegpunktSetzen(p.karte, p.x / 100, p.y / 100, p.von and (L"von %s"):format(Ambiguate and Ambiguate(p.von, "short") or p.von))
end

---------------------------------------------------------------------------
-- Ruhetaste: alles von Questkompass kurz unsichtbar
---------------------------------------------------------------------------
W.RAHMEN = { "QuestkompassListe", "QuestkompassPfeil", "QuestkompassGuideZeile", "QuestkompassEinfach", "QuestkompassRandpfeil" }
function W:Ruhe(an)
  if an == nil then an = not W.ruhe end
  W.ruhe = an
  for _, n in ipairs(W.RAHMEN) do
    local f = _G[n]
    if f and f.SetAlpha then f:SetAlpha(an and 0 or 1) end
  end
  if not an and QK.Tracker then QK.Tracker:Aktualisieren() end
  QK:Meldung(an and L"Ruhe: Questkompass ist unsichtbar. Noch einmal drücken holt alles zurück." or L"Questkompass ist wieder da.")
end

---------------------------------------------------------------------------
-- Weltkarte: Gebietsstand oben auf der Karte
---------------------------------------------------------------------------
local kartenText
function W:KarteStand()
  if not WorldMapFrame then return end
  if not kartenText then
    local eltern = WorldMapFrame.ScrollContainer or WorldMapFrame
    kartenText = eltern:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    kartenText:SetPoint("TOP", eltern, "TOP", 0, -8)
  end
  kartenText:Hide()
  if not QK.db.weltkarteStand then return end
  local karte = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  local info = karte and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(karte)
  local gebiet = info and QK:GebietZuName(QK.Text(info.name))
  if not gebiet then return end
  local liste = QK.Gebiet:Liste(gebiet)
  if #liste == 0 then return end
  local erledigt = 0
  for _, q in ipairs(liste) do if q.status == 3 then erledigt = erledigt + 1 end end
  kartenText:SetText(("%s: %s"):format(QK:GebietName(gebiet), (L"%d von %d Quests erledigt"):format(erledigt, #liste)))
  kartenText:Show()
end

---------------------------------------------------------------------------
-- Gebietshinweis beim Betreten
---------------------------------------------------------------------------
local letztesGebiet
function W:GebietBetreten()
  local gebiet = QK:AktuellesGebiet()
  if not gebiet or gebiet == letztesGebiet then return end
  letztesGebiet = gebiet
  if not QK.db.gebietHinweis then return end
  local imLog, fertig, offen = 0, 0, 0
  for _, q in ipairs(QK.Gebiet:Liste(gebiet)) do
    if q.status == 1 then imLog = imLog + 1 elseif q.status == 2 then offen = offen + 1 end
  end
  for _, q in ipairs(QK.Compat:Questlog()) do if q.fertig and q.gebiet == gebiet then fertig = fertig + 1 end end
  QK:Meldung(L"%s: %d Quests im Log, %d fertig, %d noch nicht angenommen.", QK:GebietName(gebiet), imLog, fertig, offen)
end

---------------------------------------------------------------------------
-- Wecker
---------------------------------------------------------------------------
function W:Wecker(rest)
  local min, text = (rest or ""):match("^(%d+)%s*(.-)$")
  min = tonumber(min)
  if not min or min <= 0 or min > 600 then QK:Meldung(L"/qk wecker 20 [Text] – erinnert dich in 20 Minuten.") return end
  text = (text and text ~= "") and text or L"Zeit ist um!"
  C_Timer.After(min * 60, function()
    QK:Meldung(L"Wecker: %s", text)
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960, "Master")
    if QK.db.vorlesen then QK:Sprechen(text) end
  end)
  QK:Meldung(L"Wecker gestellt: in %d Minuten.", min)
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
function W:Start()
  local geplant = false
  QK:Ereignis("QUEST_LOG_UPDATE", function()
    if geplant then return end
    geplant = true
    C_Timer.After(2, function()
      geplant = false
      QK:Sicher("Aufgegeben", W.LogPruefen, W)
      QK:Sicher("Gegenstand-Taste", W.TasteAuffrischen, W)
    end)
  end)
  QK:Ereignis("QUEST_TURNED_IN", function(id) C_Timer.After(0.2, function() W:Abgabe(tonumber(id)) end) end)
  QK:Ereignis("PLAYER_REGEN_ENABLED", function() if W.offen then W:TasteAuffrischen() end end)
  QK:Ereignis("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(1, function() QK:Sicher("Gebiet", W.GebietBetreten, W) end) end)
  if ChatFrame_AddMessageEventFilter then
    for _, e in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_GUILD",
        "CHAT_MSG_WHISPER", "CHAT_MSG_CHANNEL", "CHAT_MSG_YELL" }) do
      ChatFrame_AddMessageEventFilter(e, ChatFilter)
    end
  end
  if WorldMapFrame and WorldMapFrame.HookScript then
    WorldMapFrame:HookScript("OnShow", function() QK:Sicher("Weltkarte", W.KarteStand, W) end)
    if hooksecurefunc and WorldMapFrame.OnMapChanged then
      hooksecurefunc(WorldMapFrame, "OnMapChanged", function() QK:Sicher("Weltkarte", W.KarteStand, W) end)
    end
  end
  local uhr, takt = CreateFrame("Frame"), 0
  uhr:SetScript("OnUpdate", function(_, el)
    takt = takt + (el or 0)
    if takt < 2 then return end
    takt = 0
    QK:Sicher("Ortsnotizen", W.OrtsnotizenPruefen, W)
    if W.ruhe then for _, n in ipairs(W.RAHMEN) do local f = _G[n]; if f and f.SetAlpha then f:SetAlpha(0) end end end
  end)
  QK:Haken("tooltip", function(tooltip, id)
    local b = QK.db.bestzeiten and W:Bestzeit(id)
    if b then tooltip:AddDoubleLine(L"Bestzeit", QK:DauerText(b), 0.6, 0.6, 0.6, 0.85, 0.85, 0.85) end
  end)
end

QK:Befehl({ "aufgegeben", "abandoned" }, function()
  local liste = W:Aufgegeben()
  if #liste == 0 then QK:Meldung(L"Du hast keine Quests aufgegeben.") return end
  QK:Meldung(L"Aufgegebene Quests (wieder annehmbar):")
  for _, e in ipairs(liste) do DEFAULT_CHAT_FRAME:AddMessage(("  %s (%s)"):format(e.titel or ("#" .. e.id), date("%d.%m.", e.zeit))) end
end, L"/qk aufgegeben – Quests, die du abgebrochen hast")
QK:Befehl({ "ortsnotiz", "spotnote" }, function(rest)
  if not rest or rest == "" then QK:Meldung(L"/qk ortsnotiz Text – Notiz an deiner Position, /qk ortsnotiz - löscht sie.") return end
  W:OrtsnotizSetzen(rest)
end, L"/qk ortsnotiz Text – Notiz an dieser Stelle")
QK:Befehl({ "logtext" }, function() QK.Hilfe:Teilen("text", W:LogText(), L"Questlog als Text") end, L"/qk logtext – dein Questlog als Text zum Teilen")
QK:Befehl({ "gruppe", "party" }, function()
  local z = W:GruppeZeilen()
  if #z == 0 then QK:Meldung(L"Keine Gruppenmitglieder mit Questkompass gefunden.") return end
  for _, t in ipairs(z) do DEFAULT_CHAT_FRAME:AddMessage("  " .. t) end
end, L"/qk gruppe – wer in der Gruppe welche Quest hat")
QK:Befehl({ "chatweg", "chatwp" }, function() W:ChatWeg() end, L"/qk chatweg – Wegpunkt zu den letzten Koordinaten im Chat")
QK:Befehl({ "ruhe", "hide" }, function() W:Ruhe() end, L"/qk ruhe – alles von Questkompass kurz unsichtbar")
QK:Befehl({ "wecker", "timer" }, function(rest) W:Wecker(rest) end, L"/qk wecker 20 [Text] – Erinnerung in 20 Minuten")
QK.tasten.ruhe = function() W:Ruhe() end
QK.tasten.chatweg = function() W:ChatWeg() end
