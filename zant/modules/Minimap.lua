-- zant, module Boutons de minimap : range dans un tiroir les boutons que les addons posent autour
-- de la minimap. Quatre sources, dans cet ordre : la bibliothèque LibDBIcon-1.0 (embarquée par
-- d'autres addons), les cadres que Virgile a nommés à la main, les boutons faits à la main par des
-- addons installés (noms prouvés, MinimapRegles.lua), et une détection prudente parmi les enfants
-- de la minimap (cadres nommés, boutons, petits, hors éléments du jeu ; elle se coupe dans la page).
--
-- Le tiroir s'ouvre par un petit bouton rond, déplaçable, du côté choisi dans la page (ou du côté
-- où il y a de la place). En option (oui par défaut), le menu « Add-ons » du jeu entre aussi dans le
-- tiroir : une icône à nous par addon inscrit à ce menu qui n'a pas déjà son bouton dans le tiroir,
-- et le bouton du jeu (AddonCompartmentFrame) est rendu invisible : transparence et souris
-- seulement, rien de remplacé. La liste du jeu est seulement lue, jamais modifiée.
--
-- Finition (0.5.4, jamais vue en jeu) : le tiroir a le cadre bordé d'or de la fenêtre d'émotes, une
-- case dessinée par icône, une lueur sous la souris, un fondu court à l'ouverture et à la fermeture,
-- et le bouton rond s'allume quand le tiroir est ouvert. Tout cela est fait de textures à nous et de
-- l'opacité de notre panneau : rien n'est écrit ni accroché sur les boutons des autres addons.
--
-- Prendre un bouton = mémoriser parent, points d'ancrage, échelle, strate, niveau et scripts de
-- glisser, puis le parenter au tiroir. Rendre = tout remettre à l'identique. On ne remplace jamais
-- une méthode du bouton : si son addon le replace, hooksecurefunc nous prévient et on le remet,
-- quelques fois, puis on l'abandonne (MinimapRegles.lua).
--
-- On n'utilise pas lib:Lock : elle écrit `lock = true` dans les réglages de l'addon propriétaire
-- (LibDBIcon-1.0.lua:369-377). Les scripts de glisser sont mis de côté le temps du rangement :
-- sinon, glisser un bouton rangé réécrirait sa position de minimap chez son addon (l.195-208).
local _, ns = ...

local R = ns.MinimapRegles
local M = {}
ns.Minimap = M

local ID = "minimap"
local BIBLIOTHEQUE = "LibDBIcon-1.0"
local ANCIEN = "MinimapButtonButton"

-- Habillage du bouton rond : les textures des boutons de minimap du jeu.
local BORDURE = "Interface\\Minimap\\MiniMap-TrackingBorder"                 -- Blizzard_ArtifactUI/Blizzard_ArtifactUI.xml:137
local FOND = "Interface\\Minimap\\UI-Minimap-Background"                     -- Blizzard_WorldMap/Blizzard_WorldMapTemplates.xml:18
local SURBRILLANCE = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"   -- Blizzard_Minimap/Mainline/Minimap.xml:272
local ICONE = "Interface\\Icons\\INV_Misc_Bag_08"                            -- Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua:938
local ICONE_REPLI = "Interface\\Icons\\INV_Misc_QuestionMark"                -- Blizzard_AddOnList/AddonList.lua:394
-- Habillage du tiroir : le même cadre que la petite fenêtre d'émotes (Emotes.lua).
local BORD = "Interface\\Tooltips\\UI-Tooltip-Border"                        -- Blizzard_SharedXML/Backdrop.lua:134
local FOND_SOMBRE = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"   -- Blizzard_SharedXML/Backdrop.lua:28
local OR = ns.Style.OR -- l'or commun de zant (Fenetre.lua)

