-- Questkompass: lernt beim Spielen. Fundorte von Questzielen (Weltkarte und Pfeil), Restzeit je Ziel,
-- Fallrate von Beutezielen, Wiederkehr von Sammelobjekten, Questketten und Questgeber.
-- Alles bleibt in deinen eigenen Daten (kontoweit, damit Twinks profitieren).
local _, QK = ...
local LE = QK:Modul("Lernen")
local L = QK.L

QK.STANDARD.fundorte = true          -- gelernte Fundorte auf der Weltkarte und als Pfeilziel
QK.STANDARD.restzeit = true          -- „noch etwa 4 Min.“ unter dem Ziel
QK.STANDARD.fallrate = true          -- Fallrate im Tooltip
QK.STANDARD.questketten = true       -- „Teil 2 von 5“
QK.STANDARD.geberMerken = true       -- Questgeber mit offenen Angeboten merken

local MAX_ORTE = 25

local function Daten()
  QK.root.lernen = QK.root.lernen or {}
  local d = QK.root.lernen
  d.orte = d.orte or {}; d.fall = d.fall or {}; d.wieder = d.wieder or {}
  d.ketten = d.ketten or {}; d.geber = d.geber or {}; d.zaehler = d.zaehler or {}
  return d
end
LE.Daten = Daten

local function Schluessel(id, nr) return id .. "." .. nr end

-- Tempo dieser Sitzung je Ziel: { ist0, t0, ist, t }
local tempo = {}
LE.tempo = tempo
local stand = {}            -- letzter Stand je Ziel, um Fortschritt zu erkennen

local function Position()
  QK.Kompass:Auffrischen(GetTime())
  local karte = QK.Kompass:Karte()
  local x, y = QK.Kompass:Spieler()
  if karte and x then return karte, x, y end
end

---------------------------------------------------------------------------
-- Fortschritt erkennen
---------------------------------------------------------------------------
function LE:Pruefen()
  for _, q in ipairs(QK.Compat:Questlog()) do
    for nr, z in ipairs(q.ziele) do
      local key = Schluessel(q.id, nr)
      local alt = stand[key]
      if z.ist and alt and z.ist > alt then self:Fortschritt(q, nr, z, z.ist - alt) end
      stand[key] = z.ist
    end
  end
end

