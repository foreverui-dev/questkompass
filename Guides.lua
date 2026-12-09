-- Questkompass: Guides. Spieler schreiben Guides als einfachen Text (oder nehmen sie beim Spielen auf),
-- andere fügen den Text ein und lassen sich Schritt für Schritt führen: Questkompass hakt Schritte
-- selbst ab, setzt den Fokus auf die passende Quest und den Pfeil auf Koordinaten.
--
-- Format (eine Zeile je Schritt, Groß- und Kleinschreibung egal, # beginnt einen Kommentar):
--   Guide: Mulgore 1-10          Titel (auch „Titel:“)
--   Autor: Fareck                 optional, ebenso „Stufe: 1-10“ und „Karte: 1412“
--   A 747 Die Jagd beginnt        Quest annehmen   (auch ANNEHMEN, ACCEPT)
--   C 747                         Quest erledigen  (auch E, ERLEDIGEN, COMPLETE)
--   T 747                         Quest abgeben    (auch ABGEBEN, TURNIN)
--   G 45.2 61.0 Zum Brunnen       zu Koordinaten gehen (auch GEHE, GOTO), @1412 wählt die Karte
--   S 6                           bis Stufe 6 spielen (auch STUFE, LEVEL)
--   N Text                        Hinweis zum nächsten Schritt (auch NOTIZ, HINWEIS, NOTE)
-- Jeder Quest-Schritt darf Koordinaten haben: „T 747 @1412 44.5 60.2 Bei Häuptling Falkenwind“.
local _, QK = ...
local GD = QK:Modul("Guides")
local UI = QK.UI
local L = QK.L

QK.STANDARD.guideZeile = true        -- aktueller Guide-Schritt unter der Liste
QK.STANDARD.guidePfeil = true        -- Pfeil und Fokus folgen dem Guide

local ARTEN = {
  a = "A", annehmen = "A", accept = "A", ["an"] = "A",
  c = "C", e = "C", erledigen = "C", complete = "C", ziel = "C",
  t = "T", abgeben = "T", turnin = "T", ab = "T",
  g = "G", gehe = "G", ["goto"] = "G", weg = "G",
  s = "S", stufe = "S", level = "S",
  n = "N", notiz = "N", hinweis = "N", note = "N",
}
GD.ARTEN = ARTEN
local KOPF = { guide = "titel", titel = "titel", title = "titel", autor = "autor", author = "autor",
  stufe = "stufe", level = "stufe", karte = "karte", map = "karte", beschreibung = "text", description = "text" }

local function Zahl(t) return tonumber(((t or ""):gsub(",", "."))) end

---------------------------------------------------------------------------
-- Einlesen
---------------------------------------------------------------------------
-- Liest einen Guide-Text. Liefert guide oder nil, fehlermeldung.
function GD.Lesen(text)
  if type(text) ~= "string" then return nil, L"Kein Text." end
  text = text:gsub("\r\n?", "\n")
  local g = { schritte = {}, karte = nil }
  local hinweise, zeileNr = {}, 0
  for zeile in (text .. "\n"):gmatch("([^\n]*)\n") do
    zeileNr = zeileNr + 1
    zeile = zeile:gsub("%s+#.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if zeile ~= "" and not zeile:find("^#") and not zeile:find("^%-%-%-") then
      local schluessel, wert = zeile:match("^([%aäöüÄÖÜ]+)%s*:%s*(.*)$")
      local kopf = schluessel and KOPF[schluessel:lower()]
      if kopf then
        g[kopf] = kopf == "karte" and tonumber(wert) or wert
      else
        local wort, rest = zeile:match("^(%S+)%s*(.*)$")
        local art = ARTEN[(wort or ""):lower()]
        if not art then
          return nil, (L"Zeile %d verstehe ich nicht: %s"):format(zeileNr, zeile:sub(1, 40))
        end
        if art == "N" then
          hinweise[#hinweise + 1] = rest
        else
          local s = { art = art }
          if art == "A" or art == "C" or art == "T" then
            local id, nach = rest:match("^(%d+)%s*(.*)$")
            if not id then return nil, (L"Zeile %d: Quest-Nummer fehlt."):format(zeileNr) end
            s.id, rest = tonumber(id), nach
          elseif art == "S" then
            local st, nach = rest:match("^(%d+)%s*(.*)$")
            if not st then return nil, (L"Zeile %d: Stufe fehlt."):format(zeileNr) end
            s.stufe, rest = tonumber(st), nach
          end
          local karte, nach = rest:match("^@(%d+)%s*(.*)$")
          if karte then s.karte, rest = tonumber(karte), nach end
          local x, y, nach2 = rest:match("^(%d+[%.,]?%d*)[%s,;]+(%d+[%.,]?%d*)%s*(.*)$")
          if x and Zahl(x) and Zahl(y) and Zahl(x) <= 100 and Zahl(y) <= 100 then
            s.x, s.y, rest = Zahl(x) / 100, Zahl(y) / 100, nach2
          end
          if art == "G" and not s.x then return nil, (L"Zeile %d: Koordinaten fehlen."):format(zeileNr) end
          s.text = rest ~= "" and rest or nil
          if #hinweise > 0 then s.hinweis = table.concat(hinweise, " "); hinweise = {} end
          g.schritte[#g.schritte + 1] = s
        end
      end
    end
  end
  if #hinweise > 0 then g.schritte[#g.schritte + 1] = { art = "N", text = table.concat(hinweise, " ") } end
  for _, s in ipairs(g.schritte) do
    if s.x and not s.karte then s.karte = g.karte end
  end
  if #g.schritte == 0 then return nil, L"Der Text enthält keine Guide-Schritte." end
  g.titel = (g.titel and g.titel ~= "") and g.titel or L"Guide ohne Titel"
  return g
end

-- Guide wieder als Text (zum Teilen)
function GD.Text(g)
  local t = { "Guide: " .. (g.titel or "") }
  if g.autor then t[#t + 1] = "Autor: " .. g.autor end
  if g.stufe then t[#t + 1] = "Stufe: " .. g.stufe end
  if g.text then t[#t + 1] = "Beschreibung: " .. g.text end
  for _, s in ipairs(g.schritte) do
    if s.hinweis then t[#t + 1] = "N " .. s.hinweis end
    local z = { s.art }
    if s.id then z[#z + 1] = tostring(s.id) end
    if s.stufe then z[#z + 1] = tostring(s.stufe) end
    if s.x and s.karte then z[#z + 1] = "@" .. s.karte end
    if s.x then z[#z + 1] = ("%.1f %.1f"):format(s.x * 100, s.y * 100) end
    if s.text then z[#z + 1] = s.text end
    t[#t + 1] = table.concat(z, " ")
  end
  return table.concat(t, "\n")
end

---------------------------------------------------------------------------
-- Speicher: Guides kontoweit, Fortschritt je Charakter
---------------------------------------------------------------------------
local function Liste()
  QK.root.guides = QK.root.guides or {}
  return QK.root.guides
end
function GD:Liste() return Liste() end

function GD:Importieren(text)
  local g, fehler = GD.Lesen(text)
  if not g then return nil, fehler end
  local liste = Liste()
  for i, alt in ipairs(liste) do
    if alt.titel == g.titel then liste[i] = g; return g, i, true end
  end
  liste[#liste + 1] = g
  return g, #liste, false
end

function GD:Aktiv()
  local a = QK.char.guide
  local g = a and Liste()[a.nr]
  if g then return g, a end
end

function GD:Starten(nr)
  local g = Liste()[nr]
  if not g then return false end
  QK.char.guide = { nr = nr, schritt = 1, manuell = {} }
  self:Pruefen(true)
  return true
end

function GD:Beenden()
  local _, a = self:Aktiv()
  QK.char.guide = nil
  if a and a.punkt and QK.char.wegpunkt and QK.char.wegpunkt.guide then
    QK.char.wegpunkt = nil
    if QK.Pfeil then QK.Pfeil:Aktualisieren() end
  end
  self:ZeileZeichnen()
end

function GD:Loeschen(nr)
  local liste = Liste()
  if not liste[nr] then return false end
  local _, a = self:Aktiv()
  if a and a.nr == nr then self:Beenden() end
  table.remove(liste, nr)
  if a and a.nr > nr and QK.char.guide then QK.char.guide.nr = a.nr - 1 end
  return true
end

---------------------------------------------------------------------------
-- Schritte prüfen
---------------------------------------------------------------------------
local function ImLog()
  local t = {}
  for _, q in ipairs(QK.Compat:Questlog()) do t[q.id] = q end
  return t
end

-- Ist der Schritt erledigt? log: questID -> Quest aus dem Log
function GD.Erledigt(s, log, manuell)
  if manuell then return true end
  local fertigAbgegeben = s.id and QK.Compat:IstErledigt(s.id)
  if s.art == "A" then return log[s.id] ~= nil or fertigAbgegeben
  elseif s.art == "C" then return (log[s.id] and log[s.id].fertig) or fertigAbgegeben
  elseif s.art == "T" then return fertigAbgegeben
  elseif s.art == "S" then return (QK.Zahl(UnitLevel("player")) or 1) >= s.stufe
  elseif s.art == "G" then
    QK.Kompass:Auffrischen(GetTime())
    local x, y = QK.Kompass:Umrechnen(s.karte or QK.Kompass:Karte(), s.x, s.y)
    local px, py = QK.Kompass:Spieler()
    return x and px and QK.Kompass:Abstand(px, py, x, y) < 15 or false
  end
  return false
end

-- Was der Schritt verlangt, als Satz
function GD.Beschreibung(s)
  local name = s.id and (QK.Compat.titel and QK.Compat.titel[s.id] or (QK:Quest(s.id) or {}).name) or s.text
  if s.id and not name then name = L"Quest " .. s.id end
  if s.art == "A" then return (L"Nimm „%s“ an"):format(name)
  elseif s.art == "C" then return (L"Erledige „%s“"):format(name)
  elseif s.art == "T" then return (L"Gib „%s“ ab"):format(name)
  elseif s.art == "S" then return (L"Spiel bis Stufe %d"):format(s.stufe)
  elseif s.art == "G" then return (L"Geh zu %.1f, %.1f"):format(s.x * 100, s.y * 100) .. (s.text and (": " .. s.text) or "")
  end
  return s.text or ""
end

function GD:Pruefen(neu)
  local g, a = self:Aktiv()
  if not g then self:ZeileZeichnen() return end
  local log = ImLog()
  a.manuell = a.manuell or {}
  local alt = a.schritt
  local nr = a.schritt
  local function spaeterGeschafft(i)
    local n = g.schritte[i + 1]
    while n and n.art == "G" do i = i + 1; n = g.schritte[i + 1] end
    return n and n.art ~= "N" and GD.Erledigt(n, log) or false
  end
  while g.schritte[nr] and (GD.Erledigt(g.schritte[nr], log, a.manuell[nr])
    or (g.schritte[nr].art == "G" and spaeterGeschafft(nr))) do nr = nr + 1 end
  a.schritt = nr
  if nr > #g.schritte then
    QK:Meldung(L"Guide „%s“ geschafft!", g.titel)
    self:Beenden()
    return
  end
  if neu or nr ~= alt then self:Fuehren(g.schritte[nr], log) end
  self:ZeileZeichnen()
end

-- Pfeil und Fokus auf den aktuellen Schritt
function GD:Fuehren(s, log)
  if not QK.db.guidePfeil or not s then return end
  local _, a = self:Aktiv()
  if s.x then
    local karte = s.karte or QK.Kompass:Karte()
    if karte then
      QK.char.wegpunkt = { karte = karte, x = s.x, y = s.y, name = GD.Beschreibung(s), guide = true }
      a.punkt = true
    end
  elseif QK.char.wegpunkt and QK.char.wegpunkt.guide then
    QK.char.wegpunkt = nil
  end
  if s.id and (log or ImLog())[s.id] then QK.Compat:FokusSetzen(s.id) end
  if QK.Pfeil then QK.Pfeil:Aktualisieren() end
  if QK.db.vorlesen then QK:Sprechen(GD.Beschreibung(s)) end
end

-- Schritt von Hand weiter oder zurück
function GD:Weiter(richtung)
  local g, a = self:Aktiv()
  if not g then return end
  if (richtung or 1) > 0 then
    a.manuell[a.schritt] = true
    a.schritt = a.schritt + 1
  else
    a.schritt = math.max(1, a.schritt - 1)
    a.manuell[a.schritt] = nil
  end
  if a.schritt > #g.schritte then self:Pruefen() return end
  self:Fuehren(g.schritte[a.schritt])
  self:ZeileZeichnen()
  if QK.Assistent:BereichOffen("guides") then QK.Assistent:Auffrischen() end
end

---------------------------------------------------------------------------
-- Aufnehmen: aus dem eigenen Spielen einen Guide machen
---------------------------------------------------------------------------
local vorher
function GD:Aufnehmen(an)
  if an == nil then an = not QK.char.aufnahme end
  if an then
    QK.char.aufnahme = { titel = (L"Mein Guide %s"):format(date("%d.%m.")), schritte = {} }
    vorher = ImLog()
    QK:Meldung(L"Aufnahme läuft: Annehmen, Erledigen und Abgeben werden mitgeschrieben. /qk guide aufnehmen beendet sie.")
  else
    local r = QK.char.aufnahme
    QK.char.aufnahme = nil
    if r and #r.schritte > 0 then
      local liste = Liste()
      liste[#liste + 1] = r
      QK:Meldung(L"Aufnahme gespeichert: „%s“ mit %d Schritten. Teilen unter Guides.", r.titel, #r.schritte)
    else
      QK:Meldung(L"Aufnahme beendet, nichts aufgenommen.")
    end
  end
end

local function Punkt(s)
  local karte = QK.Kompass:Karte()
  local x, y = QK.Kompass:Spieler()
  if karte and x then s.karte, s.x, s.y = karte, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000 end
  return s
end

function GD:AufnahmePruefen()
  local r = QK.char.aufnahme
  if not r then return end
  local jetzt = ImLog()
  vorher = vorher or jetzt
  local neu = {}
  for id, q in pairs(jetzt) do
    if not vorher[id] then neu[#neu + 1] = Punkt({ art = "A", id = id, text = q.titel }) end
    if q.fertig and vorher[id] and not vorher[id].fertig then neu[#neu + 1] = Punkt({ art = "C", id = id }) end
  end
  for id in pairs(vorher) do
    if not jetzt[id] and QK.Compat:IstErledigt(id) then neu[#neu + 1] = Punkt({ art = "T", id = id }) end
  end
  table.sort(neu, function(a, b) return a.id < b.id end)
  for _, s in ipairs(neu) do r.schritte[#r.schritte + 1] = s end
  -- vorher als Kopie mit fertig-Stand merken
  vorher = {}
  for id, q in pairs(jetzt) do vorher[id] = { fertig = q.fertig } end
end

---------------------------------------------------------------------------
-- An die Gruppe senden und empfangen (unsichtbare Addon-Nachrichten)
---------------------------------------------------------------------------
local PRAEFIX = "QKGuide"
local eingang = {}
function GD:Senden(nr)
  local g = Liste()[nr]
  if not g then return false end
  local kanal = (IsInRaid and IsInRaid()) and "RAID" or ((IsInGroup and IsInGroup()) and "PARTY") or nil
  if not kanal then QK:Meldung(L"Du bist in keiner Gruppe.") return false end
  local fn = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  if not fn then return false end
  local text = GD.Text(g)
  local teile = {}
  for i = 1, #text, 230 do teile[#teile + 1] = text:sub(i, i + 229) end
  for i, t in ipairs(teile) do pcall(fn, PRAEFIX, ("%d/%d:%s"):format(i, #teile, t), kanal) end
  QK:Meldung(L"Guide „%s“ an die Gruppe geschickt.", g.titel)
  return true
end

function GD:Empfangen(praefix, text, _, absender)
  if praefix ~= PRAEFIX or not text or not absender then return end
  local name = Ambiguate and Ambiguate(absender, "short") or absender
  if name == UnitName("player") then return end
  local i, n, teil = text:match("^(%d+)/(%d+):(.*)$")
  i, n = tonumber(i), tonumber(n)
  if not i or n > 200 then return end
  if i == 1 then eingang[name] = {} end
  local e = eingang[name]
  if not e then return end
  e[i] = teil
  if i == n then
    eingang[name] = nil
    local ganz = table.concat(e)
    local g = GD.Lesen(ganz)
    if g then
      GD.angebot = { von = name, text = ganz, titel = g.titel }
      QK:Meldung(L"%s schickt dir den Guide „%s“. /qk guide annehmen übernimmt ihn.", name, g.titel)
    end
  end
end

---------------------------------------------------------------------------
-- Zeile unter der Liste
---------------------------------------------------------------------------
local zeile
function GD:ZeileZeichnen()
  local g, a = self:Aktiv()
  if not g or not QK.db.guideZeile then if zeile then zeile:Hide() end return end
  local liste = _G.QuestkompassListe
  if not liste then return end
  if not zeile then
    zeile = CreateFrame("Button", "QuestkompassGuideZeile", UIParent)
    zeile:SetHeight(30)
    UI.Rahmen(zeile, 0.6)
    zeile.text = UI.Text(zeile, "GameFontHighlightSmall")
    zeile.text:SetPoint("TOPLEFT", 6, -4)
    zeile.text:SetPoint("BOTTOMRIGHT", -6, 4)
    zeile.text:SetJustifyV("TOP")
    zeile:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    zeile:SetScript("OnClick", function(_, taste)
      if taste == "RightButton" then GD:Weiter(1) else QK.Assistent:Bereich("guides") end
    end)
    zeile:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(L"Guide", unpack(QK.farben.gold))
      GameTooltip:AddLine(L"Klick: Guide öffnen · Rechtsklick: Schritt überspringen", 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end)
    zeile:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  zeile:ClearAllPoints()
  zeile:SetPoint("TOPLEFT", liste, "BOTTOMLEFT", 0, -4)
  zeile:SetPoint("TOPRIGHT", liste, "BOTTOMRIGHT", 0, -4)
  zeile:SetScale(liste:GetScale() or 1)
  local s = g.schritte[a.schritt]
  zeile.text:SetText(QK.gold .. ("%d/%d|r "):format(a.schritt, #g.schritte) .. GD.Beschreibung(s)
    .. (s.hinweis and ("\n|cffbfbfbf" .. s.hinweis .. "|r") or ""))
  zeile:SetHeight(s.hinweis and 42 or 26)
  zeile:SetShown(liste:IsShown())
end

---------------------------------------------------------------------------
-- Bereich „Guides“ im Hauptfenster
---------------------------------------------------------------------------
GD.BEISPIEL = table.concat({
  "Guide: Beispiel",
  "Autor: Questkompass",
  "Beschreibung: So sieht ein Guide aus. Ersetze die Nummern durch echte Quests.",
  "N Sprich mit dem Questgeber am Brunnen.",
  "G 45.0 60.0 Brunnen",
  "A 747 Die Jagd beginnt",
  "C 747",
  "T 747",
  "S 3",
}, "\n")

local rahmen, modus, gewaehlt = nil, "liste", 1
local function Knopf(f, text, breite, fn)
  local k = QK.FlachKnopf(f)
  k:SetSize(breite, 22)
  k:SetText(text)
  k:SetScript("OnClick", fn)
  return k
end

local function Holen()
  if rahmen then return rahmen end
  local f = CreateFrame("Frame", "QuestkompassGuides", UIParent)
  f:SetSize(600, 440)
  f:Hide()
  f.kopf = UI.Text(f, "GameFontHighlightSmall", "", 570)
  f.kopf:SetPoint("TOPLEFT", 14, -12)
  f.kopf:SetJustifyV("TOP")
  local rolle = CreateFrame("ScrollFrame", "QuestkompassGuidesRolle", f, "UIPanelScrollFrameTemplate")
  UI.Bildlauf(rolle)
  rolle:SetPoint("TOPLEFT", 14, -56)
  rolle:SetPoint("BOTTOMRIGHT", -30, 74)
  local feld = CreateFrame("EditBox", "QuestkompassGuidesText", rolle)
  feld:SetMultiLine(true)
  feld:SetFontObject(ChatFontNormal or "GameFontHighlightSmall")
  feld:SetWidth(560)
  feld:SetAutoFocus(false)
  feld:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  UI.Schreibschutz(feld)
  rolle:SetScrollChild(feld)
  f:SetScript("OnSizeChanged", function(self, w)
    if type(w) == "number" and w > 200 then feld:SetWidth(w - 60); self.kopf:SetWidth(w - 30) end
  end)
  f.feld = feld
  local function reihe(y, knoepfe)
    local x = 14
    for _, k in ipairs(knoepfe) do
      local b = Knopf(f, k[1], k[2], k[3])
      b:SetPoint("BOTTOMLEFT", x, y)
      x = x + k[2] + 6
      f[k[4]] = b
    end
  end
  reihe(42, {
    { L"Vorheriger", 90, function() gewaehlt = math.max(1, gewaehlt - 1); modus = "liste"; GD:Zeichnen() end, "vor" },
    { L"Nächster", 90, function() gewaehlt = math.min(#Liste(), gewaehlt + 1); modus = "liste"; GD:Zeichnen() end, "nach" },
    { L"Starten", 90, function()
      local _, a = GD:Aktiv()
      if a and a.nr == gewaehlt then GD:Beenden() else GD:Starten(gewaehlt) end
      GD:Zeichnen()
    end, "start" },
    { L"Als Text", 90, function() modus = "text"; GD:Zeichnen() end, "export" },
    { L"Senden", 80, function() GD:Senden(gewaehlt) end, "senden" },
    { L"Löschen", 80, function() if GD:Loeschen(gewaehlt) then gewaehlt = math.max(1, gewaehlt - 1) end; GD:Zeichnen() end, "loeschen" },
  })
  reihe(12, {
    { L"Guide einfügen", 120, function() modus = "import"; f.importBereit = nil; GD:Zeichnen() end, "einfuegen" },
    { L"Beispiel", 90, function() modus = "beispiel"; GD:Zeichnen() end, "beispiel" },
    { L"Aufnehmen", 110, function() GD:Aufnehmen(); GD:Zeichnen() end, "aufnehmen" },
    { L"Übernehmen", 110, function()
      local g, fehler = GD:Importieren(f.feld:GetText())
      if g then
        QK:Meldung(L"Guide „%s“ mit %d Schritten übernommen.", g.titel, #g.schritte)
        gewaehlt, modus = #Liste(), "liste"
        for i, x in ipairs(Liste()) do if x == g then gewaehlt = i end end
      else
        QK:Meldung(fehler)
      end
      GD:Zeichnen()
    end, "ok" },
  })
  rahmen = f
  return f
end

-- Übersicht des gewählten Guides als Text
function GD:UebersichtText(nr)
  local g = Liste()[nr]
  if not g then return "" end
  local _, a = self:Aktiv()
  local aktiv = a and a.nr == nr
  local log = ImLog()
  local t = { g.titel .. (g.autor and (" · " .. g.autor) or "") .. (g.stufe and (" · " .. (L"Stufe %s"):format(g.stufe)) or "") }
  if g.text then t[#t + 1] = g.text end
  t[#t + 1] = ""
  for i, s in ipairs(g.schritte) do
    local zeichen = "  "
    if aktiv and i < a.schritt then zeichen = "✓ "
    elseif aktiv and i == a.schritt then zeichen = "▶ "
    elseif not aktiv and s.id and GD.Erledigt(s, log) then zeichen = "✓ " end
    t[#t + 1] = ("%s%d. %s"):format(zeichen, i, GD.Beschreibung(s))
    if s.hinweis then t[#t + 1] = "      " .. s.hinweis end
  end
  return table.concat(t, "\n")
end

function GD:Zeichnen()
  if not rahmen or not rahmen:IsShown() and not QK.Assistent:BereichOffen("guides") then return end
  local f = rahmen
  local liste = Liste()
  gewaehlt = math.max(1, math.min(gewaehlt, #liste))
  local _, a = self:Aktiv()
  local leer = #liste == 0
  for _, k in ipairs({ "vor", "nach", "start", "export", "senden", "loeschen" }) do f[k]:SetShown(not leer) end
  f.start:SetText(a and a.nr == gewaehlt and L"Beenden" or L"Starten")
  f.aufnehmen:SetText(QK.char.aufnahme and L"Aufnahme beenden" or L"Aufnehmen")
  f.ok:SetShown(modus == "import" or modus == "beispiel")
  if modus == "import" or modus == "beispiel" then
    f.kopf:SetText(L"Füge hier einen Guide ein (Strg+V) und klick auf „Übernehmen“. Jede Zeile ist ein Schritt: A annehmen, C erledigen, T abgeben, G Koordinaten, S Stufe, N Hinweis.")
    f.feld.nurLesen = false
    f.feld.inhalt = nil
    if modus == "beispiel" then f.feld:SetText(GD.BEISPIEL); f.importBereit = true
    elseif not f.importBereit then f.feld:SetText(""); f.importBereit = true end
    f.feld:SetFocus()
    return
  end
  f.importBereit = nil
  if leer then
    f.kopf:SetText(L"Noch keine Guides. Füge einen Guide ein, den dir jemand gegeben hat, oder nimm beim Spielen selbst einen auf.")
    UI.Lesetext(f.feld, "")
    return
  end
  if modus == "text" then
    f.kopf:SetText(L"Der Guide als Text. Ein Klick markiert alles, Strg+C kopiert. So gibst du ihn weiter.")
    UI.Lesetext(f.feld, GD.Text(liste[gewaehlt]))
    f.feld:SetFocus()
    f.feld:HighlightText()
    modus = "liste"
    return
  end
  f.kopf:SetText((L"Guide %d von %d"):format(gewaehlt, #liste) .. (a and a.nr == gewaehlt and (" · " .. L"läuft") or "")
    .. (QK.char.aufnahme and (" · " .. (L"Aufnahme: %d Schritte"):format(#QK.char.aufnahme.schritte)) or ""))
  UI.Lesetext(f.feld, self:UebersichtText(gewaehlt))
end

function GD:Anmelden()
  QK.Assistent:BereichAnmelden("guides", L"Guides", Holen, function() GD:Zeichnen() end)
end
function GD:Neubauen() rahmen = nil end

function GD:Zeigen(art)
  if art then modus = art end
  QK.Assistent:Bereich("guides")
end

function GD:Anwenden() self:ZeileZeichnen() end

function GD:Start()
  self:Anmelden()
  -- Quest-Nummer im Tooltip: die braucht, wer Guides schreibt
  QK:Haken("tooltip", function(tooltip, id)
    if id then tooltip:AddDoubleLine(L"Quest-Nummer", tostring(id), 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
  end)
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PRAEFIX)
  elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PRAEFIX) end
  QK:Ereignis("CHAT_MSG_ADDON", function(...) GD:Empfangen(...) end)
  local geplant = false
  local function planen()
    if geplant then return end
    geplant = true
    C_Timer.After(0.5, function()
      geplant = false
      QK:Sicher("Guide", GD.AufnahmePruefen, GD)
      QK:Sicher("Guide", GD.Pruefen, GD)
    end)
  end
  QK:Ereignis("QUEST_LOG_UPDATE", planen)
  QK:Ereignis("PLAYER_LEVEL_UP", planen)
  QK:Ereignis("PLAYER_ENTERING_WORLD", function() vorher = nil; planen() end)
  -- Koordinaten-Schritte: regelmäßig nachsehen
  local uhr, takt = CreateFrame("Frame"), 0
  uhr:SetScript("OnUpdate", function(_, el)
    takt = takt + (el or 0)
    if takt < 1 then return end
    takt = 0
    local g, a = GD:Aktiv()
    local s = g and g.schritte[a.schritt]
    if s and s.art == "G" then QK:Sicher("Guide", GD.Pruefen, GD) end
  end)
end

QK:Befehl({ "guide", "guides" }, function(rest)
  local wort, arg = (rest or ""):match("^(%S*)%s*(.-)$")
  wort = (wort or ""):lower()
  if wort == "" or wort == "liste" or wort == "list" then GD:Zeigen("liste")
  elseif wort == "einfuegen" or wort == "import" then GD:Zeigen("import")
  elseif wort == "start" then
    if not GD:Starten(tonumber(arg) or 1) then QK:Meldung(L"Diesen Guide gibt es nicht.") end
  elseif wort == "stop" or wort == "ende" then GD:Beenden(); QK:Meldung(L"Guide beendet.")
  elseif wort == "weiter" or wort == "next" then GD:Weiter(1)
  elseif wort == "zurueck" or wort == "back" then GD:Weiter(-1)
  elseif wort == "aufnehmen" or wort == "record" then GD:Aufnehmen()
  elseif wort == "senden" or wort == "send" then
    local _, a = GD:Aktiv()
    GD:Senden(tonumber(arg) or (a and a.nr) or 1)
  elseif wort == "annehmen" or wort == "accept" then
    if GD.angebot then
      local g = GD:Importieren(GD.angebot.text)
      if g then QK:Meldung(L"Guide „%s“ mit %d Schritten übernommen.", g.titel, #g.schritte) end
      GD.angebot = nil
    else
      QK:Meldung(L"Gerade schickt dir niemand einen Guide.")
    end
  else
    QK:Meldung(L"/qk guide [einfuegen | start N | stop | weiter | zurueck | aufnehmen | senden | annehmen]")
  end
end, L"/qk guide – Guides einfügen, starten, aufnehmen und teilen")
QK.tasten.guideWeiter = function() GD:Weiter(1) end
