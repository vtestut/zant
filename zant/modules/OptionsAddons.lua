-- zant, « Options des addons » et « Raccourcis » : tout ce qui parle au jeu pour ces deux pages.
--
-- 1. Lire la liste des panneaux d'options que les addons ont inscrits dans le jeu (lecture seule).
-- 2. Ouvrir le panneau du jeu sur une catégorie, ou la vraie fenêtre d'options d'un addon.
-- 3. Module « options », Oui par défaut (essai en jeu réussi le 22/11/2026) : emprunter le cadre
--    d'un panneau « canvas » (un cadre qui appartient à l'addon) pour le montrer dans la page,
--    puis le rendre à l'identique.
-- 4. Lire les raccourcis des addons, en changer un, en enlever un (hors combat, sur un clic).
--
-- Règle tenue partout : on ne fait que LIRE le panneau d'options du jeu (SettingsPanel). On n'y
-- écrit rien, on n'y accroche rien, on ne change ni son parent ni ses scripts.
--
-- Ce que fait le jeu lui-même, et que le point 3 imite (Blizzard_Settings_Shared/Blizzard_SettingsPanel.lua) :
--   afficher un canvas (:948-964) : SetParent(sa zone), ClearAllPoints, ses ancres ou SetAllPoints,
--     Show, puis OnRefresh du cadre s'il en a un ;
--   le ranger (:918-931) : SetParent(nil), ClearAllPoints, Hide ;
--   OnRefresh de TOUS les canvas à chaque ouverture du panneau (:192, :606-610) ;
--   OnCommit de tous les canvas à la fermeture et sur « Appliquer » (:249-250, :284-286, :592-598) ;
--   OnDefault seulement sur « Par défaut » (:1-5, :531-538, :600-604) : zant ne l'appelle jamais.
local _, ns = ...

local R = ns.OptionsRegles
local O = {}
ns.OptionsAddons = O

local ID = "options"

-- La valeur si elle est lisible et du bon type, sinon nil (une valeur secrète ne se compare pas).
local function lisible(valeur, sorte)
	if issecretvalue ~= nil and issecretvalue(valeur) then return nil end
	if type(valeur) ~= sorte then return nil end
	return valeur
end

-- Une fonction du jeu par son nom, ou nil si elle n'existe pas sur ce client.
local function fonction(chemin)
	local trouvee = ns.Resoudre(chemin)
	if type(trouvee) ~= "function" then return nil end
	return trouvee
end

-- Un texte du jeu par son nom de variable globale (« BINDING_NAME_… »), ou nil.
local function texteDuJeu(cle)
	return lisible(_G[cle], "string")
end

---------------------------------------------------------------------------
-- 1. Les panneaux d'options inscrits dans le jeu (lecture seule)
---------------------------------------------------------------------------

-- Le panneau d'options du jeu (Blizzard_SettingsPanel.xml:4), ou nil.
local function panneau()
	local cadre = ns.Resoudre("SettingsPanel")
	if type(cadre) ~= "table" or type(cadre.GetAllCategories) ~= "function" or type(cadre.GetLayout) ~= "function" then return nil end
	return cadre
end

function O.Disponible()
	return panneau() ~= nil and lisible(ns.Resoudre("Settings.CategorySet.AddOns"), "number") ~= nil
end

-- Le panneau du jeu est-il à l'écran ?
function O.PanneauOuvert()
	local cadre = panneau()
	return cadre ~= nil and type(cadre.IsShown) == "function" and cadre:IsShown() == true
end