function LE:Fortschritt(q, nr, z, mehr)
  local key = Schluessel(q.id, nr)
  local jetzt = GetTime()
  local t = tempo[key]
  if not t then tempo[key] = { ist0 = z.ist - mehr, t0 = jetzt, ist = z.ist, t = jetzt }
  else t.ist, t.t = z.ist, jetzt end
  if QK.db.zielVorlesen and QK.db.vorlesen then
    QK:Sprechen((z.ist and z.soll) and ("%s %d / %d"):format(z.text, z.ist, z.soll) or z.text)
  end
  local d = Daten()
  d.zaehler[z.art or "sonst"] = (d.zaehler[z.art or "sonst"] or 0) + mehr
  local f = d.fall[key]
  if f and (z.art == "item") then f.f = (f.f or 0) + mehr end
  local karte, x, y = Position()
  if not karte then return end
  local orte = d.orte[key] or {}
  d.orte[key] = orte
  local zeit = time()
  -- Wiederkehr: Sammelobjekt an fast derselben Stelle wie vorher
  if z.art == "object" then
    for _, o in ipairs(orte) do
      if o[1] == karte and QK.Kompass:Abstand(o[2], o[3], x, y) < 25 and o[4] and zeit - o[4] > 20 and zeit - o[4] < 3600 then
        local w = d.wieder[key] or {}
        d.wieder[key] = w
        w[#w + 1] = zeit - o[4]
        if #w > 10 then table.remove(w, 1) end
        break
      end
    end
  end
  for _, o in ipairs(orte) do
    if o[1] == karte and QK.Kompass:Abstand(o[2], o[3], x, y) < 12 then o[4] = zeit return end
  end
  orte[#orte + 1] = { karte, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000, zeit }
  if #orte > MAX_ORTE then table.remove(orte, 1) end
end

-- Beutefenster: zählt Versuche für offene Gegenstandsziele
function LE:Gepluendert()
  local d = Daten()
  for _, q in ipairs(QK.Compat:Questlog()) do
    for nr, z in ipairs(q.ziele) do
      if z.art == "item" and not z.fertig then
        local key = Schluessel(q.id, nr)
        local f = d.fall[key] or { p = 0, f = 0 }
        d.fall[key] = f
        f.p = f.p + 1
      end
    end
  end
end

---------------------------------------------------------------------------
-- Auswertung
---------------------------------------------------------------------------
function LE:Restzeit(id, nr, ziel)
  local t = tempo[Schluessel(id, nr)]
  if not t or not ziel or not ziel.ist or not ziel.soll or ziel.fertig then return nil end
  local geschafft, dauer = (t.ist or 0) - (t.ist0 or 0), (t.t or 0) - (t.t0 or 0)
  if geschafft < 2 or dauer < 10 then return nil end
  local rest = (ziel.soll - ziel.ist) * dauer / geschafft
  if rest <= 0 then return nil end
  return rest
end

-- Kleinste Restzeit aller offenen Ziele zusammen (Summe), nil ohne Messung
function LE:QuestRest(q)
  local summe
  for nr, z in ipairs(q.ziele or {}) do
    local r = self:Restzeit(q.id, nr, z)
    if r then summe = (summe or 0) + r end
  end
  return summe
end

-- Fallrate: Funde pro Plünderung (nil, solange es zu wenige Versuche gibt)
function LE:Fallrate(id, nr)
  local f = Daten().fall[Schluessel(id, nr)]
  if not f or (f.p or 0) < 5 or (f.f or 0) == 0 then return nil end
  return f.f / f.p
end

function LE:Wiederkehr(id, nr)
  local w = Daten().wieder[Schluessel(id, nr)]
  if not w or #w < 2 then return nil end
  local s = 0
  for _, v in ipairs(w) do s = s + v end
  return s / #w
end

-- Gelernte Orte einer Quest auf einer Karte; nurOffen: nur Ziele, die noch fehlen
function LE:Orte(id, karte, nurOffen, ziele)
  local d = Daten()
  local liste = {}
  for nr = 1, 10 do
    local orte = d.orte[Schluessel(id, nr)]
    if orte and not (nurOffen and ziele and ziele[nr] and ziele[nr].fertig) then
      for _, o in ipairs(orte) do
        if not karte or o[1] == karte then liste[#liste + 1] = { x = o[2], y = o[3], nr = nr } end
      end
    end
  end
  return liste
end

---------------------------------------------------------------------------
-- Questketten
---------------------------------------------------------------------------
local letzteAbgabe
function LE:Abgegeben(id)
  if id then letzteAbgabe = { id = id, t = GetTime() } end
end

function LE:Angenommen(id)
  if not id or not letzteAbgabe or GetTime() - letzteAbgabe.t > 90 then return end
  local d = Daten()
  if letzteAbgabe.id ~= id and d.ketten[letzteAbgabe.id] ~= id then d.ketten[id] = letzteAbgabe.id end
  letzteAbgabe = nil
end

-- Teil n von m (m = bekannte Länge, voll = Ende bekannt)
function LE:Kette(id)
  local k = Daten().ketten
  local zurueck, x, schutz = 0, id, 0
  while k[x] and schutz < 30 do x = k[x]; zurueck = zurueck + 1; schutz = schutz + 1 end
  local nach = {}
  for neu, alt in pairs(k) do nach[alt] = neu end
  local vor, y = 0, id
  schutz = 0
  while nach[y] and schutz < 30 do y = nach[y]; vor = vor + 1; schutz = schutz + 1 end
  if zurueck + vor == 0 then return nil end
  return zurueck + 1, zurueck + vor + 1
end

---------------------------------------------------------------------------
-- Questgeber
---------------------------------------------------------------------------
local function Angebote()
  local t = {}
  if C_GossipInfo and C_GossipInfo.GetAvailableQuests then
    local ok, liste = pcall(C_GossipInfo.GetAvailableQuests)
    if ok and type(liste) == "table" then
      for _, e in ipairs(liste) do if e.title then t[#t + 1] = QK.Text(e.title) end end
    end
  end
  if #t == 0 and GetNumAvailableQuests then
    for i = 1, (QK.Zahl(GetNumAvailableQuests()) or 0) do
      local titel = QK.Text(GetAvailableTitle and GetAvailableTitle(i))
      if titel then t[#t + 1] = titel end
    end
  end
  return t
end

function LE:GeberGesehen(detail)
  if not QK.db.geberMerken then return end
  local name = QK.Text(UnitName and UnitName("npc"))
  if not name then return end
  local angebote = Angebote()
  if detail then
    local titel = QK.Text(GetTitleText and GetTitleText())
    if titel then angebote = { titel } end
  end
  local karte, x, y = Position()
  if not karte then return end
  local d = Daten()
  d.geber[karte] = d.geber[karte] or {}
  local g = d.geber[karte][name] or { angebote = {} }
  g.x, g.y = x, y
  if not detail then wipe(g.angebote) end
  for _, t in ipairs(angebote) do g.angebote[t] = true end
  d.geber[karte][name] = g
end

-- Nach dem Annehmen: Angebot beim Geber streichen
function LE:AngebotWeg(titel)
  if not titel then return end
  for _, liste in pairs(Daten().geber) do
    for _, g in pairs(liste) do g.angebote[titel] = nil end
  end
end

function LE:Geber(karte)
  local liste = {}
  for name, g in pairs(Daten().geber[karte or QK.Kompass:Karte() or 0] or {}) do
    local titel = {}
    for t in pairs(g.angebote) do titel[#titel + 1] = t end
    if #titel > 0 then
      table.sort(titel)
      liste[#liste + 1] = { name = name, x = g.x, y = g.y, angebote = titel }
    end
  end
  table.sort(liste, function(a, b) return a.name < b.name end)
  return liste
end

function LE:GeberAusgeben()
  local liste = self:Geber()
  if #liste == 0 then QK:Meldung(L"Hier kennst du keine Questgeber mit offenen Angeboten.") return end
  QK:Meldung(L"Questgeber mit offenen Angeboten hier:")
  for _, g in ipairs(liste) do
    DEFAULT_CHAT_FRAME:AddMessage(("  %s (%.0f, %.0f): %s"):format(g.name, g.x * 100, g.y * 100, table.concat(g.angebote, ", ")))
  end
end

---------------------------------------------------------------------------
-- Weltkarte: gelernte Fundorte offener Ziele als Punkte
---------------------------------------------------------------------------
local punkte = {}
function LE:KarteZeichnen()
  for _, p in ipairs(punkte) do p:Hide() end
  if not QK.db.fundorte or not WorldMapFrame or not WorldMapFrame:IsShown() then return end
  local kind = WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child
  local karte = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  if not kind or not karte then return end
  local b, h = kind:GetWidth() or 0, kind:GetHeight() or 0
  if b <= 0 then return end
  local n = 0
  for _, q in ipairs(QK.Compat:Questlog()) do
    if not q.fertig then
      for _, o in ipairs(self:Orte(q.id, karte, true, q.ziele)) do
        n = n + 1
        local p = punkte[n]
        if not p then
          p = kind:CreateTexture(nil, "OVERLAY")
          p:SetTexture("Interface\\Buttons\\WHITE8X8")
          punkte[n] = p
        end
        p:SetSize(b / 140, b / 140)
        p:SetVertexColor(QK.farben.gold[1], QK.farben.gold[2], QK.farben.gold[3], 0.55)
        p:ClearAllPoints()
        p:SetPoint("CENTER", kind, "TOPLEFT", o.x * b, -o.y * h)
        p:Show()
      end
    end
  end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
function LE:Start()
  local geplant = false
  QK:Ereignis("QUEST_LOG_UPDATE", function()
    if geplant then return end
    geplant = true
    C_Timer.After(0.3, function() geplant = false; QK:Sicher("Lernen", LE.Pruefen, LE) end)
  end)
  QK:Ereignis("LOOT_OPENED", function() LE:Gepluendert() end)
  QK:Ereignis("QUEST_TURNED_IN", function(id) LE:Abgegeben(tonumber(id)) end)
  QK:Ereignis("QUEST_ACCEPTED", function(a, b)
    local id = tonumber(b) or tonumber(a)
    LE:Angenommen(id)
    LE:AngebotWeg(id and QK.Compat.titel and QK.Compat.titel[id])
  end)
  QK:Ereignis("GOSSIP_SHOW", function() LE:GeberGesehen() end)
  QK:Ereignis("QUEST_GREETING", function() LE:GeberGesehen() end)
  QK:Ereignis("QUEST_DETAIL", function() LE:GeberGesehen(true) end)
  if WorldMapFrame and WorldMapFrame.HookScript then
    WorldMapFrame:HookScript("OnShow", function() QK:Sicher("Fundorte", LE.KarteZeichnen, LE) end)
    if hooksecurefunc and WorldMapFrame.OnMapChanged then
      hooksecurefunc(WorldMapFrame, "OnMapChanged", function() QK:Sicher("Fundorte", LE.KarteZeichnen, LE) end)
    end
  end
  -- Pfeilziel: Quests ohne Kartenpunkt bekommen den nächsten gelernten Fundort
  QK:Haken("ziele", function(karte, ziele)
    if not QK.db.fundorte then return end
    local px, py = QK.Kompass:Spieler()
    for _, q in ipairs(QK.Compat:Questlog()) do
      if not ziele[q.id] and not q.fertig then
        local bester, abstand
        for _, o in ipairs(LE:Orte(q.id, karte, true, q.ziele)) do
          local a = px and QK.Kompass:Abstand(px, py, o.x, o.y) or 0
          if not abstand or a < abstand then bester, abstand = o, a end
        end
        if bester then ziele[q.id] = { bester.x, bester.y } end
      end
    end
  end)
  QK:Haken("zeilen", function(q)
    if not QK.db.restzeit then return end
    local r = LE:QuestRest(q)
    if r and r > 20 then return { (L"noch etwa %s"):format(QK:DauerText(r)), QK.farben.grau } end
  end)
  QK:Haken("marke", function(q)
    if not QK.db.questketten then return end
    local n, m = LE:Kette(q.id)
    if n then return (L"Teil %d von %d"):format(n, m) end
  end)
  QK:Haken("listentipp", function(tooltip, q)
    for nr, z in ipairs(q.ziele or {}) do
      local f = QK.db.fallrate and LE:Fallrate(q.id, nr)
      if f and not z.fertig then
        tooltip:AddDoubleLine(z.text, (L"fällt bei etwa jedem %d."):format(math.max(1, math.floor(1 / f + 0.5))), 0.6, 0.6, 0.6, 0.85, 0.85, 0.85)
      end
      local w = LE:Wiederkehr(q.id, nr)
      if w and not z.fertig then
        tooltip:AddDoubleLine(z.text, (L"kommt nach etwa %s wieder"):format(QK:DauerText(w)), 0.6, 0.6, 0.6, 0.85, 0.85, 0.85)
      end
    end
  end)
end

QK:Befehl({ "questgeber", "questgivers" }, function() LE:GeberAusgeben() end, L"/qk questgeber – bekannte Questgeber mit offenen Angeboten hier")
