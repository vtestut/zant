-- zant, page « Infobulles et sacs » : ce que les autres addons ajoutent dans l'infobulle d'un
-- objet et sur les icônes, rangé par FONCTION (prix, provenance, classement…) : une ligne par
-- addon qui donne l'information, avec un interrupteur. Deux addons dans le même groupe : doublon.
-- Tout est d'affilée dans une zone qui défile à la molette (plus de pages à feuilleter) ; un clic
-- sur le titre d'un groupe (« - » déplié, « + » replié) le replie ou le déplie, et c'est gardé.
-- La page ne fait que lire, sauf au clic sur un interrupteur : tout passe alors par
-- SourcesActions.lua (noté et annulable). Les textes, le regroupement et les calculs de
-- défilement viennent de Sources.lua (fonctions pures). À droite, un aperçu : la vraie infobulle
-- d'un objet, un par famille (équipement, quête, métier, consommable, gris, livre), pris dans les
-- sacs, sinon sur le personnage, sinon parmi quelques objets d'exemple ; une phrase dit ce que
-- chacun sert à montrer. Aucune dimension de fenêtre en dur : la place vient de la taille de la page.
local _, ns = ...

local S = ns.Sources
local A = ns.SourcesActions

local ONGLETS = {
	{ id = "infobulle", titre = "Infobulles",
		accroche = "Quand tu survoles un objet, plusieurs addons ajoutent des lignes dans l'infobulle. Ici tu choisis lesquelles tu veux voir." },
	{ id = "sac", titre = "Sacs et icônes",
		accroche = "Plusieurs addons dessinent des marques sur les icônes de tes objets (sacs, banque, butin). Ici tu choisis lesquelles tu veux voir." },
}
local REGLE = "Les lignes sont rangées par ce qu'elles font : deux addons sous le même titre donnent la même information. Un clic sur un interrupteur change le réglage chez l'addon concerné, et rien d'autre. Chaque changement est noté : « Annuler mes changements » remet tout comme avant."

local HAUT, BAS = 118, 30              -- place prise par l'en-tête et par le message du bas
local HAUTEUR_TITRE, HAUTEUR_LIGNE, HAUTEUR_NOTE = 30, 54, 30
local PAS_MOLETTE = HAUTEUR_LIGNE      -- un cran de molette : une ligne
local LARGEUR_BARRE = 22               -- barre de défilement, à droite de la liste
local LARGEUR_ETAT = 112               -- colonne de l'interrupteur
local LARGEUR_OPTIONS = 150            -- bouton « Ouvrir ses options »
local LARGEUR_APERCU, ESPACE = 330, 16 -- colonne de l'aperçu, à droite de la liste
local LARGEUR_MIN_APERCU = 760         -- page plus étroite : pas de colonne d'aperçu
local NOMBRE_EXEMPLES = 8
local TONS = { vert = { 0.55, 1, 0.55 }, gris = { 0.65, 0.65, 0.65 }, orange = { 1, 0.67, 0 } }
-- Le curseur des barres de défilement du jeu (Blizzard_SharedXML/HybridScrollFrame.xml:43-46).
local CURSEUR = "Interface\\Buttons\\UI-ScrollBar-Knob"