-- Les addons chargés : { dossier = , titre = } (C_AddOns.GetAddOnInfo rend le dossier puis le
-- titre : Blizzard_Minimap/Mainline/AddonCompartment.lua:104-107).
function O.Addons()
	local addons = {}
	if not (C_AddOns.GetNumAddOns and C_AddOns.GetAddOnInfo) then return addons end
	for i = 1, lisible(C_AddOns.GetNumAddOns(), "number") or 0 do
		local dossier, titre = C_AddOns.GetAddOnInfo(i)
		dossier, titre = lisible(dossier, "string"), lisible(titre, "string")
		if dossier and C_AddOns.IsAddOnLoaded(dossier) then
			addons[#addons + 1] = { dossier = dossier, titre = titre or dossier }
		end
	end
	return addons
end

-- L'icône que l'addon déclare lui-même (Blizzard_AddOnList/AddonList.lua:390 fait de même), ou nil.
function O.Icone(dossier)
	if not dossier or not C_AddOns.GetAddOnMetadata then return nil end
	local texture = lisible(C_AddOns.GetAddOnMetadata(dossier, "IconTexture"), "string")
	if not texture or texture == "" then return nil end
	return texture
end

-- La fiche d'une catégorie du jeu : une table À NOUS (rien n'est écrit dans celle du jeu).
-- Nom et identifiant : Blizzard_Category.lua:13-19. Sa disposition : Blizzard_SettingsPanel.lua:774-776.
-- Canvas ou verticale : Blizzard_SettingsLayouts.lua:3, 9-11 ; le cadre d'un canvas : :69-71.
local function decrire(cadrePanneau, categorie, dossier)
	if type(categorie) ~= "table" or type(categorie.GetID) ~= "function" or type(categorie.GetName) ~= "function" then return nil end
	local id, nom = lisible(categorie:GetID(), "number"), lisible(categorie:GetName(), "string")
	if not id or not nom or nom == "" then return nil end
	local fiche = { id = id, nom = nom, sorte = "inconnue", dossier = dossier, sous = {} }
	local disposition = cadrePanneau:GetLayout(categorie)
	local sortes = ns.Resoudre("SettingsLayoutMixin.LayoutType")
	if type(disposition) == "table" and type(disposition.GetLayoutType) == "function" and type(sortes) == "table" then
		local sorte = lisible(disposition:GetLayoutType(), "number")
		if sorte and sorte == sortes.Canvas and type(disposition.GetFrame) == "function" then
			fiche.sorte, fiche.disposition = "canvas", disposition
		elseif sorte and sorte == sortes.Vertical then
			fiche.sorte = "verticale"
		end
	end
	return fiche
end

