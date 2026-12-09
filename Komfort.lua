-- Questkompass: Komfort. Warnungen vor Elite-Gegnern und vollen Taschen, Schlagworte und Schnellfilter,
-- Zifferntasten im Questdialog, Bibliothek gelesener Questtexte und der Einfach-Modus.
local _, QK = ...
local KO = QK:Modul("Komfort")
local L = QK.L

QK.STANDARD.gegnerWarnung = false    -- Hinweis beim Anvisieren von Elite-Quest-Gegnern
QK.STANDARD.platzWarnung = false     -- volle Taschen vor dem Abgeben
QK.STANDARD.zifferntasten = true     -- 1 bis 9 im Questdialog
QK.STANDARD.bibliothek = true        -- gelesene Questtexte merken
QK.STANDARD.einfach = false          -- Einfach-Modus

---------------------------------------------------------------------------
-- Warnungen
---------------------------------------------------------------------------
local gewarnt = {}
function KO:ZielPruefen()
  if not QK.db.gegnerWarnung or not UnitExists("target") then return end
  local art = UnitClassification and QK.Text(UnitClassification("target"))
  local stufe, meine = QK.Zahl(UnitLevel("target")), QK.Zahl(UnitLevel("player")) or 1
  local elite = art == "elite" or art == "rareelite" or art == "worldboss"
  local stark = stufe and (stufe == -1 or stufe >= meine + 3)
  if not (elite or stark) then return end
  if not (QK.Plaketten and QK.Plaketten:Pruefen("target")) then return end
  local name = QK.Text(UnitName("target"))
  if not name or gewarnt[name] then return end
  gewarnt[name] = true
  QK:Meldung(elite and L"Vorsicht: %s ist ein Elite-Gegner. Lieber mit Gruppe." or L"Vorsicht: %s ist deutlich stärker als du.", name)
end

local function FreiePlaetze()
  local frei = 0
  for tasche = 0, 4 do
    local f = (C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots)
    local ok, n = pcall(f, tasche)
    if ok and QK.Zahl(n) then frei = frei + QK.Zahl(n) end
  end
  return frei
end
KO.FreiePlaetze = FreiePlaetze

function KO:PlatzPruefen()
  if not QK.db.platzWarnung then return end
  local n = (GetNumQuestChoices and GetNumQuestChoices() or 0) + (GetNumQuestRewards and GetNumQuestRewards() or 0)
  if n > 0 and FreiePlaetze() == 0 then QK:Meldung(L"Deine Taschen sind voll. Mach Platz, bevor du die Belohnung nimmst.") end
end