local onglet = "infobulle"
local cadrePage
local titres, lignes = {}, {}  -- cadres réutilisés, créés à la demande
local boutonsOnglets = {}      -- [id] = bouton
local accroche, annuler, texteMessage
local liste = { position = 0, maximum = 0, contenu = 0, vue = 0 } -- zone, contenu (cadre), barre
-- zone, aide, legende, ancre, boutons, exemples, choisi (id d'objet), attendu (id en cours de
-- chargement), introuvables (ids que le jeu n'a pas su charger)
local apercu = { boutons = {}, exemples = {}, introuvables = {} }

-- Accès pour les essais à blanc.
ns.pageSources = { lignes = lignes, titres = titres, onglets = boutonsOnglets, apercu = apercu, liste = liste }

-- La valeur si elle est lisible et du bon type, sinon nil (une valeur secrète ne se compare pas).
local function lisible(valeur, sorte)
	if issecretvalue ~= nil and issecretvalue(valeur) then return nil end
	if type(valeur) ~= sorte then return nil end
	return valeur
end

-- Taille réelle de la page ; tant que le jeu ne l'a pas calculée, on la déduit de ns.FENETRE
-- (fenêtre, barre latérale et marges de la zone de contenu, tenues par Fenetre.lua).
local function taille()
	local largeur, hauteur = lisible(cadrePage:GetWidth(), "number"), lisible(cadrePage:GetHeight(), "number")
	local f = ns.FENETRE
	local marges = f.marges or { gauche = 16, haut = 34, droite = 14, bas = 14 }
	if not largeur or largeur < 1 then largeur = f.largeur - f.barre - marges.gauche - marges.droite end
	if not hauteur or hauteur < 1 then hauteur = f.hauteur - marges.haut - marges.bas end
	return largeur, hauteur
end

---------------------------------------------------------------------------
-- Défilement : un ScrollFrame simple, la molette, et un curseur (Slider) à droite.
-- Même technique que Blizzard_SharedXML/SecureScrollTemplates.lua:23-25 et 54-62 :
-- le curseur donne la position, la position se pose avec SetVerticalScroll.
---------------------------------------------------------------------------
local enReglage = false -- vrai pendant qu'on pose nous-mêmes la valeur du curseur

local function defiler(position)
	liste.position, liste.maximum = S.Borner(position, liste.contenu, liste.vue)
	liste.zone:SetVerticalScroll(liste.position)
	enReglage = true
	liste.barre:SetMinMaxValues(0, liste.maximum)
	liste.barre:SetValue(liste.position)
	enReglage = false
	liste.barre:SetShown(liste.maximum > 0)
end

local function creerListe(cadre)
	liste.zone = CreateFrame("ScrollFrame", nil, cadre)
	liste.zone:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, -HAUT)
	liste.cadre = CreateFrame("Frame", nil, liste.zone)
	liste.cadre:SetSize(1, 1)
	liste.zone:SetScrollChild(liste.cadre)
	liste.zone:EnableMouseWheel(true)
	-- sens : 1 molette vers le haut, -1 vers le bas.
	liste.molette = function(_, sens)
		sens = lisible(sens, "number")
		if sens then defiler(liste.position - sens * PAS_MOLETTE) end
	end
	liste.zone:SetScript("OnMouseWheel", liste.molette)

	local barre = CreateFrame("Slider", nil, cadre)
	barre:SetOrientation("VERTICAL")
	barre:SetWidth(16)
	barre:SetPoint("TOPLEFT", liste.zone, "TOPRIGHT", 4, 0)
	barre:SetPoint("BOTTOMLEFT", liste.zone, "BOTTOMRIGHT", 4, 0)
	barre:EnableMouse(true)
	local rail = barre:CreateTexture(nil, "BACKGROUND")
	rail:SetAllPoints()
	rail:SetColorTexture(0, 0, 0, 0.45)
	barre:SetThumbTexture(CURSEUR)
	local curseur = barre:GetThumbTexture()
	if curseur then
		curseur:SetSize(18, 24)
		curseur:SetTexCoord(0.20, 0.80, 0.125, 0.875)
	end
	barre:SetMinMaxValues(0, 0)
	barre:SetValue(0)
	barre:SetScript("OnValueChanged", function(_, valeur)
		valeur = lisible(valeur, "number")
		if valeur and not enReglage then defiler(valeur) end
	end)
	liste.barre = barre
end

---------------------------------------------------------------------------
-- Aperçu : la vraie infobulle du jeu (celle que tous les addons complètent) pour un objet du sac
---------------------------------------------------------------------------
-- « Un peu de tout » : un objet par famille (équipement, quête, métier, consommable, gris, livre),
-- pris dans les sacs, sinon sur le personnage, sinon dans une courte liste d'objets d'exemple.
-- Le choix lui-même est dans Sources.lua (S.Exemples, pur) ; ici on ne fait que réunir les candidats.

-- Les numéros de classe du jeu, pour S.FamilleDe (ItemConstantsDocumentation.lua:276-288 ;
-- ItemQualitiesDocumentation.lua:13). Une table vide si le jeu ne les donne pas : tout est « divers ».
local function classesDuJeu()
	local c, q = ns.Resoudre("Enum.ItemClass"), ns.Resoudre("Enum.ItemQuality")
	if type(c) ~= "table" then return {} end
	return { arme = c.Weapon, armure = c.Armor, quete = c.Questitem, metier = c.Tradegoods, composant = c.Reagent,
		consommable = c.Consumable, gris = type(q) == "table" and q.Poor or nil }
end

-- Ce que le jeu sait d'un objet sans attendre (C_Item.GetItemInfoInstant, ItemDocumentation.lua:659-679 :
-- le 5e retour est l'icône, le 6e la classe). Renvoie existe, icône, classe.
local function instantane(id)
	if not (C_Item and C_Item.GetItemInfoInstant) then return false end
	local idLu, _, _, _, icone, classe = C_Item.GetItemInfoInstant(id)
	if not lisible(idLu, "number") then return false end
	return true, lisible(icone, "number") or lisible(icone, "string"), lisible(classe, "number")