-- Tous les panneaux des addons, avec leurs sous-catégories, et les addons qui n'ont que leur
-- propre fenêtre. Liste des catégories : Blizzard_SettingsPanel.lua:813-815 ; celles des addons :
-- Blizzard_Category.lua:76-78 et Blizzard_Settings.lua:24 ; sous-catégories : Blizzard_Category.lua:84-86.
function O.Categories()
	local categories, fenetres = {}, {}
	local cadrePanneau = panneau()
	local addons = O.Addons()
	local vus = {}
	local jeuAddons = lisible(ns.Resoudre("Settings.CategorySet.AddOns"), "number")
	local toutes = cadrePanneau and jeuAddons and cadrePanneau:GetAllCategories() or nil
	if type(toutes) == "table" then
		for _, categorie in ipairs(toutes) do
			if type(categorie) == "table" and type(categorie.GetCategorySet) == "function" and categorie:GetCategorySet() == jeuAddons then
				local nom = type(categorie.GetName) == "function" and lisible(categorie:GetName(), "string") or nil
				local dossier = R.TrouverDossier(nom, addons)
				local fiche = decrire(cadrePanneau, categorie, dossier)
				if fiche then
					if dossier then vus[dossier] = true end
					local sous = type(categorie.GetSubcategories) == "function" and categorie:GetSubcategories() or nil
					if type(sous) == "table" then
						for _, enfant in ipairs(sous) do
							local ficheEnfant = decrire(cadrePanneau, enfant, dossier)
							if ficheEnfant then fiche.sous[#fiche.sous + 1] = ficheEnfant end
						end
					end
					categories[#categories + 1] = fiche
				end
			end
		end
	end
	for dossier, ouverture in pairs(R.OUVERTURES) do
		if ouverture.horsPanneau and not vus[dossier] and C_AddOns.IsAddOnLoaded(dossier) and O.Ouverture(dossier) then
			fenetres[#fenetres + 1] = { dossier = dossier, nom = ouverture.titre or dossier }
		end
	end
	return categories, fenetres
end

---------------------------------------------------------------------------
-- 2. Ouvrir
---------------------------------------------------------------------------

-- La fonction qui ouvre les vraies options de cet addon, si on en connaît une et qu'elle existe
-- en ce moment ; sinon nil. La fonction rendue OUVRE toujours, même quand celle de l'addon
-- bascule (un second appel refermerait) : elle rend "deja" si la fenêtre était déjà affichée et
-- qu'elle n'a donc rien appelé. Elle touche au code d'un autre addon : à appeler sous pcall.
function O.Ouverture(dossier)
	local ouverture = dossier and R.OUVERTURES[dossier]
	if not ouverture or not C_AddOns.IsAddOnLoaded(dossier) then return nil end
	-- La fenêtre que la commande de l'addon ouvre et referme est-elle déjà à l'écran ?
	local function dejaOuverte()
		if not ouverture.bascule then return false end
		local cadre = ns.Resoudre(ouverture.bascule)
		return type(cadre) == "table" and type(cadre.IsShown) == "function" and cadre:IsShown() == true
	end
	if ouverture.objet then
		local objet = ns.Resoudre(ouverture.objet)
		if type(objet) ~= "table" or type(objet[ouverture.methode]) ~= "function" then return nil end
		return function()
			if dejaOuverte() then return "deja" end
			-- Avec un argument, la méthode ouvre sans jamais refermer : la dernière page que
			-- l'addon a retenue, sinon sa page générale (comme son propre bouton).
			local argument = ouverture.argument
			if ouverture.memoire then
				argument = lisible(ns.Resoudre(ouverture.objet .. "." .. ouverture.memoire), "string") or argument
			end
			if argument ~= nil then
				objet[ouverture.methode](objet, argument)
			else
				objet[ouverture.methode](objet)
			end
			return nil
		end
	end
	local commande = SlashCmdList[ouverture.commande]
	if type(commande) ~= "function" then return nil end
	return function()
		if dejaOuverte() then return "deja" end
		commande(ouverture.suite)
		return nil
	end
end

local REFUS_COMBAT = "Pas en combat : le jeu refuse d'ouvrir ses options pendant un combat."

-- Ouvre les vraies options d'un addon par sa fonction ou sa commande publique.
function O.OuvrirFenetre(dossier, nom)
	if InCombatLockdown() then return false, REFUS_COMBAT end
	local ouvrir = O.Ouverture(dossier)
	if not ouvrir then return false, (nom or dossier) .. " : je ne trouve plus comment ouvrir ses options." end
	-- Appel vers un autre addon : le seul endroit où pcall est permis (CLAUDE.md).
	local reussi, erreur = pcall(ouvrir)
	if not reussi then
		ns.Debug("options : l'ouverture de " .. tostring(dossier) .. " a échoué : " .. tostring(erreur))
		return false, (nom or dossier) .. " : ses options ne se sont pas ouvertes."
	end
	if erreur == "deja" then return true, (nom or dossier) .. " : ses options sont déjà ouvertes, dans sa propre fenêtre." end
	return true, (nom or dossier) .. " : ses options sont ouvertes dans sa propre fenêtre."
end

-- Ouvre le panneau du jeu sur cette catégorie, ou la vraie fenêtre de l'addon s'il en a une.
-- Settings.OpenToCategory(categoryID, scrollToElementName) : Blizzard_Settings.lua:144-146 ;
-- l'identifiant est un nombre (SettingsUtilDocumentation.lua:15-24). Refusé en combat : le panneau
-- s'ouvre par ShowUIPanel (Blizzard_SettingsPanel.lua:305-307).
function O.OuvrirCategorie(fiche, avecFenetre)
	if InCombatLockdown() then return false, REFUS_COMBAT end
	if avecFenetre and O.Ouverture(fiche.dossier) then return O.OuvrirFenetre(fiche.dossier, fiche.nom) end
	local ouvrir = fonction("Settings.OpenToCategory")
	if not ouvrir then return false, "Le panneau d'options du jeu est introuvable." end
	-- Le jeu va vouloir ses cadres : on rend d'abord celui qu'on tient.
	O.Rendre("ouverture du panneau du jeu")
	ouvrir(fiche.id)
	return true, fiche.nom .. " : ouvert dans les options du jeu."
end

---------------------------------------------------------------------------
-- 3. Emprunter un canvas (module « options »)
---------------------------------------------------------------------------
local emprunt -- { cadre, hote, fiche, parent, montre, points = { { point, relatif, pointRelatif, x, y } }, largeur, hauteur }

local METHODES = { "SetParent", "GetParent", "ClearAllPoints", "SetPoint", "SetAllPoints", "Show", "Hide", "IsShown", "GetNumPoints", "GetPoint" }

-- Le panneau emprunté en ce moment (sa fiche), ou nil.
function O.Emprunt()
	return emprunt and emprunt.fiche or nil
end

-- Appelle une méthode facultative d'un cadre d'un autre addon (OnRefresh, OnCommit).
local function appelTiers(cadre, methode)
	local aAppeler = cadre[methode]
	if type(aAppeler) ~= "function" then return end
	local reussi, erreur = pcall(aAppeler, cadre)
	if not reussi then ns.Debug("options : " .. methode .. " a échoué : " .. tostring(erreur)) end
end

-- L'état du cadre avant emprunt : parent, ancres, visibilité, et sa taille s'il n'a aucune ancre
-- (avec des ancres, la taille se déduit d'elles). nil si une valeur est illisible.
local function photographier(cadre)
	local etat = { parent = cadre:GetParent(), montre = cadre:IsShown() and true or false, points = {} }
	local nombre = lisible(cadre:GetNumPoints(), "number")
	if not nombre then return nil end
	for i = 1, nombre do
		local point, relatif, pointRelatif, x, y = cadre:GetPoint(i)
		if not (lisible(point, "string") and lisible(pointRelatif, "string") and lisible(x, "number") and lisible(y, "number")) then return nil end
		if relatif ~= nil and not lisible(relatif, "table") then return nil end
		etat.points[i] = { point, relatif, pointRelatif, x, y }
	end
	if nombre == 0 and type(cadre.GetSize) == "function" and type(cadre.SetSize) == "function" then
		local largeur, hauteur = cadre:GetSize()
		etat.largeur, etat.hauteur = lisible(largeur, "number"), lisible(hauteur, "number")
	end
	return etat
end

local attente = 0

-- Rend le cadre emprunté dans l'état exact où on l'a pris. Si quelqu'un l'a déjà repris (le jeu,
-- son addon), on l'oublie sans y toucher. Rend true s'il y avait quelque chose à rendre.
function O.Rendre(raison)
	local e = emprunt
	if not e then return false end
	emprunt = nil
	e.hote:SetScript("OnUpdate", nil)
	local cadre = e.cadre
	if cadre:GetParent() ~= e.hote then
		ns.Debug("options : « " .. e.fiche.nom .. " » a déjà été repris, rien à rendre (" .. tostring(raison) .. ")")
	else
		-- Comme le jeu à la fermeture de son panneau : l'addon enregistre ce qui a été réglé.
		appelTiers(cadre, "OnCommit")
		cadre:SetParent(e.parent)
		cadre:ClearAllPoints()
		for _, p in ipairs(e.points) do cadre:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
		if e.largeur and e.hauteur then cadre:SetSize(e.largeur, e.hauteur) end
		if e.montre then cadre:Show() else cadre:Hide() end
		ns.Debug("options : « " .. e.fiche.nom .. " » rendu (" .. tostring(raison) .. ")")
	end
	if O.quandRendu then O.quandRendu(raison) end
	return true
end

-- Tant qu'un cadre est emprunté : cinq fois par seconde, on regarde si le jeu a ouvert son
-- panneau ou si quelqu'un a repris le cadre. Ce script n'existe que pendant l'emprunt.
function O.Verifier()
	if not emprunt then return end
	if emprunt.cadre:GetParent() ~= emprunt.hote then
		O.Rendre("repris par un autre")
	elseif O.PanneauOuvert() then
		O.Rendre("options du jeu ouvertes")
	end
end

local function surveiller(_, ecoule)
	attente = attente + (lisible(ecoule, "number") or 0)
	if attente < 0.2 then return end
	attente = 0
	O.Verifier()
end

-- Montre le canvas de cette catégorie dans `hote` (un cadre de la page). Rend true, ou false et
-- la raison en clair. Jamais en combat, jamais quand le panneau du jeu est ouvert.
function O.Emprunter(fiche, hote)
	if not ns.Actif(ID) then return false, "L'affichage des options dans zant est éteint." end
	if InCombatLockdown() then return false, "Pas en combat : les options s'affichent ici seulement hors combat." end
	if O.PanneauOuvert() then return false, "Les options du jeu sont ouvertes : ferme-les d'abord." end
	if type(fiche) ~= "table" or fiche.sorte ~= "canvas" or type(fiche.disposition) ~= "table" then
		return false, "Ce panneau ne peut pas s'afficher ici : ouvre-le dans le jeu."
	end
	local cadre = fiche.disposition:GetFrame()
	if lisible(cadre, "table") == nil then return false, "Ce panneau n'a pas de cadre : ouvre-le dans le jeu." end
	for _, methode in ipairs(METHODES) do
		if type(cadre[methode]) ~= "function" then return false, "Ce panneau n'est pas un cadre ordinaire : ouvre-le dans le jeu." end
	end
	if emprunt and emprunt.cadre == cadre then return true end
	-- IsForbidden : SimpleFrameScriptObjectAPIDocumentation.lua:242 ; IsProtected : SimpleScriptRegionAPIDocumentation.lua:540.
	if type(cadre.IsForbidden) == "function" and cadre:IsForbidden() then return false, "Ce panneau est réservé au jeu : ouvre-le dans le jeu." end
	if type(cadre.IsProtected) == "function" and cadre:IsProtected() then
		return false, "Ce panneau contient des boutons protégés : ouvre-le dans le jeu."
	end
	O.Rendre("autre panneau choisi")
	local etat = photographier(cadre)
	if not etat then return false, "Je ne peux pas mémoriser la place de ce panneau : ouvre-le dans le jeu." end
	etat.cadre, etat.hote, etat.fiche = cadre, hote, fiche
	emprunt = etat

	cadre:SetParent(hote)
	cadre:ClearAllPoints()
	local ancres = type(fiche.disposition.GetAnchorPoints) == "function" and fiche.disposition:GetAnchorPoints() or nil
	local posees = 0
	if type(ancres) == "table" then
		for _, ancre in ipairs(ancres) do
			if type(ancre) == "table" and lisible(ancre.p, "string") and lisible(ancre.x, "number") and lisible(ancre.y, "number") then
				cadre:SetPoint(ancre.p, ancre.x, ancre.y)
				posees = posees + 1
			end
		end
	end
	if posees == 0 then cadre:SetAllPoints(hote) end
	cadre:Show()
	appelTiers(cadre, "OnRefresh")
	attente = 0
	hote:SetScript("OnUpdate", surveiller)
	return true
end

-- Au début d'un combat, on rend tout de suite (PLAYER_REGEN_DISABLED part avant le verrouillage).
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	if emprunt then O.Rendre("début d'un combat") end
end)

ns.Module({
	id = ID,
	titre = "Options des addons dans zant",
	description = "Affiche dans la page « Options des addons » le panneau d'options d'un autre addon, en empruntant son cadre comme le fait le jeu, puis le rend tel quel. Essai en jeu réussi le 22/11/2026. Sans ce module, la page garde sa liste et ses boutons d'ouverture.",
	-- Oui par défaut depuis l'essai réussi. Aucune migration : tant que le joueur n'a pas touché à
	-- l'interrupteur, ZantDB.modules.options est nil et c'est ce défaut qui vaut (ns.ModuleVoulu,
	-- Noyau.lua:109-113) ; un Oui ou un Non choisi d'un clic est enregistré et reste respecté.
	defaut = true,
	activer = function()
		if not O.Disponible() then return false, "le panneau d'options du jeu est introuvable" end
		return true
	end,
	desactiver = function() O.Rendre("module coupé") end,
})

---------------------------------------------------------------------------
-- 4. Raccourcis
---------------------------------------------------------------------------

-- La liste des raccourcis du jeu, dans son ordre. GetNumBindings et GetBinding(i) → action,
-- catégorie, touche 1, touche 2 : Blizzard_SettingsDefinitions_Frame/Keybindings.lua:24-25.
function O.Liaisons()
	local nombre, lire = fonction("GetNumBindings"), fonction("GetBinding")
	local liaisons = {}
	if not (nombre and lire) then return liaisons end
	for i = 1, lisible(nombre(), "number") or 0 do
		local action, categorie, touche1, touche2 = lire(i)
		liaisons[#liaisons + 1] = {
			action = lisible(action, "string"), categorie = lisible(categorie, "string"),
			touches = { lisible(touche1, "string"), lisible(touche1, "string") and lisible(touche2, "string") or nil },
		}
	end
	return liaisons
end

-- Les raccourcis des addons, rangés par groupe, « zant » en premier.
function O.Groupes()
	return R.Regrouper(O.Liaisons(), texteDuJeu)
end

-- Le nom affichable d'une touche (GetBindingText : Blizzard_Keybindings.lua:419).
function O.NomTouche(touche)
	local traduire = fonction("GetBindingText")
	local texte = traduire and lisible(traduire(touche), "string") or nil
	if not texte or texte == "" then return touche end
	return texte
end

function O.TexteTouches(touches)
	return R.TexteTouches(touches, O.NomTouche)
end

-- La touche pressée avec les modificatrices tenues en ce moment (IsAltKeyDown, IsControlKeyDown,
-- IsShiftKeyDown, IsMetaKeyDown : InputDocumentation.lua:88, 97, 236, 167 ; même recette que
-- Blizzard_SharedXML/BindingUtil.lua:116-140). nil pour une modificatrice seule.
function O.Accord(touche)
	local function tenue(nom)
		local test = fonction(nom)
		return test ~= nil and test() == true
	end
	return R.Accord(lisible(touche, "string"), tenue("IsAltKeyDown"), tenue("IsControlKeyDown"), tenue("IsShiftKeyDown"), tenue("IsMetaKeyDown"))
end

-- Ce que cette touche déclenche déjà, si c'est autre chose que `action` : son nom technique et
-- son nom lisible. GetBindingAction : Blizzard_Keybindings.lua:127.
function O.Conflit(accord, action)
	local lire = fonction("GetBindingAction")
	local autre = R.Conflit(lire and lisible(lire(accord), "string") or nil, action)
	if not autre then return nil end
	return autre, R.NomAction(autre, texteDuJeu)
end

local REFUS_LIAISON = "Pas en combat : les raccourcis ne se changent pas pendant un combat."

-- Les outils d'écriture, ou nil s'il en manque un.
local function ecriture()
	local poser, enregistrer, jeuCourant, touchesDe = fonction("SetBinding"), fonction("SaveBindings"), fonction("GetCurrentBindingSet"), fonction("GetBindingKey")
	if not (poser and enregistrer and jeuCourant and touchesDe) then return nil end
	return poser, enregistrer, jeuCourant, touchesDe
end

-- Pose (ou retire, si `action` est nil) une touche, avec le contexte de l'action comme le fait
-- le jeu (Blizzard_Keybindings.lua:164-167 ; C_KeyBindings.GetBindingContextForAction :
-- KeyBindingsDocumentation.lua:49-61).
local function poserTouche(poser, touche, action, contexte)
	if contexte ~= nil then return poser(touche, action, contexte) end
	if action == nil then return poser(touche) end
	return poser(touche, action)
end

local function contexteDe(action)
	local lire = fonction("C_KeyBindings.GetBindingContextForAction")
	if not lire then return nil end
	return lisible(lire(action), "number")
end

-- Donne `accord` comme première touche de `action`, puis enregistre
-- (SaveBindings(GetCurrentBindingSet()) : Blizzard_Keybindings.lua:143-145). Hors combat seulement.
-- Ne vérifie PAS si la touche est déjà prise : c'est à l'appelant de demander avant (O.Conflit).
function O.Lier(action, accord)
	if InCombatLockdown() then return false, REFUS_LIAISON end
	local poser, enregistrer, jeuCourant, touchesDe = ecriture()
	if not poser then return false, "Ce client ne permet pas de changer un raccourci d'ici." end
	if type(action) ~= "string" or type(accord) ~= "string" then return false, "Raccourci ou touche illisible." end
	local contexte = contexteDe(action)
	local touche1, touche2 = touchesDe(action)
	touche1, touche2 = lisible(touche1, "string"), lisible(touche2, "string")
	local refusee = false
	for _, etape in ipairs(R.PlanLier(action, accord, touche1, touche2)) do
		local reussi = poserTouche(poser, etape[1], etape[2], contexte)
		if etape[2] ~= nil and etape[1] == accord and not reussi then
			refusee = true
			break
		end
	end
	if refusee then
		-- On remet les anciennes touches (comme Blizzard_Keybindings.lua:167-171).
		if touche1 then poserTouche(poser, touche1, action, contexte) end
		if touche2 then poserTouche(poser, touche2, action, contexte) end
		return false, "Le jeu a refusé la touche " .. O.NomTouche(accord) .. " : rien n'a changé."
	end
	enregistrer(jeuCourant())
	return true, R.NomAction(action, texteDuJeu) .. " : touche " .. O.NomTouche(accord) .. "."
end

-- Enlève toutes les touches de `action`, puis enregistre. Hors combat seulement.
function O.Delier(action)
	if InCombatLockdown() then return false, REFUS_LIAISON end
	local poser, enregistrer, jeuCourant, touchesDe = ecriture()
	if not poser then return false, "Ce client ne permet pas de changer un raccourci d'ici." end
	if type(action) ~= "string" then return false, "Raccourci illisible." end
	local contexte = contexteDe(action)
	local touche1, touche2 = touchesDe(action)
	local etapes = R.PlanDelier({ lisible(touche1, "string"), lisible(touche1, "string") and lisible(touche2, "string") or nil })
	if #etapes == 0 then return false, "Ce raccourci n'a déjà aucune touche." end
	for _, etape in ipairs(etapes) do poserTouche(poser, etape[1], nil, contexte) end
	enregistrer(jeuCourant())
	return true, R.NomAction(action, texteDuJeu) .. " : plus aucune touche."
end

-- Ouvre le panneau du jeu sur la page des raccourcis, à la section de ce nom
-- (Settings.KEYBINDINGS_CATEGORY_ID : Keybindings.lua:282 ; le nom de section est le titre
-- traduit de la catégorie : Keybindings.lua:165-168, 220-227, 269 ; Blizzard_SettingsList.lua:152-158).
-- La section reste repliée : la déplier écrirait dans un objet du jeu.
function O.OuvrirSection(section)
	if InCombatLockdown() then return false, REFUS_COMBAT end
	local ouvrir = fonction("Settings.OpenToCategory")
	local id = lisible(ns.Resoudre("Settings.KEYBINDINGS_CATEGORY_ID"), "number")
	if not (ouvrir and id) then return false, "La page des raccourcis du jeu est introuvable." end
	O.Rendre("ouverture du panneau du jeu")
	ouvrir(id, section)
	return true, "Raccourcis du jeu ouverts : cherche la section « " .. tostring(section) .. " » et clique-la pour la déplier."
end