local reglages
local enMarche = false
local bouton, panneau, texteVide, fondTiroir
local borde = false       -- le tiroir a le cadre bordé du jeu (modèle « BackdropTemplate ») ; sinon liseré uni
local cases = {}          -- nos textures : une case dessinée par icône du tiroir, réemployées
local lueurCase           -- notre texture : la lueur de la case sous la souris
local caseSurvolee        -- rang de la case sous la souris, ou nil
local ouvert = false      -- le tiroir est ouvert (ou en train de s'ouvrir) ; false pendant le fondu de fermeture
local fondu               -- { de = , vers = , debut = } tant qu'un fondu est en cours
local alphaTiroir = 1     -- l'opacité posée sur notre panneau (1 au repos, toujours)
local connus = {}    -- [id] = { id, nom, source, cadre, etat, raison, abandon, reprises }
local pris = {}      -- [cadre] = mémoire de son état d'origine
local accroches = {} -- [cadre] = true : hooksecurefunc déjà posé (il ne se retire pas)
local enCours = false -- réentrance : c'est zant qui déplace, le crochet ne compte pas
local revuePrevue = false
local rappelInscrit = false
local dernierDeplacement = -10
local compartiment -- { alpha = , souris = } : l'état d'origine du bouton « Add-ons » du jeu, tant qu'on le cache
local menu = {}        -- entrées du menu « Add-ons » du jeu : { id, nom, texte, source = "menu", donnees, etat, raison, affichee }
local boutonsMenu = {} -- nos boutons (ordinaires) qui montrent ces entrées dans le tiroir, réemployés
local tailleTiroir = { largeur = 0, hauteur = 0 }

local function secret(valeur)
	return issecretvalue ~= nil and issecretvalue(valeur)
end

-- `menuDansTiroir` remplace l'ancien réglage `cacherCompartiment` (0.4.0), qui n'est plus lu.
-- `menuEcartes` : les entrées du menu « Add-ons » que Virgile ne veut pas dans le tiroir ([id] = true).
-- `opacite` : le cran du fond du tiroir (MinimapRegles.OPACITES).
function M.Reglages()
	if not reglages or ZantDB[ID] ~= reglages then
		reglages = ns.Reglages(ID, { colonnes = R.COLONNES_DEFAUT, laisses = {}, ajoutes = {}, position = {},
			detection = true, menuDansTiroir = true, sens = "auto", menuEcartes = {}, opacite = R.OPACITE_DEFAUT })
	end
	return reglages
end

---------------------------------------------------------------------------
-- LibDBIcon : code d'un autre addon. Existence testée, appels sous pcall.
---------------------------------------------------------------------------
local function appeler(quoi, fonction, ...)
	local ok, resultat = pcall(fonction, ...)
	if not ok then
		ns.Debug("minimap : " .. quoi .. " a échoué : " .. tostring(resultat))
		return nil
	end
	return resultat
end

local function bibliotheque()
	if LibStub == nil then return nil end
	local lib = appeler("LibStub", LibStub, BIBLIOTHEQUE, true)
	if type(lib) ~= "table" or type(lib.GetButtonList) ~= "function" or type(lib.GetMinimapButton) ~= "function" then
		return nil
	end
	return lib
end

---------------------------------------------------------------------------
-- Examiner, mémoriser, prendre, rendre
---------------------------------------------------------------------------
local function examiner(cadre)
	local info = {}
	if type(cadre) ~= "table" or type(cadre.IsForbidden) ~= "function" then
		info.introuvable = true
	elseif cadre:IsForbidden() then
		info.interdit = true
	elseif type(cadre.IsObjectType) ~= "function" or not cadre:IsObjectType("Frame")
		or cadre == UIParent or cadre == Minimap or cadre == panneau or cadre == bouton then
		info.pasUnCadre = true
	else
		local protege = cadre:IsProtected()
		if secret(protege) or protege then info.protege = true end
	end
	return info
end

-- L'état d'origine du bouton, ou nil et la raison ("illisible", "sansPosition").
local function memoriser(cadre)
	local m = {
		parent = cadre:GetParent(), points = {},
		echelle = cadre:GetScale(), strate = cadre:GetFrameStrata(), niveau = cadre:GetFrameLevel(),
		compteur = {},
	}
	if secret(m.echelle) or secret(m.strate) or secret(m.niveau) then return nil, "illisible" end
	for i = 1, cadre:GetNumPoints() do
		local point, relatif, pointRelatif, x, y = cadre:GetPoint(i)
		if secret(point) or secret(relatif) or secret(pointRelatif) or secret(x) or secret(y) or point == nil then
			return nil, "illisible"
		end
		m.points[i] = { point = point, relatif = relatif, pointRelatif = pointRelatif, x = x, y = y }
	end
	if #m.points == 0 then return nil, "sansPosition" end
	return m
end

local synchroniser

local function accrocher(entree)
	local cadre = entree.cadre
	if accroches[cadre] then return end
	accroches[cadre] = true
	hooksecurefunc(cadre, "SetPoint", function()
		if enCours then return end
		local m = pris[cadre]
		-- Déjà abandonné : en combat le bouton reste « pris » jusqu'à la fin (le rendu attend), et un
		-- addon qui le replace à chaque image ferait sinon un message et une attente de plus par image.
		if not m or m.reprisePrevue or m.entree.abandon then return end
		-- L'addon propriétaire vient de replacer son bouton. On le remet à l'image suivante, une fois.
		m.reprisePrevue = true
		m.entree.reprises = (m.entree.reprises or 0) + 1
		local tetu = R.Reprise(m.compteur, GetTime())
		C_Timer.After(0, function()
			m.reprisePrevue = false
			if pris[cadre] ~= m then return end
			if tetu then
				m.entree.abandon = "son addon le replace sans cesse : zant a renoncé"
				ns.Dire("boutons de minimap : « " .. m.entree.nom .. " » est replacé sans cesse par son addon. zant le laisse sur la minimap.")
			end
			ns.QuandPermis(synchroniser)
		end)
	end)
end

local function prendre(entree, m)
	local cadre = entree.cadre
	m.entree = entree
	m.debut, m.fin = cadre:GetScript("OnDragStart"), cadre:GetScript("OnDragStop")
	pris[cadre] = m
	enCours = true
	if m.debut ~= nil then cadre:SetScript("OnDragStart", nil) end
	if m.fin ~= nil then cadre:SetScript("OnDragStop", nil) end
	cadre:SetParent(panneau)
	if m.echelle ~= 1 then cadre:SetScale(1) end
	enCours = false
	accrocher(entree)
end

local function rendre(cadre)
	local m = pris[cadre]
	pris[cadre] = nil
	enCours = true
	cadre:SetParent(m.parent)
	cadre:ClearAllPoints()
	for _, p in ipairs(m.points) do
		cadre:SetPoint(p.point, p.relatif, p.pointRelatif, p.x, p.y)
	end
	if cadre:GetScale() ~= m.echelle then cadre:SetScale(m.echelle) end
	if cadre:GetFrameStrata() ~= m.strate then cadre:SetFrameStrata(m.strate) end
	if cadre:GetFrameLevel() ~= m.niveau then cadre:SetFrameLevel(m.niveau) end
	-- Si son addon a reposé un script entre-temps, c'est le sien qui reste.
	if m.debut ~= nil and cadre:GetScript("OnDragStart") == nil then cadre:SetScript("OnDragStart", m.debut) end
	if m.fin ~= nil and cadre:GetScript("OnDragStop") == nil then cadre:SetScript("OnDragStop", m.fin) end
	enCours = false
end

-- Ce bouton rangé est-il montré par son addon ? Un bouton que son addon cache (LibDBIcon le crée
-- même avec « hide », puis le cache : LibDBIcon-1.0.lua:314-318) reste rangé mais n'a pas d'icône
-- dans le tiroir : il ne prend pas de case et n'est pas compté.
local function affiche(cadre)
	if not pris[cadre] or cadre:IsForbidden() then return false end
	local montre = cadre:IsShown()
	return not secret(montre) and montre == true
end

-- Ce bouton, rangé ou non, est-il montré par son addon ? true, false, ou nil si on ne peut pas le
-- savoir (cadre absent, interdit, réponse illisible). IsShown : SimpleScriptRegionAPIDocumentation.lua:568.
local function montre(cadre)
	if type(cadre) ~= "table" or type(cadre.IsForbidden) ~= "function" or cadre:IsForbidden() then return nil end
	local reponse = cadre:IsShown()
	if secret(reponse) or type(reponse) ~= "boolean" then return nil end
	return reponse
end

---------------------------------------------------------------------------
-- Le menu « Add-ons » du jeu, lu sans rien y changer
---------------------------------------------------------------------------
-- AddonCompartmentFrame (Blizzard_Minimap/Camelot/AddonCompartment.xml:3) garde ses inscrits dans
-- la table ordinaire `registeredAddons` (Mainline/AddonCompartment.lua:10, remplie l.145 et l.162).
-- Chaque inscrit : `text`, `icon` (fichier ou atlas, l.111), `func`, `funcOnEnter`, `funcOnLeave`
-- (l.152-159). LibDBIcon lit la même table de la même façon (LibDBIcon-1.0.lua:29 et 668).
local function cadreDuMenu()
	local cadre = ns.Resoudre("AddonCompartmentFrame")
	if type(cadre) ~= "table" or type(cadre.IsForbidden) ~= "function" or cadre:IsForbidden() then return nil end
	return cadre
end

local function inscritsAuMenu()
	local cadre = cadreDuMenu()
	if not cadre then return nil end
	local inscrits = cadre.registeredAddons
	if secret(inscrits) or type(inscrits) ~= "table" then return nil end
	return inscrits
end

-- Le jeu inscrit sous son titre (addonData.text = title, l.107-110) chaque addon dont la TOC porte
-- un champ AddonCompartmentFunc ; le dossier de l'addon n'est pas dans l'entrée. On le retrouve par
-- le titre, avec les deux fonctions que le jeu emploie lui-même (l.104 et 107), pour comparer aussi
-- le nom du dossier aux noms des boutons. Fonctions absentes : on compare le titre seul.
local function dossiersParTitre()
	local parTitre = {}
	local compter, decrire = ns.Resoudre("C_AddOns.GetNumAddOns"), ns.Resoudre("C_AddOns.GetAddOnInfo")
	if type(compter) ~= "function" or type(decrire) ~= "function" then return parTitre end
	local total = compter()
	if secret(total) or type(total) ~= "number" then return parTitre end
	for i = 1, total do
		local dossier, titre = decrire(i)
		if not secret(dossier) and not secret(titre) and type(dossier) == "string" and type(titre) == "string" then
			parTitre[titre] = dossier
		end
	end
	return parTitre
end

-- Relit le menu du jeu : une entrée par inscrit, « affichée » si son addon n'a pas déjà un bouton
-- visible (dans le tiroir, ou laissé sur la minimap : depuis la 0.4.2, laisser un bouton sur la
-- minimap ne fait plus apparaître une seconde icône du même addon dans le tiroir) et si Virgile ne
-- l'a pas écartée dans la page. Au moindre doute sur le doublon, on montre les deux (MinimapRegles.lua).
local function lireMenu()
	menu = {}
	local r = M.Reglages()
	if not enMarche or r.menuDansTiroir ~= true then return end
	local inscrits = inscritsAuMenu()
	if not inscrits then return end
	-- Les boutons visibles : leurs clés, et, pour LibDBIcon, la table même qu'il a inscrite au
	-- menu pour ce bouton (button.compartmentData, LibDBIcon-1.0.lua:648-659).
	local clesBoutons, inscritesParBouton = {}, {}
	for id, entree in pairs(connus) do
		local cadre = entree.cadre
		if montre(cadre) == true then
			clesBoutons[#clesBoutons + 1] = R.Cle(entree.nom)
			clesBoutons[#clesBoutons + 1] = R.Cle((id:gsub("^cadre:", "")))
			local donnees = cadre.compartmentData
			if not secret(donnees) and type(donnees) == "table" then inscritesParBouton[donnees] = true end
		end
	end
	local dossiers = dossiersParTitre()
	local vus = {}
	for i = 1, #inscrits do
		local donnees = inscrits[i]
		local texte = type(donnees) == "table" and donnees.text or nil
		if texte ~= nil and not secret(texte) and type(texte) == "string" and texte ~= "" then
			local id = R.IdMenu(texte)
			if vus[id] then id = id .. "#" .. i end
			vus[id] = true
			local doublon = inscritesParBouton[donnees] == true
				or R.Doublon({ R.Cle(texte), R.Cle(dossiers[texte]) }, clesBoutons)
			local nom = R.TexteNu(texte)
			local ecartee = type(r.menuEcartes) == "table" and r.menuEcartes[id] == true
			menu[#menu + 1] = {
				id = id, nom = nom ~= "" and nom or texte, texte = texte, source = "menu", donnees = donnees,
				affichee = not doublon and not ecartee,
				etat = doublon and "doublon" or (ecartee and "écarté" or "menu"),
				raison = doublon and "Cet addon a déjà son bouton." or nil,
			}
		end
	end
end

-- Un clic sur une entrée appelle ce que le menu du jeu appellerait : `func(data, menuInputData, menu)`
-- (Blizzard_Menu/Menu.lua:885-893). `data` vaut nil (le jeu crée le bouton sans donnée,
-- AddonCompartment.lua:24 ; MenuUtil.lua:209), `menuInputData` = { context = MenuInputContext.MouseButton
-- (MenuConstants.lua:34 ; MenuTemplates.lua:137), buttonName = le bouton de souris }. Le troisième
-- argument du jeu est son menu ouvert : nous n'en avons pas, on passe nil (les fonctions inscrites
-- par la TOC ne le lisent pas, l.127-129). C'est le code d'un autre addon : pcall, message en debug.
local function cliquerMenu(self, boutonSouris)
	local entree = self.entree
	if not entree or not ns.Actif(ID) then return end
	local fonction = entree.donnees.func
	if type(fonction) ~= "function" then
		ns.Debug("minimap : « " .. entree.nom .. " » n'a pas de fonction de clic dans le menu Add-ons.")
		return
	end
	local contextes = ns.Resoudre("MenuInputContext")
	local contexte = type(contextes) == "table" and contextes.MouseButton or nil
	appeler("le clic du menu Add-ons sur « " .. entree.nom .. " »", fonction, nil,
		{ context = contexte, buttonName = boutonSouris }, nil)
end

-- Survol : le nom de l'addon dans l'infobulle du jeu, puis la fonction de survol de l'addon s'il en
-- a une, appelée comme le jeu avec le bouton survolé (Menu.lua:787 ; AddonCompartment.lua:133-135).
local function survolerMenu(self)
	local entree = self.entree
	if not entree then return end
	local bulle = ns.Resoudre("GameTooltip")
	if type(bulle) == "table" then
		bulle:SetOwner(self, "ANCHOR_LEFT")
		bulle:SetText(entree.texte)
		bulle:AddLine("Menu Add-ons du jeu", 0.6, 0.6, 0.6)
		bulle:Show()
	end
	local fonction = entree.donnees.funcOnEnter
	if type(fonction) == "function" and ns.Actif(ID) then
		appeler("le survol du menu Add-ons sur « " .. entree.nom .. " »", fonction, self)
	end
end

local function quitterMenu(self)
	local entree = self.entree
	local fonction = entree and entree.donnees.funcOnLeave
	if type(fonction) == "function" and ns.Actif(ID) then
		appeler("la sortie du menu Add-ons sur « " .. entree.nom .. " »", fonction, self)
	end
	local bulle = ns.Resoudre("GameTooltip")
	if type(bulle) == "table" then bulle:Hide() end
end

-- Habille un bouton comme un bouton de minimap : fond sombre, icône, anneau doré par-dessus. Mêmes
-- mesures que les boutons faits à la main par les addons installés (31 de côté, anneau de 53 ancré
-- en haut à gauche). Renvoie la texture de l'icône.
local function habiller(cadre)
	cadre:SetSize(R.BOUTON, R.BOUTON)
	cadre:SetHighlightTexture(SURBRILLANCE)

	local fond = cadre:CreateTexture(nil, "BACKGROUND")
	fond:SetTexture(FOND)
	fond:SetSize(20, 20)
	fond:SetPoint("TOPLEFT", 7, -5)

	local icone = cadre:CreateTexture(nil, "ARTWORK")
	icone:SetSize(18, 18)
	icone:SetPoint("TOPLEFT", 7, -6)

	local anneau = cadre:CreateTexture(nil, "OVERLAY")
	anneau:SetTexture(BORDURE)
	anneau:SetSize(53, 53)
	anneau:SetPoint("TOPLEFT")
	return icone
end

-- L'icône d'un inscrit : un atlas s'il existe, sinon un fichier, comme le fait le jeu
-- (AddonCompartment.lua:37-41) ; rien ou illisible : le point d'interrogation. Renvoie ce qui est posé.
local function poserIcone(texture, icone)
	if icone == nil or secret(icone) or (type(icone) ~= "string" and type(icone) ~= "number") then icone = ICONE_REPLI end
	local infoAtlas = ns.Resoudre("C_Texture.GetAtlasInfo")
	if type(icone) == "string" and type(infoAtlas) == "function" and infoAtlas(icone) ~= nil then
		texture:SetAtlas(icone)
		return icone
	end
	texture:SetTexCoord(0, 1, 0, 1)
	-- SetTexture renvoie « success » (SimpleTextureBaseAPIDocumentation.lua:604-619) : icône de repli sinon.
	if texture:SetTexture(icone) == false then
		icone = ICONE_REPLI
		texture:SetTexture(icone)
	end
	return icone
end

-- Le bouton qui montre la `rang`-ième entrée du menu : un Button ordinaire à nous, enfant du tiroir,
-- jamais sécurisé. Tous les boutons de souris comptent, comme dans le menu du jeu (l.26).
local function boutonDuMenu(rang)
	local cadre = boutonsMenu[rang]
	if cadre then return cadre end
	cadre = CreateFrame("Button", nil, panneau)
	cadre.icone = habiller(cadre)
	cadre:RegisterForClicks("AnyUp")
	cadre:SetScript("OnClick", cliquerMenu)
	cadre:SetScript("OnEnter", survolerMenu)
	cadre:SetScript("OnLeave", quitterMenu)
	boutonsMenu[rang] = cadre
	return cadre
end

---------------------------------------------------------------------------
-- Disposer le tiroir
---------------------------------------------------------------------------
local function estNombre(valeur)
	return valeur ~= nil and not secret(valeur) and type(valeur) == "number"
end

-- Ancre le tiroir au bouton rond, du côté choisi (ou de celui où il y a de la place), en entier
-- dans l'écran. Le bouton rond et le tiroir sont enfants de UIParent, à l'échelle 1 : GetCenter
-- (SimpleScriptRegionAPIDocumentation.lua:145) et la taille de UIParent sont dans les mêmes unités.
-- Mesures illisibles : repli sous le bouton, et le jeu garde le tiroir à l'écran (SetClampedToScreen).
local function placerPanneau()
	if not panneau then return end
	local cx, cy = bouton:GetCenter()
	local ecranL, ecranH = UIParent:GetWidth(), UIParent:GetHeight()
	panneau:ClearAllPoints()
	if estNombre(cx) and estNombre(cy) and estNombre(ecranL) and estNombre(ecranH) and ecranL > 0 and ecranH > 0 then
		local cote, dx, dy = R.Placement(M.Reglages().sens, cx, cy, tailleTiroir.largeur, tailleTiroir.hauteur, ecranL, ecranH)
		tailleTiroir.cote = cote
		panneau:SetPoint("CENTER", bouton, "CENTER", dx, dy)
	else
		tailleTiroir.cote = nil
		panneau:SetPoint("TOPRIGHT", bouton, "BOTTOMRIGHT", 0, -R.ECART)
	end
end

-- Une case dessinée derrière chaque icône : des textures à nous, posées sur notre panneau (sous
-- les boutons, qui sont des cadres enfants). Rien n'est posé sur les boutons des autres addons.
local function dessinerCases(positions)
	for i, position in ipairs(positions) do
		local case = cases[i]
		if not case then
			case = panneau:CreateTexture(nil, "ARTWORK")
			case:SetSize(R.CASE, R.CASE)
			case:SetColorTexture(1, 1, 1, 0.05)
			cases[i] = case
		end
		case:ClearAllPoints()
		case:SetPoint("CENTER", panneau, "TOPLEFT", position.x, -position.y)
		case:Show()
	end
	for i = #positions + 1, #cases do cases[i]:Hide() end
	tailleTiroir.positions = positions
	-- La grille a changé : la lueur est reposée au prochain regard.
	caseSurvolee = nil
	lueurCase:Hide()
end

-- La lueur dorée suit la souris de case en case. On ne lit que la souris et la place de notre
-- panneau : GetCursorPosition divisé par GetEffectiveScale, comme le jeu
-- (Blizzard_SharedXML/InputUtil.lua:10-12) ; GetLeft et GetTop : SimpleScriptRegionAPIDocumentation.lua:178
-- et 308. Aucun script des boutons rangés n'est accroché. Mesure illisible : pas de lueur.
local function suivreSouris()
	local rang
	local lire, positions = ns.Resoudre("GetCursorPosition"), tailleTiroir.positions
	if type(lire) == "function" and positions then
		local x, y = lire()
		local echelle, gauche, haut = panneau:GetEffectiveScale(), panneau:GetLeft(), panneau:GetTop()
		if estNombre(x) and estNombre(y) and estNombre(echelle) and estNombre(gauche) and estNombre(haut) and echelle > 0 then
			rang = R.CaseSous(x / echelle - gauche, haut - y / echelle, #positions, M.Reglages().colonnes)
		end
	end
	if rang == caseSurvolee then return end
	caseSurvolee = rang
	if not rang then
		lueurCase:Hide()
		return
	end
	lueurCase:ClearAllPoints()
	lueurCase:SetPoint("CENTER", panneau, "TOPLEFT", positions[rang].x, -positions[rang].y)
	lueurCase:Show()
end

-- Place en grille ce qui a une icône : les boutons rangés que leur addon affiche, et les entrées
-- du menu « Add-ons » sans doublon. Un bouton caché par son addon ne prend pas de case.
local function disposer()
	if not panneau then return end
	local elements = {}
	for _, entree in pairs(connus) do
		local cadre = entree.cadre
		local range = cadre ~= nil and pris[cadre] ~= nil
		local visible = range and affiche(cadre)
		-- Caché par son addon, qu'il soit rangé ou laissé sur la minimap : la page ne le liste pas.
		entree.cache = (range and not visible) or montre(cadre) == false
		if visible then elements[#elements + 1] = entree end
	end
	for _, entree in ipairs(menu) do
		if entree.affichee then elements[#elements + 1] = entree end
	end
	R.Trier(elements)
	local largeur, hauteur, positions = R.Grille(#elements, M.Reglages().colonnes)
	panneau:SetSize(largeur, hauteur)
	tailleTiroir.largeur, tailleTiroir.hauteur = largeur, hauteur
	dessinerCases(positions)
	local rang = 0
	enCours = true
	for i, entree in ipairs(elements) do
		local cadre
		if entree.source == "menu" then
			rang = rang + 1
			cadre = boutonDuMenu(rang)
			cadre.entree = entree
			cadre.iconePosee = poserIcone(cadre.icone, entree.donnees.icon)
			cadre:Show()
		else
			cadre = entree.cadre
			if cadre:GetParent() ~= panneau then cadre:SetParent(panneau) end
		end
		cadre:ClearAllPoints()
		cadre:SetPoint("CENTER", panneau, "TOPLEFT", positions[i].x, -positions[i].y)
	end
	enCours = false
	for i = rang + 1, #boutonsMenu do
		boutonsMenu[i].entree = false
		boutonsMenu[i]:Hide()
	end
	texteVide:SetShown(#elements == 0)
	placerPanneau()
end

-- Le bouton « Add-ons » du jeu : AddonCompartmentFrame, enfant de MinimapCluster
-- (Blizzard_Minimap/Camelot/AddonCompartment.xml:3). Le jeu l'affiche et le cache lui-même avec
-- SetShown (Mainline/AddonCompartment.lua:166-173) : on ne touche donc pas à Show/Hide. On le rend
-- transparent et sourd à la souris, deux réglages que le code du jeu ne modifie jamais sur ce
-- cadre, et on remet les valeurs d'origine. Aucune fonction du jeu n'est remplacée ni accrochée.
-- Il n'est caché que si son contenu est lisible : sinon ses addons ne seraient plus joignables.
local function reglerCompartiment()
	local cadre = cadreDuMenu()
	if not cadre then return end
	local voulu = enMarche and M.Reglages().menuDansTiroir == true and inscritsAuMenu() ~= nil
	if voulu and not compartiment then
		local alpha, souris = cadre:GetAlpha(), cadre:IsMouseEnabled()
		if secret(alpha) or secret(souris) then return end
		compartiment = { alpha = alpha, souris = souris }
		cadre:SetAlpha(0)
		cadre:EnableMouse(false)
	elseif not voulu and compartiment then
		cadre:SetAlpha(compartiment.alpha)
		cadre:EnableMouse(compartiment.souris)
		compartiment = nil
	end
end

-- Met chaque bouton connu dans l'état voulu (rangé ou rendu). Sans effet si tout y est déjà :
-- on peut l'appeler autant qu'on veut. Toujours appelée par ns.QuandPermis.
synchroniser = function()
	if not panneau then return end
	reglerCompartiment()
	local r = M.Reglages()
	for id, entree in pairs(connus) do
		local cadre = entree.cadre
		local actif = enMarche and not entree.retire
		local info = examiner(cadre)
		info.doublon = entree.doublon
		info.laisse = r.laisses[id] == true
		info.abandonne = entree.abandon
		local action, etat, raison = R.Decision(info, actif)
		local m
		if action == "ranger" and not pris[cadre] then
			local pourquoi
			m, pourquoi = memoriser(cadre)
			if not m then
				info[pourquoi] = true
				action, etat, raison = R.Decision(info, actif)
			end
		end
		if action == "ranger" then
			if not pris[cadre] then prendre(entree, m) end
		elseif cadre ~= nil and pris[cadre] then
			-- Un cadre devenu interdit ne se touche plus : on l'oublie sans rien appeler dessus.
			if info.interdit then pris[cadre] = nil else rendre(cadre) end
		end
		entree.etat, entree.raison = etat, raison
		if entree.retire then connus[id] = nil end
	end
	lireMenu()
	disposer()
	if M.SurChangement then M.SurChangement() end
end

---------------------------------------------------------------------------
-- Recensement : LibDBIcon, les cadres ajoutés à la main, les cadres connus, puis la détection
---------------------------------------------------------------------------
local function noter(vus, id, nom, source, cadre, doublon)
	local entree = connus[id]
	if not entree then
		entree = { id = id, etat = "laissé" }
		connus[id] = entree
	end
	entree.nom, entree.source = nom, source
	-- Le nom désigne maintenant un autre cadre : l'ancien est rendu d'abord.
	if entree.cadre ~= nil and entree.cadre ~= cadre and pris[entree.cadre] then rendre(entree.cadre) end
	entree.cadre, entree.doublon, entree.retire = cadre, doublon, nil
	vus[id] = true
end

-- Détection prudente : parmi les enfants de `parent`, les cadres que MinimapRegles juge être des
-- boutons d'addon. On ne fait que lire ; un cadre interdit, protégé ou illisible est ignoré.
local function detecter(parent, trouves)
	if type(parent) ~= "table" or type(parent.GetChildren) ~= "function" then return end
	if type(parent.IsForbidden) ~= "function" or parent:IsForbidden() then return end
	local enfants = { parent:GetChildren() }
	for i = 1, #enfants do
		local cadre = enfants[i]
		if not secret(cadre) then
			local info = examiner(cadre)
			if not (info.introuvable or info.interdit or info.pasUnCadre or info.protege) then
				local nom = cadre:GetName()
				local largeur, hauteur = cadre:GetSize()
				if not (secret(nom) or secret(largeur) or secret(hauteur))
					and R.BoutonProbable({ nom = nom, bouton = cadre:IsObjectType("Button"), largeur = largeur, hauteur = hauteur }) then
					trouves[#trouves + 1] = { cadre = cadre, nom = nom }
				end
			end
		end
	end
end

local function recenser()
	local vus, cadresDeLaLib, cadresVus = {}, {}, {}
	local lib = bibliotheque()
	if lib then
		local noms = appeler("GetButtonList", lib.GetButtonList, lib)
		if type(noms) == "table" then
			for _, nom in ipairs(noms) do
				if type(nom) == "string" then
					local cadre = appeler("GetMinimapButton", lib.GetMinimapButton, lib, nom)
					if cadre ~= nil then
						noter(vus, nom, nom, "LibDBIcon", cadre)
						cadresDeLaLib[cadre] = true
					end
				end
			end
		end
	end
	for _, nom in ipairs(M.Reglages().ajoutes) do
		local cadre = ns.Resoudre(nom)
		local doublon = cadre ~= nil and cadresDeLaLib[cadre] == true
		noter(vus, R.IdCadre(nom), nom, "liste", (not doublon) and cadre or nil, doublon)
		if cadre ~= nil then cadresVus[cadre] = true end
	end
	-- Boutons faits à la main par des addons installés : seulement s'ils existent.
	for _, connu in ipairs(R.CADRES_CONNUS) do
		local id, cadre = R.IdCadre(connu.cadre), ns.Resoudre(connu.cadre)
		if not vus[id] and type(cadre) == "table" and not cadresDeLaLib[cadre] and not cadresVus[cadre] then
			noter(vus, id, connu.nom, "connu", cadre)
			cadresVus[cadre] = true
		end
	end
	-- Détection prudente, parmi les enfants de la minimap et de son cadre de décor.
	if M.Reglages().detection then
		local trouves = {}
		detecter(Minimap, trouves)
		detecter(ns.Resoudre("MinimapBackdrop"), trouves)
		for _, trouve in ipairs(trouves) do
			local id = R.IdCadre(trouve.nom)
			if not vus[id] and not cadresDeLaLib[trouve.cadre] and not cadresVus[trouve.cadre] then
				noter(vus, id, trouve.nom, "détecté", trouve.cadre)
				cadresVus[trouve.cadre] = true
			end
		end
		-- Un bouton détecté puis rangé n'est plus un enfant de la minimap : on le garde.
		for id, entree in pairs(connus) do
			if not vus[id] and entree.source == "détecté" and entree.cadre ~= nil and pris[entree.cadre] then
				vus[id] = true
			end
		end
	end
	-- Ce qui n'est plus dans aucune liste sera rendu puis oublié.
	for id, entree in pairs(connus) do
		if not vus[id] then entree.retire = true end
	end
end

local function toutRevoir()
	if enMarche then recenser() end
	synchroniser()
end

local function revoir()
	ns.QuandPermis(toutRevoir)
end

local function prevoirRevue(delai)
	if delai == 0 then
		if revuePrevue then return end
		revuePrevue = true
	end
	C_Timer.After(delai, function()
		if delai == 0 then revuePrevue = false end
		if enMarche then revoir() end
	end)
end

-- LibDBIcon prévient quand un bouton est créé plus tard : lib.callbacks:Fire("LibDBIcon_IconCreated",
-- button, name) (LibDBIcon-1.0.lua:315). Inscription : lib.RegisterCallback(qui, événement, fonction)
-- (CallbackHandler-1.0.lua:93-121 : `qui` peut être une chaîne quand on donne une fonction).
local function inscrireRappel(lib)
	if rappelInscrit or type(lib.RegisterCallback) ~= "function" then return end
	local ok, erreur = pcall(lib.RegisterCallback, "zant", "LibDBIcon_IconCreated", function()
		if not ns.Actif(ID) then return end
		prevoirRevue(0)
	end)
	if ok then
		rappelInscrit = true
	else
		ns.Debug("minimap : inscription au rappel de LibDBIcon refusée : " .. tostring(erreur))
	end
end

---------------------------------------------------------------------------
-- Le tiroir : un petit bouton rond près de la minimap, et le panneau qu'il ouvre
---------------------------------------------------------------------------
-- Nombre d'icônes visibles dans le tiroir (pour l'infobulle et la page) : les boutons rangés que
-- leur addon affiche, et les entrées du menu « Add-ons ». Jusqu'à la 0.4.0 on comptait tout ce
-- qui était rangé, y compris les boutons que leur addon cache : le tiroir annonçait plus d'icônes
-- qu'il n'en montrait.
function M.NombreRanges()
	local nombre = 0
	for cadre in pairs(pris) do
		if affiche(cadre) then nombre = nombre + 1 end
	end
	for _, entree in ipairs(menu) do
		if entree.affichee then nombre = nombre + 1 end
	end
	return nombre
end

-- Nombre de boutons rangés mais cachés par leur addon (sans icône dans le tiroir).
function M.NombreCaches()
	local nombre = 0
	for cadre in pairs(pris) do
		if not affiche(cadre) then nombre = nombre + 1 end
	end
	return nombre
end

-- Pose la couleur du fond du tiroir selon le cran choisi. Renvoie l'opacité posée (nil sans tiroir).
local function appliquerFond()
	if not fondTiroir then return nil end
	local cran = M.Reglages().opacite
	local alpha = R.AlphaFond(cran)
	fondTiroir:SetColorTexture(0.03, 0.03, 0.04, alpha)
	-- Par-dessus la couleur unie, le grain sombre des fenêtres du jeu, dosé selon le cran.
	if borde then panneau:SetBackdropColor(1, 1, 1, R.Grain(cran)) end
	tailleTiroir.alpha = alpha
	return alpha
end

---------------------------------------------------------------------------
-- Ouverture et fermeture en fondu
---------------------------------------------------------------------------
-- On n'anime que l'opacité de NOTRE panneau (SetAlpha : SimpleFrameAPIDocumentation.lua:1134, non
-- protégée). Les boutons rangés en héritent parce qu'ils en sont les enfants ; leur propre opacité
-- n'est jamais écrite (LibDBIcon s'en sert pour ses boutons « au survol », LibDBIcon-1.0.lua:71-76
-- et 294-299). Au repos l'opacité vaut toujours 1.
-- Mode cinéma : il efface l'interface par l'opacité de UIParent et garde des cadres visibles avec
-- « ignorer l'alpha du parent » (Voile.lua:183-198), sans jamais lire ni écrire l'opacité propre
-- d'un cadre ; il reconnaît le tiroir ouvert à IsShown (Situations.lua:257-259). Les deux réglages
-- sont indépendants : le fondu joue pareil, que le tiroir soit gardé visible par le voile ou non.

-- Le bouton rond montre si le tiroir est ouvert : un halo doré allumé en permanence.
local function marquerEtat()
	if not bouton or not bouton.halo then return end
	if ouvert then bouton.halo:Show() else bouton.halo:Hide() end
end

local function ouvrirTiroir()
	ouvert = true
	marquerEtat()
	-- Rouvert pendant sa fermeture : il repart de l'opacité où il en était.
	local depart = (fondu and panneau:IsShown()) and alphaTiroir or 0
	fondu = { de = depart, vers = 1, debut = GetTime() }
	alphaTiroir = depart
	panneau:SetAlpha(depart)
	panneau:Show()
end

-- `immediat` : sans fondu (désactivation du module).
local function fermerTiroir(immediat)
	ouvert = false
	marquerEtat()
	if immediat or not panneau:IsShown() or alphaTiroir <= 0 then
		fondu, alphaTiroir = nil, 1
		panneau:Hide()
		panneau:SetAlpha(1)
		return
	end
	fondu = { de = alphaTiroir, vers = 0, debut = GetTime() }
end

-- À chaque image tant que le panneau est affiché (script OnUpdate) : le fondu, puis la lueur.
local function animer()
	if fondu then
		local alpha, fini = R.Fondu(fondu.de, fondu.vers, fondu.debut, GetTime())
		if fini then
			local ferme = fondu.vers == 0
			fondu = nil
			if ferme then panneau:Hide() end
			alpha = 1
		end
		alphaTiroir = alpha
		panneau:SetAlpha(alpha)
		if not panneau:IsShown() then return end
	end
	suivreSouris()
end

local function creerTiroir()
	if bouton then return end
	-- Bouton ordinaire (jamais sécurisé), habillé comme un bouton de minimap.
	bouton = CreateFrame("Button", nil, UIParent)
	bouton:SetFrameStrata("MEDIUM")
	bouton:SetFrameLevel(8)
	bouton:SetClampedToScreen(true)
	local icone = habiller(bouton)
	icone:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- SetTexture renvoie « success » (SimpleTextureBaseAPIDocumentation.lua:604-619) : icône de repli sinon.
	if icone:SetTexture(ICONE) == false then icone:SetTexture(ICONE_REPLI) end
	-- Tiroir ouvert : un halo doré par-dessus l'anneau, la même image que la surbrillance au survol,
	-- en mode additif comme elle (Minimap.xml:272 ; SetBlendMode : SimpleTextureBaseAPIDocumentation.lua:383 ;
	-- SetVertexColor : SimpleRegionAPIDocumentation.lua:191). Une texture à nous : l'opacité du bouton
	-- lui-même n'est pas touchée (le mode cinéma règle la sienne par « ignorer l'alpha du parent »).
	bouton.halo = bouton:CreateTexture(nil, "OVERLAY", nil, 1)
	bouton.halo:SetTexture(SURBRILLANCE)
	bouton.halo:SetAllPoints(bouton)
	bouton.halo:SetBlendMode("ADD")
	bouton.halo:SetVertexColor(OR[1], OR[2], OR[3], 1)
	bouton.halo:Hide()

	local position = M.Reglages().position
	if position.point then
		bouton:SetPoint(position.point, UIParent, position.pointRelatif, position.x, position.y)
	elseif Minimap then
		bouton:SetPoint("CENTER", Minimap, "BOTTOMLEFT", 8, 8)
	else
		bouton:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -220)
	end

	bouton:RegisterForClicks("LeftButtonUp")
	bouton:SetScript("OnClick", function()
		-- Relâcher la souris après un déplacement ne doit pas ouvrir le tiroir.
		if GetTime() - dernierDeplacement < 0.3 then return end
		M.BasculerTiroir()
	end)

	-- Infobulle du jeu (GameTooltip, Blizzard_GameTooltip/Mainline/GameTooltip.xml:249).
	bouton:SetScript("OnEnter", function(self)
		local bulle = ns.Resoudre("GameTooltip")
		if type(bulle) ~= "table" then return end
		bulle:SetOwner(self, "ANCHOR_LEFT")
		bulle:SetText(R.InfoBulle(M.NombreRanges()))
		local caches = M.NombreCaches()
		if caches > 0 then
			bulle:AddLine(caches .. " autre(s) rangé(s) mais caché(s) par leur addon.", 0.6, 0.6, 0.6)
		end
		bulle:AddLine("Clic : ouvrir ou fermer le tiroir.", 1, 1, 1)
		bulle:AddLine("Glisser : déplacer ce bouton.", 1, 1, 1)
		bulle:Show()
	end)
	bouton:SetScript("OnLeave", function()
		local bulle = ns.Resoudre("GameTooltip")
		if type(bulle) == "table" then bulle:Hide() end
	end)

	-- Déplacement à la souris ; la position est gardée par zant, pas par le jeu.
	bouton:SetMovable(true)
	bouton:RegisterForDrag("LeftButton")
	bouton:SetScript("OnDragStart", function(self) self:StartMoving() end)
	bouton:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false)
		local memo = M.Reglages().position
		local point, _, pointRelatif, x, y = self:GetPoint(1)
		memo.point, memo.pointRelatif, memo.x, memo.y = point, pointRelatif, x, y
		dernierDeplacement = GetTime()
		-- Le bouton a changé de place : le côté libre n'est peut-être plus le même.
		placerPanneau()
	end)

	-- Nom global exigé par UISpecialFrames (fermeture par Échap). Cadre ordinaire, jamais sécurisé.
	-- Niveau bas : les boutons LibDBIcon gardent leur strate MEDIUM et leur niveau 8 (fixes, l.257-260).
	-- Cadre bordé du jeu (modèle « BackdropTemplate », Blizzard_SharedXML/Backdrop.xml:5), demandé
	-- seulement s'il existe ; sinon le fond uni à liseré d'avant.
	local avecModele = type(ns.Resoudre("BackdropTemplateMixin")) == "table"
	panneau = CreateFrame("Frame", "ZantTiroir", UIParent, avecModele and "BackdropTemplate" or nil)
	borde = avecModele and type(panneau.SetBackdrop) == "function" and type(panneau.SetBackdropColor) == "function"
		and type(panneau.SetBackdropBorderColor) == "function"
	panneau:SetFrameStrata("MEDIUM")
	panneau:SetFrameLevel(2)
	panneau:SetClampedToScreen(true)
	panneau:EnableMouse(true)
	local largeur, hauteur = R.Grille(0, R.COLONNES_DEFAUT)
	panneau:SetSize(largeur, hauteur)
	tailleTiroir.largeur, tailleTiroir.hauteur = largeur, hauteur
	placerPanneau()
	panneau:Hide()
	table.insert(UISpecialFrames, "ZantTiroir")

	-- Fond sombre et uni, dont l'opacité se règle dans la page (SetColorTexture :
	-- SimpleTextureBaseAPIDocumentation.lua:403). Tout en bas de la couche de fond : le centre du
	-- cadre bordé est posé sur la même couche, au rang par défaut (Backdrop.lua:326 ; NineSlice.lua:168-170).
	fondTiroir = panneau:CreateTexture(nil, "BACKGROUND", nil, -8)
	if borde then
		-- Le cadre de la fenêtre d'émotes : bordure des infobulles teintée d'or, fond sombre des
		-- fenêtres (SetBackdrop, SetBackdropColor, SetBackdropBorderColor : Backdrop.lua:336, 406, 429).
		panneau:SetBackdrop({
			bgFile = FOND_SOMBRE, edgeFile = BORD, tile = true, tileEdge = true, tileSize = 32, edgeSize = 14,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		panneau:SetBackdropBorderColor(OR[1], OR[2], OR[3], 1)
		-- La couleur unie reste en retrait de la bordure, dont les coins sont arrondis.
		fondTiroir:SetPoint("TOPLEFT", panneau, "TOPLEFT", 3, -3)
		fondTiroir:SetPoint("BOTTOMRIGHT", panneau, "BOTTOMRIGHT", -3, 3)
		-- Rien d'autre dans la marge : ni titre, ni trait (le trait doré en tête de la 0.6.0 a été
		-- retiré à la demande du joueur).
	else
		fondTiroir:SetAllPoints(panneau)
		for _, cote in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
			local trait = panneau:CreateTexture(nil, "BORDER")
			trait:SetColorTexture(0.80, 0.66, 0.30, 1)
			if cote == "TOP" or cote == "BOTTOM" then
				trait:SetHeight(1)
				trait:SetPoint(cote .. "LEFT", panneau, cote .. "LEFT", 0, 0)
				trait:SetPoint(cote .. "RIGHT", panneau, cote .. "RIGHT", 0, 0)
			else
				trait:SetWidth(1)
				trait:SetPoint("TOP" .. cote, panneau, "TOP" .. cote, 0, 0)
				trait:SetPoint("BOTTOM" .. cote, panneau, "BOTTOM" .. cote, 0, 0)
			end
		end
	end
	appliquerFond()

	-- La lueur de la case sous la souris : dorée, additive, juste au-dessus des cases.
	lueurCase = panneau:CreateTexture(nil, "ARTWORK", nil, 1)
	lueurCase:SetSize(R.CASE, R.CASE)
	lueurCase:SetColorTexture(OR[1], OR[2], OR[3], 0.22)
	lueurCase:SetBlendMode("ADD")
	lueurCase:Hide()

	texteVide = panneau:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteVide:SetPoint("CENTER")
	texteVide:SetText("vide")

	panneau:SetScript("OnUpdate", animer)
	-- Fermé autrement que par nous (Échap, par UISpecialFrames) : l'état suit, l'opacité revient à 1.
	-- Quand c'est UIParent qui est caché, le panneau reste « affiché » (IsShown) : rien à faire.
	panneau:SetScript("OnHide", function(self)
		if self:IsShown() then return end
		ouvert, fondu, alphaTiroir = false, nil, 1
		self:SetAlpha(1)
		marquerEtat()
	end)
end

-- Ouvre ou ferme le tiroir. Renvoie true s'il est ouvert.
function M.BasculerTiroir()
	if not enMarche then
		ns.Dire("boutons de minimap : le module est désactivé (page « Réglages et santé »).")
		return false
	end
	if ouvert and panneau:IsShown() then
		fermerTiroir()
		return false
	end
	revoir()
	-- En combat la revue attend ; le tiroir s'ouvre quand même, du bon côté.
	placerPanneau()
	ouvrirTiroir()
	return true
end

-- Le tiroir est-il ouvert ? (false dès qu'on le ferme, même pendant le court fondu de fermeture.)
function M.EstOuvert() return ouvert and panneau ~= nil and panneau:IsShown() end

---------------------------------------------------------------------------
-- Pour la page, les commandes et les essais
---------------------------------------------------------------------------
-- Les boutons connus puis les entrées du menu « Add-ons », triés par nom :
-- { id, nom, source, etat, raison, reprises, cache }. `source` : « LibDBIcon », « liste » (ajouté
-- par Virgile), « connu » (fait à la main, nom prouvé), « détecté », « menu ». Pour un bouton, `etat`
-- vient de MinimapRegles.Decision et `cache` dit que son addon le cache ; pour une entrée du menu,
-- `etat` vaut « menu » (elle a son icône dans le tiroir) ou « doublon » (son bouton y est déjà).
function M.Liste()
	local liste = {}
	for _, entree in pairs(connus) do liste[#liste + 1] = entree end
	for _, entree in ipairs(menu) do liste[#liste + 1] = entree end
	return R.Trier(liste)
end

-- Bascule « rangé / laissé sur la minimap ». Sur un bouton abandonné : nouvel essai.
-- Sur une entrée du menu « Add-ons » : avec ou sans icône dans le tiroir (le choix est enregistré).
function M.Basculer(id)
	local entree = connus[id]
	local r = M.Reglages()
	if not entree then
		for _, entreeMenu in ipairs(menu) do
			if entreeMenu.id == id then
				if r.menuEcartes[id] then r.menuEcartes[id] = nil else r.menuEcartes[id] = true end
				ns.QuandPermis(synchroniser)
				return
			end
		end
		return
	end
	if entree.abandon then
		entree.abandon = nil
		r.laisses[id] = nil
	elseif r.laisses[id] then
		r.laisses[id] = nil
	else
		r.laisses[id] = true
	end
	ns.QuandPermis(synchroniser)
end

function M.ReglerColonnes(nombre)
	local r = M.Reglages()
	r.colonnes = R.Colonnes(nombre)
	ns.QuandPermis(disposer)
	return r.colonnes
end

-- Cadres hors LibDBIcon, donnés par leur nom. Renvoient true si la liste a changé.
function M.Ajouter(nom)
	local change = R.AjouterNom(M.Reglages().ajoutes, nom)
	if enMarche then revoir() end
	return change
end

function M.Retirer(nom)
	local change = R.RetirerNom(M.Reglages().ajoutes, nom)
	if enMarche then revoir() end
	return change
end

-- Détection automatique des boutons faits à la main (enfants de la minimap). Renvoie le réglage.
function M.ReglerDetection(active)
	local r = M.Reglages()
	r.detection = active == true
	if enMarche then revoir() end
	return r.detection
end

-- Le bouton « Add-ons » du jeu existe-t-il sur ce client ?
function M.CompartimentPresent()
	return type(ns.Resoudre("AddonCompartmentFrame")) == "table"
end

-- La liste des inscrits au menu « Add-ons » est-elle lisible ? (Sinon l'option ne fait rien.)
function M.MenuLisible()
	return inscritsAuMenu() ~= nil
end

-- Mettre le menu « Add-ons » du jeu dans le tiroir (et cacher le bouton du jeu), ou tout rendre.
-- Renvoie le réglage.
function M.MenuDansTiroir(oui)
	local r = M.Reglages()
	r.menuDansTiroir = oui == true
	ns.QuandPermis(synchroniser)
	return r.menuDansTiroir
end

-- Côté où s'ouvre le tiroir : « auto », « bas », « haut », « gauche » ou « droite ». Renvoie le réglage.
function M.ReglerSens(sens)
	local r = M.Reglages()
	r.sens = R.Sens(sens)
	placerPanneau()
	return r.sens
end

-- Le côté réellement retenu au dernier placement (nil tant que les mesures sont illisibles).
function M.Cote() return tailleTiroir.cote end

-- Opacité du fond du tiroir : un cran de 1 à 3 (MinimapRegles.OPACITES). Renvoie le réglage.
-- Une couleur de texture sur notre propre cadre : rien de protégé, permis en combat.
function M.ReglerOpacite(cran)
	local r = M.Reglages()
	r.opacite = R.Opacite(cran)
	appliquerFond()
	return r.opacite
end

-- L'opacité réellement posée sur le fond du tiroir (nil tant qu'il n'existe pas).
function M.AlphaFond() return tailleTiroir.alpha end

---------------------------------------------------------------------------
-- L'icône d'une ligne de la page
---------------------------------------------------------------------------
-- Les icônes que les addons déclarent dans leur TOC (champ IconTexture, lu comme le jeu :
-- Blizzard_AddOnList/AddonList.lua:390), avec les clés de leur titre et de leur dossier.
local iconesAddons

local function iconeParNom(nom)
	if not iconesAddons then
		local liste = {}
		local lire = ns.Resoudre("C_AddOns.GetAddOnMetadata")
		if type(lire) == "function" then
			for titre, dossier in pairs(dossiersParTitre()) do
				local icone = lire(dossier, "IconTexture")
				if not secret(icone) and type(icone) == "string" and icone ~= "" then
					liste[#liste + 1] = { titre = R.Cle(titre), dossier = R.Cle(dossier), icone = icone }
				end
			end
		end
		iconesAddons = liste -- la liste des addons installés ne change pas pendant la session
	end
	local cle = R.Cle(nom)
	local proche
	for _, addon in ipairs(iconesAddons) do
		if cle ~= "" and (addon.dossier == cle or addon.titre == cle) then return addon.icone end
		if not proche and (R.MemeAddon(addon.dossier, cle) or R.MemeAddon(addon.titre, cle)) then proche = addon.icone end
	end
	return proche
end

-- L'icône d'un bouton : celle qu'il montre lui-même (LibDBIcon la garde dans `button.icon`,
-- LibDBIcon-1.0.lua:280 ; GetTexture : SimpleTextureBaseAPIDocumentation.lua:219), sinon celle que
-- son addon déclare. C'est l'objet d'un autre addon : lecture seule, sous pcall.
local function iconeDuBouton(entree)
	local cadre = entree.cadre
	if type(cadre) == "table" and type(cadre.IsForbidden) == "function" and not cadre:IsForbidden() then
		local texture = cadre.icon
		if not secret(texture) and type(texture) == "table" and type(texture.GetTexture) == "function" then
			local valeur = appeler("l'icône de « " .. entree.nom .. " »", texture.GetTexture, texture)
			if valeur ~= nil and not secret(valeur) and (type(valeur) == "string" or type(valeur) == "number") then
				return valeur
			end
		end
	end
	return iconeParNom(entree.nom) or iconeParNom((entree.id:gsub("^cadre:", "")))
end

-- Pose dans `texture` l'icône d'une entrée de M.Liste (bouton ou entrée du menu « Add-ons »),
-- ou le point d'interrogation. Renvoie ce qui est posé.
function M.PoserIcone(texture, entree)
	if entree.source == "menu" then return poserIcone(texture, entree.donnees.icon) end
	return poserIcone(texture, iconeDuBouton(entree))
end

function M.Panneau() return panneau end
function M.Fond() return fondTiroir end
function M.Bouton() return bouton end
function M.BoutonsMenu() return boutonsMenu end
function M.EstPris(cadre) return pris[cadre] ~= nil end
-- Pour les essais à blanc : une image de l'animation, les cases, la lueur, et si le cadre est bordé.
function M.Animer() if panneau then animer() end end
function M.Cases() return cases end
function M.LueurCase() return lueurCase, caseSurvolee end
function M.Borde() return borde end

---------------------------------------------------------------------------
-- Module et commande
---------------------------------------------------------------------------
ns.Module({
	id = ID,
	titre = "Boutons de minimap",
	description = "Range dans un tiroir les boutons que les addons posent autour de la minimap : ceux de LibDBIcon, ceux que certains addons font à la main, et ceux que tu ajoutes par leur nom. Un clic sur le petit bouton rond ouvre le tiroir. Le menu « Add-ons » du jeu peut y entrer aussi, pour n'avoir qu'un seul bouton, et le tiroir s'ouvre du côté de ton choix. Chaque bouton peut être laissé sur la minimap, et tout est remis comme avant quand le module est désactivé. Opacité du fond et choix entrée par entrée du menu « Add-ons » jamais testés en jeu.",
	defaut = false,
	remplace = { ANCIEN },
	activer = function()
		-- Deux rangeurs de boutons se battraient, et l'ancien neutralise SetPoint et SetParent des boutons.
		if C_AddOns.IsAddOnLoaded(ANCIEN) then return false, ANCIEN .. " est encore chargé : désactive-le d'abord" end
		local lib = bibliotheque()
		if not lib then return false, "LibDBIcon absente : aucun bouton à ranger" end
		M.Reglages()
		creerTiroir()
		for _, entree in pairs(connus) do entree.abandon, entree.reprises = nil, nil end
		enMarche = true
		inscrireRappel(lib)
		bouton:Show()
		-- À l'image suivante : LibDBIcon place ses boutons pendant PLAYER_LOGIN (l.320-335), on passe après.
		prevoirRevue(0)
		-- Et une fois plus tard, pour les addons qui créent leur bouton après la connexion sans prévenir.
		prevoirRevue(2)
		return true
	end,
	desactiver = function()
		enMarche = false
		if panneau then fermerTiroir(true) end
		if bouton then bouton:Hide() end
		-- Tout rendre. En combat, c'est fait dès qu'il se termine.
		ns.QuandPermis(synchroniser)
	end,
})

local AIDE = "/zant minimap : ouvre ou ferme le tiroir des boutons de minimap (/zant minimap ajouter NomDuCadre, /zant minimap retirer NomDuCadre)"

ns.Commande("minimap", function(suite)
	local mot, reste = strtrim(suite or ""):match("^(%S*)%s*(.-)$")
	mot = mot:lower()
	if mot == "" then
		M.BasculerTiroir()
	elseif mot == "ajouter" or mot == "retirer" then
		local nom = R.NomCadre(reste)
		if not nom then
			ns.Dire("usage : /zant minimap " .. mot .. " NomDuCadre (le nom se lit avec /fstack, souris sur le bouton).")
		elseif mot == "ajouter" then
			if M.Ajouter(nom) then
				ns.Dire("boutons de minimap : « " .. nom .. " » ajouté à la liste." ..
					(ns.Resoudre(nom) == nil and " Ce cadre n'existe pas pour l'instant." or ""))
			else
				ns.Dire("boutons de minimap : « " .. nom .. " » est déjà dans la liste.")
			end
		elseif M.Retirer(nom) then
			ns.Dire("boutons de minimap : « " .. nom .. " » retiré de la liste et rendu à sa place.")
		else
			ns.Dire("boutons de minimap : « " .. nom .. " » n'est pas dans la liste.")
		end
	else
		ns.Dire(AIDE)
	end
end, AIDE)