end

-- La qualité d'un objet par son numéro (C_Item.GetItemQualityByID, ItemDocumentation.lua:906 ;
-- nil tant que le jeu n'a pas chargé l'objet).
local function qualiteDe(id)
	if not (C_Item and C_Item.GetItemQualityByID) then return nil end
	return lisible(C_Item.GetItemQualityByID(id), "number")
end

local function objetsDesSacs(candidats, classes)
	local premier, dernier = lisible(BACKPACK_CONTAINER, "number"), lisible(NUM_BAG_SLOTS, "number")
	if not (premier and dernier and C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return end
	for sac = premier, dernier do
		for emplacement = 1, lisible(C_Container.GetContainerNumSlots(sac), "number") or 0 do
			local info = lisible(C_Container.GetContainerItemInfo(sac, emplacement), "table")
			if info then
				local id, icone = lisible(info.itemID, "number"), info.iconFileID
				if id and (lisible(icone, "number") or lisible(icone, "string")) then
					local objet = { origine = "sac", sac = sac, emplacement = emplacement, id = id, icone = icone, qualite = lisible(info.quality, "number") }
					objet.classe = select(3, instantane(id))
					objet.famille = S.FamilleDe(objet, classes)
					candidats[#candidats + 1] = objet
				end
			end
		end
	end
end

-- Ce que le personnage porte : GetInventoryItemID (Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:1809),
-- de INVSLOT_FIRST_EQUIPPED à INVSLOT_LAST_EQUIPPED (Blizzard_FrameXMLBase/Constants.lua:136, 155).
-- Seulement si l'infobulle sait montrer un objet porté (SetInventoryItem :
-- Blizzard_FrameXML/Camelot/EquipmentFlyout.lua:389).
local function objetsPortes(candidats, classes)
	local premier, dernier = lisible(ns.Resoudre("INVSLOT_FIRST_EQUIPPED"), "number"), lisible(ns.Resoudre("INVSLOT_LAST_EQUIPPED"), "number")
	if not (premier and dernier and type(GetInventoryItemID) == "function" and GameTooltip and GameTooltip.SetInventoryItem) then return end
	for emplacement = premier, dernier do
		local id = lisible(GetInventoryItemID("player", emplacement), "number")
		if id then
			local existe, icone, classe = instantane(id)
			if existe and icone then
				local objet = { origine = "porte", emplacement = emplacement, id = id, icone = icone, classe = classe, qualite = qualiteDe(id) }
				objet.famille = S.FamilleDe(objet, classes)
				candidats[#candidats + 1] = objet
			end
		end
	end
end

-- Les objets d'exemple connus (S.EXEMPLES_CONNUS), pour les familles que le personnage n'a pas.
-- Seulement ceux que ce client connaît, et si l'infobulle sait montrer un objet par son numéro
-- (SetItemByID : Blizzard_EncounterJournal/Mainline/Blizzard_LootJournalItems.lua:119).
local function objetsDExemple(candidats)
	if not (GameTooltip and GameTooltip.SetItemByID) then return end
	for _, exemple in ipairs(S.EXEMPLES_CONNUS) do
		local existe, icone = instantane(exemple.id)
		if existe and icone then
			candidats[#candidats + 1] = { origine = "exemple", id = exemple.id, icone = icone, famille = exemple.famille, qualite = qualiteDe(exemple.id) }
		end
	end
end

local function candidats()
	local trouves, classes = {}, classesDuJeu()
	objetsDesSacs(trouves, classes)
	objetsPortes(trouves, classes)
	objetsDExemple(trouves)
	return trouves
end

-- L'infobulle du jeu est-elle en ce moment celle de notre aperçu ?
local function apercuPose()
	return GameTooltip ~= nil and apercu.zone ~= nil and GameTooltip:IsOwned(apercu.zone) == true
end

-- Les infobulles de comparaison du jeu (« Équipé : … »). Dès qu'un objet équipable est posé dans
-- GameTooltip, le jeu les ouvre à côté si « toujours comparer » est coché ou si Maj est tenue
-- (Blizzard_SharedXMLGame/Tooltip/TooltipDataRules.lua:168-171 ; TooltipUtil.lua:4-7), et les
-- rouvre à chaque rafraîchissement des données. Elles n'ont rien à faire dans l'aperçu.
-- Liste : GameTooltip.shoppingTooltips (Blizzard_GameTooltip/Mainline/GameTooltip.lua:955).
local function infobullesDeComparaison()
	local infobulles = GameTooltip and GameTooltip.shoppingTooltips
	if type(infobulles) ~= "table" then return {} end
	return infobulles
end

local function rangerComparaison()
	for _, infobulle in ipairs(infobullesDeComparaison()) do
		if type(infobulle) == "table" and infobulle.Hide then infobulle:Hide() end
	end
end

-- Posé une seule fois, sans rien remplacer (HookScript) : tant que l'aperçu est affiché, une
-- infobulle de comparaison qui s'ouvre est refermée aussitôt. Sans effet partout ailleurs.
local function surveillerComparaison()
	if apercu.surveille then return end
	apercu.surveille = true
	for _, infobulle in ipairs(infobullesDeComparaison()) do
		if type(infobulle) == "table" and infobulle.HookScript then
			infobulle:HookScript("OnShow", function(soi)
				if apercuPose() then soi:Hide() end
			end)
		end
	end
end

-- Ferme l'aperçu, et seulement lui : l'infobulle de quelqu'un d'autre n'est jamais touchée.
-- Fermer GameTooltip range aussi ses comparaisons (GameTooltip.lua:395-412).
local function cacherApercu()
	if not apercuPose() then return end
	rangerComparaison()
	GameTooltip:Hide()
end

local function exempleChoisi()
	for _, objet in ipairs(apercu.exemples) do
		if objet.id == apercu.choisi then return objet end
	end
	return apercu.exemples[1]
end

-- La phrase sous les icônes : ce que l'objet choisi sert à montrer (S.Legende), et une suite s'il y a lieu.
local function ecrireLegende(objet, suite)
	if not objet or onglet ~= "infobulle" then
		apercu.legende:SetText("")
		return
	end
	apercu.legende:SetText(S.Legende(objet) .. (suite and (" " .. suite) or ""))
end

-- Un objet d'exemple que le personnage n'a jamais vu n'est pas forcément connu du client : le jeu
-- doit aller le chercher, et la réponse arrive plus tard. Même couple que le jeu lui-même
-- (Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua:18) : C_Item.RequestLoadItemDataByID
-- (ItemDocumentation.lua:1710), puis l'événement ITEM_DATA_LOAD_RESULT (:1857, numéro et réussite).
-- C_Item.IsItemDataCachedByID (:1520) dit si c'est déjà fait. Sans ces fonctions : on montre tout de suite.
local function dejaCharge(id)
	if not (C_Item and C_Item.IsItemDataCachedByID and C_Item.RequestLoadItemDataByID) then return true end
	return lisible(C_Item.IsItemDataCachedByID(id), "boolean") ~= false
end

local function neplusAttendre()
	if not apercu.attendu then return end
	apercu.attendu = nil
	apercu.zone:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
end

local function attendre(id)
	if apercu.attendu == id then return end
	apercu.attendu = id
	apercu.zone:RegisterEvent("ITEM_DATA_LOAD_RESULT")
	C_Item.RequestLoadItemDataByID(id)
end

-- Pas d'aperçu en combat : une infobulle remplie par un appel de zant serait rafraîchie par le jeu
-- pendant le combat (même famille que le bug du 23/11/2026, docs/journal.md).
-- PLAYER_REGEN_DISABLED part juste avant le verrouillage : on retient l'annonce nous-mêmes.
local combatAnnonce = false
local function enCombat()
	return combatAnnonce or InCombatLockdown() == true
end

-- Pose dans l'infobulle l'objet choisi, selon d'où il vient.
local function poser(objet)
	if objet.origine == "exemple" then
		GameTooltip:SetItemByID(objet.id)
	elseif objet.origine == "porte" then
		GameTooltip:SetInventoryItem("player", objet.emplacement)
	else
		GameTooltip:SetBagItem(objet.sac, objet.emplacement)
	end
end

-- Affiche (ou réaffiche, après un changement) l'infobulle de l'objet choisi sous les icônes :
-- un seul objet, sans comparaison. Rien tant que la fenêtre n'est pas réellement à l'écran.
local function montrerApercu()
	local objet = exempleChoisi()
	local fenetre = ns.Fenetre()
	ecrireLegende(objet)
	if onglet ~= "infobulle" or not objet or not GameTooltip or enCombat()
		or not apercu.zone:IsShown() or not (fenetre and fenetre:IsShown()) then
		neplusAttendre()
		cacherApercu()
		return
	end
	if objet.origine == "exemple" then
		if apercu.introuvables[objet.id] then
			neplusAttendre()
			cacherApercu()
			ecrireLegende(objet, "Le jeu n'a pas pu le charger : choisis une autre icône.")
			return
		elseif not dejaCharge(objet.id) then
			cacherApercu()
			ecrireLegende(objet, "Le jeu va le chercher : un instant.")
			attendre(objet.id)
			return
		end
	end
	neplusAttendre()
	surveillerComparaison()
	GameTooltip:SetOwner(apercu.zone, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	GameTooltip:SetPoint("TOPLEFT", apercu.ancre, "BOTTOMLEFT", 0, -6)
	poser(objet)
	GameTooltip:Show()
	rangerComparaison()
end

-- La réponse du jeu pour l'objet d'exemple attendu : on l'affiche, ou on dit qu'il est introuvable.
local function surChargement(_, _, id, reussi)
	id = lisible(id, "number")
	if not id or id ~= apercu.attendu then return end
	neplusAttendre()
	if lisible(reussi, "boolean") ~= true then apercu.introuvables[id] = true end
	montrerApercu()
end

local function rafraichirApercu(visible)
	apercu.zone:SetShown(visible)
	if not visible then
		neplusAttendre()
		cacherApercu()
		return
	end
	apercu.exemples = (onglet == "infobulle") and S.Exemples(candidats(), NOMBRE_EXEMPLES) or {}
	local choisi = exempleChoisi()
	apercu.choisi = choisi and choisi.id or nil
	for i, bouton in ipairs(apercu.boutons) do
		local objet = apercu.exemples[i]
		bouton.objet = objet
		if objet then
			bouton.icone:SetTexture(objet.icone)
			bouton.choix:SetShown(objet.id == apercu.choisi)
		end
		bouton.cadre:SetShown(objet ~= nil)
	end
	if onglet ~= "infobulle" then
		apercu.aide:SetText("Pour voir le résultat, ouvre tes sacs à côté de cette fenêtre.")
	elseif not GameTooltip then
		apercu.aide:SetText("Pas d'aperçu possible ici : survole un objet de tes sacs pour voir le résultat.")
	elseif enCombat() then
		apercu.aide:SetText("En combat : pas d'aperçu.")
	elseif #apercu.exemples == 0 then
		apercu.aide:SetText("Aucun objet à montrer : pas d'aperçu.")
	else
		apercu.aide:SetText("Voici la vraie infobulle d'un objet. Elle change dès que tu cliques un interrupteur. Il y a un objet de chaque sorte : survole une icône pour en changer.")
	end
	montrerApercu()
end

local function creerApercu(cadre)
	local zone = CreateFrame("Frame", nil, cadre)
	zone:SetSize(LARGEUR_APERCU, 150)
	zone:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, -HAUT)
	-- Quoi qu'il arrive à la page (autre page, fenêtre fermée, Échap), l'aperçu part avec elle.
	zone:SetScript("OnHide", function()
		neplusAttendre()
		cacherApercu()
	end)
	zone:SetScript("OnEvent", surChargement)
	apercu.zone = zone

	local titre = zone:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 0, 0)
	titre:SetText("Aperçu")

	apercu.aide = zone:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	apercu.aide:SetPoint("TOPLEFT", 0, -24)
	apercu.aide:SetWidth(LARGEUR_APERCU)
	apercu.aide:SetJustifyH("LEFT")

	for i = 1, NOMBRE_EXEMPLES do
		-- Une table à nous par icône : rien n'est écrit dans le cadre lui-même.
		local bouton = { cadre = CreateFrame("Button", nil, zone) }
		bouton.cadre:SetSize(34, 34)
		bouton.cadre:SetPoint("TOPLEFT", (i - 1) * 38, -66)
		bouton.icone = bouton.cadre:CreateTexture(nil, "ARTWORK")
		bouton.icone:SetAllPoints()
		bouton.choix = bouton.cadre:CreateTexture(nil, "OVERLAY")
		bouton.choix:SetAllPoints()
		bouton.choix:SetColorTexture(1, 0.82, 0, 0.3)
		local function choisir()
			if not bouton.objet then return end
			apercu.choisi = bouton.objet.id
			for _, autre in ipairs(apercu.boutons) do
				autre.choix:SetShown(autre.objet ~= nil and autre.objet.id == apercu.choisi)
			end
			montrerApercu()
		end
		bouton.cadre:SetScript("OnEnter", choisir)
		bouton.cadre:SetScript("OnClick", choisir)
		apercu.boutons[i] = bouton
	end

	-- Sous les icônes : ce que l'objet choisi sert à montrer (trois lignes au plus).
	apercu.legende = zone:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	apercu.legende:SetPoint("TOPLEFT", 0, -106)
	apercu.legende:SetWidth(LARGEUR_APERCU)
	apercu.legende:SetJustifyH("LEFT")
	apercu.legende:SetJustifyV("TOP")
	apercu.legende:SetMaxLines(3)

	-- L'infobulle se pose sous cette ligne.
	apercu.ancre = CreateFrame("Frame", nil, zone)
	apercu.ancre:SetSize(LARGEUR_APERCU, 1)
	apercu.ancre:SetPoint("TOPLEFT", 0, -146)
end

---------------------------------------------------------------------------
-- Les titres de groupe et les lignes de la liste
---------------------------------------------------------------------------

-- Icône de l'addon, telle qu'il la déclare lui-même (AddonList.lua:390 fait de même) ; rien sinon.
local function icone(addon)
	if not C_AddOns.GetAddOnMetadata then return "" end
	local texture = lisible(C_AddOns.GetAddOnMetadata(addon, "IconTexture"), "string")
	if not texture or texture == "" then return "" end
	return "|T" .. texture .. ":18:18|t "
end

local function creerTitre()
	local titre = {}
	titre.cadre = CreateFrame("Button", nil, liste.cadre)
	titre.cadre:SetHeight(HAUTEUR_TITRE - 6)
	titre.fond = titre.cadre:CreateTexture(nil, "BACKGROUND")
	titre.fond:SetAllPoints()
	titre.fond:SetColorTexture(1, 1, 1, 0.07)
	local survol = titre.cadre:CreateTexture(nil, "HIGHLIGHT")
	survol:SetAllPoints()
	survol:SetColorTexture(1, 1, 1, 0.06)
	-- Un clic sur le titre replie ou déplie le groupe (gardé dans ZantDB.sources.replis), comme
	-- sur la page « Carte et minimap ». La note de fin de liste n'est pas un groupe : rien.
	titre.cadre:SetScript("OnClick", function()
		if titre.estNote or not titre.groupe then return end
		A.Replier(titre.groupe)
		ns.pageSources.rafraichir()
	end)
	titre.texte = titre.cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre.texte:SetPoint("LEFT", 6, 0)
	titre.texte:SetPoint("RIGHT", -4, 0)
	titre.texte:SetJustifyH("LEFT")
	titre.texte:SetWordWrap(false)
	-- La note de fin de liste (addons non chargés) : en petit, en gris, sans fond.
	titre.note = titre.cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	titre.note:SetPoint("LEFT", 6, 0)
	titre.note:SetPoint("RIGHT", -4, 0)
	titre.note:SetJustifyH("LEFT")
	titres[#titres + 1] = titre
	return titre
end

local function apresClic(message)
	ns.pageSources.rafraichir()
	texteMessage:SetText(message)
end

local function creerLigne()
	local ligne = {}
	ligne.cadre = CreateFrame("Frame", nil, liste.cadre)
	ligne.cadre:SetHeight(HAUTEUR_LIGNE - 2)

	-- L'interrupteur commun (ns.Style.Interrupteur) : sa gemme et son texte disent l'état actuel ;
	-- un clic le change.
	local interrupteur = ns.Style.Interrupteur(ligne.cadre, {
		largeur = LARGEUR_ETAT - 14, hauteur = 24,
		surClic = function()
			if not ligne.source then return end
			local _, message = A.Cliquer(ligne.source)
			apresClic(message)
		end,
	})
	interrupteur:SetPoint("TOPLEFT", 0, -4)
	ligne.interrupteur = interrupteur
	-- Pour une ligne sans interrupteur : son état, en simple texte.
	ligne.texteSeul = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ligne.texteSeul:SetPoint("TOPLEFT", 2, -9)
	ligne.etat = interrupteur.pieces.texte -- le texte d'état en service sur cette ligne (voir dessinerInterrupteur)

	-- Pour les lignes qui se règlent chez l'addon : le bouton qui ouvre ses options.
	ligne.options = CreateFrame("Button", nil, ligne.cadre, "UIPanelButtonTemplate")
	ligne.options:SetSize(LARGEUR_OPTIONS - 6, 22)
	ligne.options:SetPoint("TOPRIGHT", 0, -4)
	ligne.options:SetText("Ouvrir ses options")
	ligne.options:SetScript("OnClick", function()
		if not ligne.source then return end
		local _, message = A.Cliquer(ligne.source)
		apresClic(message)
	end)

	-- Première ligne : l'icône et le nom de l'addon, puis l'information.
	ligne.nom = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ligne.nom:SetPoint("TOPLEFT", LARGEUR_ETAT, -2)
	ligne.nom:SetJustifyH("LEFT")
	ligne.nom:SetWordWrap(false)

	ligne.detail = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ligne.detail:SetPoint("TOPLEFT", LARGEUR_ETAT, -20)
	ligne.detail:SetJustifyH("LEFT")
	ligne.detail:SetJustifyV("TOP")
	ligne.detail:SetMaxLines(3)

	lignes[#lignes + 1] = ligne
	return ligne
end

-- Dessine l'interrupteur dans l'état donné ; `actif` : il répond au clic.
local function dessinerInterrupteur(ligne, presentation, actif)
	local inter = ligne.interrupteur
	inter:Activer(actif)
	inter:SetShown(actif)
	ligne.texteSeul:SetShown(not actif)
	if actif then
		-- Vert : affiché. Rouge : caché.
		inter:Regler(presentation.ton == "vert", presentation.etat)
		ligne.texteSeul:SetText("")
		ligne.etat = inter.pieces.texte
	else
		-- Pas d'interrupteur : seulement l'état, écrit en clair.
		local ton = TONS[presentation.ton] or TONS.gris
		ligne.texteSeul:SetText(presentation.etat)
		ligne.texteSeul:SetTextColor(ton[1], ton[2], ton[3])
		ligne.etat = ligne.texteSeul
	end
end

local function remplirLigne(ligne, element, largeur)
	local source = element.source
	local etat, valeur, remarque = A.Etat(source)
	local controle, pret = A.Controle(source, etat)
	local p = S.Presenter(source, etat, controle, pret, element, remarque, S.Variante(source, valeur))
	ligne.source, ligne.groupe = source, element.groupe
	dessinerInterrupteur(ligne, p, controle == "interrupteur" and pret)
	ligne.options:SetShown(controle == "options")
	ligne.options:SetEnabled(pret)
	-- Pour les essais : le contrôle qui sert sur cette ligne.
	ligne.bouton = (controle == "options") and ligne.options or ligne.interrupteur
	local largeurTexte = largeur - LARGEUR_ETAT - (controle == "options" and LARGEUR_OPTIONS or 0)
	ligne.nom:SetWidth(largeurTexte)
	ligne.detail:SetWidth(largeurTexte)
	if p.grise then
		ligne.nom:SetText(icone(source.addon) .. "|cffb09860" .. p.addon .. "|r  |cffa6a6a6" .. p.nom .. "|r")
		ligne.detail:SetTextColor(0.55, 0.55, 0.55)
	else
		ligne.nom:SetText(icone(source.addon) .. "|cffffd100" .. p.addon .. "|r  " .. p.nom)
		ligne.detail:SetTextColor(0.78, 0.78, 0.78)
	end
	ligne.detail:SetText(p.detail)
end

local function remplirTitre(titre, element)
	local note = element.sorte == "note"
	titre.groupe = element.groupe
	titre.estNote = note
	titre.fond:SetShown(not note)
	titre.texte:SetShown(not note)
	titre.note:SetShown(note)
	-- La note ne se clique pas et ne s'éclaire pas au survol.
	titre.cadre:EnableMouse(not note)
	if note then
		titre.note:SetText(element.texte)
	else
		-- « - » : déplié, « + » : replié (même signe que les familles de la page Carte).
		titre.texte:SetText((element.replie and "+ " or "- ") .. S.TitreGroupe(element))
	end
end

local function rafraichir()
	if not cadrePage then return end
	local etats = A.Etats()
	local largeur, hauteur = taille()
	local avecApercu = largeur >= LARGEUR_MIN_APERCU
	local largeurListe = math.max(200, (avecApercu and (largeur - LARGEUR_APERCU - ESPACE) or largeur) - LARGEUR_BARRE)
	local elements = S.Elements(onglet, etats, A.Replis())
	local positions, total = S.Disposer(elements, HAUTEUR_TITRE, HAUTEUR_LIGNE, HAUTEUR_NOTE)
	liste.contenu, liste.vue = total, math.max(HAUTEUR_LIGNE, hauteur - HAUT - BAS)
	liste.zone:SetSize(largeurListe, liste.vue)
	liste.cadre:SetSize(largeurListe, math.max(1, total))

	local nombreTitres, nombreLignes = 0, 0
	for i, element in ipairs(elements) do
		if element.sorte == "ligne" then
			nombreLignes = nombreLignes + 1
			local ligne = lignes[nombreLignes] or creerLigne()
			ligne.cadre:ClearAllPoints()
			ligne.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", 8, -positions[i])
			ligne.cadre:SetWidth(largeurListe - 8)
			remplirLigne(ligne, element, largeurListe - 8)
			ligne.cadre:Show()
		else
			nombreTitres = nombreTitres + 1
			local titre = titres[nombreTitres] or creerTitre()
			titre.cadre:ClearAllPoints()
			titre.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", 0, -positions[i] - 4)
			titre.cadre:SetWidth(largeurListe)
			remplirTitre(titre, element)
			titre.cadre:Show()
		end
	end
	for i = nombreTitres + 1, #titres do titres[i].cadre:Hide() end
	for i = nombreLignes + 1, #lignes do
		lignes[i].source = nil
		lignes[i].cadre:Hide()
	end
	defiler(liste.position) -- la position est gardée (bornée) : un clic ne fait pas remonter la liste

	for _, definition in ipairs(ONGLETS) do
		local bouton = boutonsOnglets[definition.id]
		if definition.id == onglet then
			bouton:LockHighlight()
			accroche:SetText(definition.accroche)
		else
			bouton:UnlockHighlight()
		end
	end
	accroche:SetWidth(largeur - 8)
	texteMessage:SetWidth(math.max(100, largeur - 12))
	local changements = #A.Historique()
	annuler:SetText("Annuler mes changements (" .. changements .. ")")
	annuler:SetEnabled(changements > 0)
	rafraichirApercu(avecApercu)
end
ns.pageSources.rafraichir = rafraichir

local function creer(cadre)
	cadrePage = cadre

	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 4, -4)
	titre:SetText("Infobulles et sacs")

	accroche = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	accroche:SetPoint("TOPLEFT", 4, -28)
	accroche:SetJustifyH("LEFT")
	accroche:SetJustifyV("TOP")

	local regle = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	regle:SetPoint("TOPLEFT", 4, -50)
	regle:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	regle:SetJustifyH("LEFT")
	regle:SetTextColor(0.75, 0.75, 0.75)
	regle:SetText(REGLE)

	local gauche
	for _, definition in ipairs(ONGLETS) do
		local bouton = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
		bouton:SetSize(150, 24)
		if gauche then
			bouton:SetPoint("LEFT", gauche, "RIGHT", 6, 0)
		else
			bouton:SetPoint("TOPLEFT", 4, -86)
		end
		bouton:SetText(definition.titre)
		bouton:SetScript("OnClick", function()
			-- Changer d'onglet ramène en haut de la liste ; recliquer le même onglet aussi.
			onglet, liste.position = definition.id, 0
			rafraichir()
		end)
		boutonsOnglets[definition.id] = bouton
		gauche = bouton
	end

	annuler = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	annuler:SetSize(230, 24)
	annuler:SetPoint("LEFT", gauche, "RIGHT", 24, 0)
	annuler:SetScript("OnClick", function()
		local _, message = A.Annuler()
		apresClic(message)
	end)

	texteMessage = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteMessage:SetPoint("BOTTOMLEFT", cadre, "BOTTOMLEFT", 4, 6)
	texteMessage:SetJustifyH("LEFT")
	texteMessage:SetWordWrap(false)
	texteMessage:SetTextColor(1, 0.82, 0)

	creerListe(cadre)
	creerApercu(cadre)

	local p = ns.pageSources
	p.annuler, p.message, p.accroche = annuler, texteMessage, accroche
end

-- La page est-elle réellement à l'écran ?
local function visible()
	local fenetre = ns.Fenetre()
	return cadrePage ~= nil and cadrePage:IsShown() and fenetre ~= nil and fenetre:IsShown()
		and ns.PageCourante() ~= nil and ns.PageCourante().id == "sources"
end

-- Début d'un combat : l'aperçu ouvert est refermé tout de suite (et seulement lui), et la page le
-- dit. Fin du combat : il revient si la page est encore à l'écran.
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	combatAnnonce = true
	if not cadrePage then return end
	neplusAttendre()
	cacherApercu()
	if visible() then rafraichir() end
end)
ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	combatAnnonce = false
	if visible() then rafraichir() end
end)

ns.Page({ id = "sources", titre = "Infobulles et sacs", ordre = 650, creer = creer, afficher = rafraichir,
	cacher = function()
		neplusAttendre()
		cacherApercu()
	end })