-- Graue Quests, die weg können
function KO:Platz()
  local log = QK.Compat:Questlog()
  local grau = {}
  for _, q in ipairs(log) do if QK.Compat:IstGrau(q) and not q.fertig then grau[#grau + 1] = q.titel end end
  QK:Meldung(L"Questlog: %d von %d Plätzen belegt.", #log, QK.Compat:MaxQuests())
  if #grau > 0 then QK:Meldung(L"Kann weg (bringt kaum noch Erfahrung): %s", table.concat(grau, ", ")) end
end

---------------------------------------------------------------------------
-- Schlagworte und Schnellfilter
---------------------------------------------------------------------------
KO.WORTE = { { "gruppe", "Gruppe" }, { "spaeter", "Später" }, { "dungeon", "Dungeon" } }
local function Worte() QK.char.worte = QK.char.worte or {}; return QK.char.worte end

function KO:Umschalten(id, wort)
  local w = Worte()
  w[id] = w[id] or {}
  w[id][wort] = not w[id][wort] or nil
  if not next(w[id]) then w[id] = nil end
  if QK.Tracker then QK.Tracker:Aktualisieren() end
end

function KO:Hat(id, wort) local w = Worte()[id]; return w and w[wort] or false end

-- Filter: alle | fertig | offen | nah | hier | gruppe | spaeter | dungeon
KO.FILTER = { alle = true, fertig = true, offen = true, nah = true, hier = true, gruppe = true, spaeter = true, dungeon = true }
function KO:Filter(art)
  if not art or art == "" or art == "aus" or art == "alle" or art == "off" then QK.char.filter = nil
  elseif KO.FILTER[art] then QK.char.filter = art
  else return false end
  if QK.Tracker then QK.Tracker:Aktualisieren() end
  return true
end

function KO.Verbergen(q)
  local f = QK.char.filter
  if not f then return false end
  if f == "fertig" then return not q.fertig end
  if f == "offen" then return q.fertig end
  if f == "nah" then
    local d = QK.Kompass:Entfernung(q.id)
    return not d or d > 300
  end
  if f == "hier" then return not QK:IstHier(q, QK:AktuelleGebiete()) end
  return not KO:Hat(q.id, f)
end

---------------------------------------------------------------------------
-- Zifferntasten im Questdialog
---------------------------------------------------------------------------
-- Auswahl Nummer n im offenen Dialog. Liefert true, wenn etwas passiert ist.
function KO:Ziffer(n)
  if QuestFrame and QuestFrame:IsShown() then
    local belohnung = QuestFrameRewardPanel and QuestFrameRewardPanel:IsShown()
    if belohnung and GetNumQuestChoices and n <= GetNumQuestChoices() then
      local k = _G["QuestInfoRewardsFrameQuestInfoItem" .. n] or _G["QuestInfoItem" .. n]
      if k and k.Click then k:Click() return true end
    end
    if QuestFrameGreetingPanel and QuestFrameGreetingPanel:IsShown() then
      local aktiv = GetNumActiveQuests and GetNumActiveQuests() or 0
      local neu = GetNumAvailableQuests and GetNumAvailableQuests() or 0
      if n <= aktiv and SelectActiveQuest then SelectActiveQuest(n) return true end
      if n <= aktiv + neu and SelectAvailableQuest then SelectAvailableQuest(n - aktiv) return true end
    end
    return false
  end
  if GossipFrame and GossipFrame:IsShown() and C_GossipInfo then
    local liste = {}
    for _, q in ipairs(C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}) do liste[#liste + 1] = { "aktiv", q.questID } end
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}) do liste[#liste + 1] = { "neu", q.questID } end
    for _, o in ipairs(C_GossipInfo.GetOptions and C_GossipInfo.GetOptions() or {}) do liste[#liste + 1] = { "wahl", o.gossipOptionID } end
    local e = liste[n]
    if not e then return false end
    if e[1] == "aktiv" then C_GossipInfo.SelectActiveQuest(e[2])
    elseif e[1] == "neu" then C_GossipInfo.SelectAvailableQuest(e[2])
    else C_GossipInfo.SelectOption(e[2]) end
    return true
  end
  return false
end

local tasten
local function TastenAn(an)
  if not tasten then
    tasten = CreateFrame("Frame", "QuestkompassZiffern", UIParent)
    tasten:SetScript("OnKeyDown", function(self, taste)
      local n = tonumber(taste)
      local behandelt = n and n >= 1 and n <= 9 and QK.db.zifferntasten and KO:Ziffer(n)
      if not (InCombatLockdown and InCombatLockdown()) and self.SetPropagateKeyboardInput then
        self:SetPropagateKeyboardInput(not behandelt)
      end
    end)
  end
  if InCombatLockdown and InCombatLockdown() then return end
  tasten:EnableKeyboard(an and QK.db.zifferntasten or false)
  if tasten.SetPropagateKeyboardInput then tasten:SetPropagateKeyboardInput(true) end
end

---------------------------------------------------------------------------
-- Bibliothek gelesener Questtexte
---------------------------------------------------------------------------
local function Bibliothek() QK.root.bibliothek = QK.root.bibliothek or {}; return QK.root.bibliothek end

function KO:Lesen()
  if not QK.db.bibliothek then return end
  local titel = QK.Text(GetTitleText and GetTitleText())
  local text = QK.Text(GetQuestText and GetQuestText())
  if not titel or not text or text == "" then return end
  local ziel = QK.Text(GetObjectiveText and GetObjectiveText())
  local b = Bibliothek()
  for i, e in ipairs(b) do if e.titel == titel then table.remove(b, i) break end end
  table.insert(b, 1, { titel = titel, text = text, ziel = ziel, zeit = time(), id = QK.Zahl(GetQuestID and GetQuestID()) })
  while #b > 300 do table.remove(b) end
end

local function BibliothekAufbau()
  local eintraege = {}
  local b = Bibliothek()
  if #b == 0 then
    eintraege[1] = { text = L"Noch nichts gelesen. Jeder Questtext, den du liest, landet hier." , farbe = QK.farben.grau }
  end
  for _, e in ipairs(b) do
    eintraege[#eintraege + 1] = {
      symbol = "|TInterface\\GossipFrame\\AvailableQuestIcon:0|t", text = e.titel, rechts = date("%d.%m.", e.zeit),
      klick = function()
        QK.Hilfe:Teilen("text", e.titel .. "\n\n" .. e.text .. (e.ziel and ("\n\n" .. e.ziel) or ""), e.titel)
      end,
    }
  end
  QK.Gebiet.Zeichnen(eintraege)
end

---------------------------------------------------------------------------
-- Einfach-Modus: nur die nächste Aufgabe in großer Schrift
---------------------------------------------------------------------------
local einfach
function KO:Aufgabe()
  local g, a = QK.Guides and QK.Guides:Aktiv()
  if g then return QK.Guides.Beschreibung(g.schritte[a.schritt]), nil end
  local id = QK.Compat:Fokus()
  local log = QK.Compat:Questlog()
  local q
  for _, x in ipairs(log) do if x.id == id then q = x end end
  q = q or log[1]
  if not q then return L"Keine Quest im Log. Such dir einen Questgeber!", nil end
  if q.fertig then return (L"Gib „%s“ ab."):format(q.titel), q end
  for _, z in ipairs(q.ziele) do
    if not z.fertig then
      return (z.ist and z.soll) and ("%s: %d/%d"):format(z.text, z.ist, z.soll) or z.text, q
    end
  end
  return q.titel, q
end

function KO:EinfachZeichnen()
  if not QK.db.einfach then if einfach then einfach:Hide() end return end
  if not einfach then
    einfach = CreateFrame("Frame", "QuestkompassEinfach", UIParent)
    einfach:SetSize(460, 110)
    einfach:SetPoint("TOP", 0, -170)
    einfach:SetMovable(true)
    einfach:EnableMouse(true)
    einfach:RegisterForDrag("LeftButton")
    einfach:SetScript("OnDragStart", einfach.StartMoving)
    einfach:SetScript("OnDragStop", einfach.StopMovingOrSizing)
    QK.UI.Rahmen(einfach, 0.85)
    einfach.titel = QK.UI.Text(einfach, "GameFontNormal", "", 430)
    einfach.titel:SetPoint("TOPLEFT", 14, -10)
    einfach.text = QK.UI.Text(einfach, "GameFontHighlightLarge", "", 430)
    einfach.text:SetPoint("TOPLEFT", einfach.titel, "BOTTOMLEFT", 0, -8)
    einfach.weiter = QK.FlachKnopf(einfach)
    einfach.weiter:SetSize(90, 22)
    einfach.weiter:SetText(L"Weiter")
    einfach.weiter:SetPoint("BOTTOMRIGHT", -10, 10)
    einfach.weiter:SetScript("OnClick", function()
      if QK.Guides and QK.Guides:Aktiv() then QK.Guides:Weiter(1) else QK.Tracker:FokusWeiter() end
      KO:EinfachZeichnen()
    end)
  end
  local text, q = self:Aufgabe()
  einfach.titel:SetText(q and q.titel or L"Nächste Aufgabe")
  einfach.text:SetText(text)
  einfach:SetScale(QK:Groesse() * 1.2)
  einfach:Show()
end

function KO:Einfach()
  QK.db.einfach = not QK.db.einfach
  self:EinfachZeichnen()
  QK:Meldung(QK.db.einfach and L"Einfach-Modus an: nur die nächste Aufgabe in großer Schrift." or L"Einfach-Modus aus.")
end

function KO:Anwenden() self:EinfachZeichnen() end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
function KO:Start()
  QK:Ereignis("PLAYER_TARGET_CHANGED", function() KO:ZielPruefen() end)
  QK:Ereignis("QUEST_COMPLETE", function() KO:PlatzPruefen(); TastenAn(true) end)
  QK:Ereignis("QUEST_DETAIL", function() KO:Lesen(); TastenAn(true) end)
  QK:Ereignis("QUEST_GREETING", function() TastenAn(true) end)
  QK:Ereignis("GOSSIP_SHOW", function() TastenAn(true) end)
  QK:Ereignis("QUEST_FINISHED", function() TastenAn(false) end)
  QK:Ereignis("GOSSIP_CLOSED", function() TastenAn(false) end)
  local geplant = false
  QK:Ereignis("QUEST_LOG_UPDATE", function()
    if geplant or not QK.db.einfach then return end
    geplant = true
    C_Timer.After(0.5, function() geplant = false; QK:Sicher("Einfach", KO.EinfachZeichnen, KO) end)
  end)
  QK:Haken("ausblenden", function(q) return KO.Verbergen(q) end)
  QK:Haken("marke", function(q)
    local t = {}
    for _, w in ipairs(KO.WORTE) do if KO:Hat(q.id, w[1]) then t[#t + 1] = L(w[2]) end end
    if #t > 0 then return table.concat(t, ", ") end
  end)
  QK:Haken("menue", function(q)
    local e = {}
    for _, w in ipairs(KO.WORTE) do
      e[#e + 1] = { (L"Schlagwort: %s"):format(L(w[2])), function() KO:Umschalten(q.id, w[1]) end, an = KO:Hat(q.id, w[1]) }
    end
    return e
  end)
  KO:EinfachZeichnen()
end

QK.Gebiet:ReiterHinzufuegen("bibliothek", L"Bibliothek", BibliothekAufbau)

QK:Befehl({ "filter", "schlagwort", "tag" }, function(rest)
  rest = (rest or ""):lower()
  if not KO:Filter(rest) then
    QK:Meldung(L"/qk filter alle | fertig | offen | nah | hier | gruppe | spaeter | dungeon")
    return
  end
  QK:Meldung(QK.char.filter and L"Liste gefiltert: %s. /qk filter alle zeigt wieder alles." or L"Filter aus, die Liste zeigt wieder alles.", QK.char.filter or "")
end, L"/qk filter fertig | offen | nah | hier | gruppe | spaeter | dungeon | alle – Liste filtern")
QK:Befehl({ "bibliothek", "library" }, function() QK.Gebiet:Reiter("bibliothek") end, L"/qk bibliothek – gelesene Questtexte nachlesen")
QK:Befehl({ "einfach", "simple" }, function() KO:Einfach() end, L"/qk einfach – nur die nächste Aufgabe in großer Schrift")
QK:Befehl({ "platz", "space" }, function() KO:Platz() end, L"/qk platz – Questlog-Plätze und Quests, die weg können")
QK.tasten.einfach = function() KO:Einfach() end
