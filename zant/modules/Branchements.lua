-- zant, module Branchements : loge dans la fenêtre zant les fenêtres des addons gardés (D21).
-- Trois niveaux par fiche, du meilleur au repli : « collé » dans la zone de la page, « à côté »
-- de la fenêtre zant, « bouton » (zant se contente d'ouvrir). Si une étape échoue, on descend
-- d'un niveau et on garde la raison. Tout ce qui est changé sur la fenêtre d'un addon (points
-- d'ancrage, échelle, strate, niveau de cadre, écoute de la souris) est mémorisé puis rendu.
-- Une fenêtre collée remplit la zone de sa page (même marge pour toutes, centrée) et se range
-- quand on quitte la page. Une fenêtre « à côté » reste là tant que zant est ouvert, une seule
-- à la fois, avec un bouton « Ranger » posé au-dessus d'elle. Fermer zant rend tout.
-- On ne remplace aucun script : HookScript seulement. On n'appelle jamais SetSize.
-- Un addon qui détruit sa fenêtre et en recrée une sous le même nom (Forever Companion) est suivi
-- par hooksecurefunc sur ses méthodes : l'ancienne est lâchée sans y toucher, la nouvelle relogée.
-- Seules des fenêtres d'addons sont logées, jamais celles du jeu : ouvrir la fiche de personnage
-- depuis zant salissait l'exécution du jeu (erreur relevée par BugGrabber au test de la 0.5.2 :
-- « TextStatusBar.lua:110: attempt to compare a secret number value (execution tainted by 'zant') »).
-- Les fiches et les calculs sont dans BranchementsFiches.lua.
local _, ns = ...

local F = ns.BranchementsFiches
local B = {}
ns.Branchements = B

local ID = "branchements"
local DEFAUTS = { niveaux = {}, onglets = {} }
-- Fiches et pages retirées après la 0.5.2 (fenêtres du jeu) : leurs restes sont effacés des réglages.
local RETIREES = { "personnage", "cartemonde" }
-- Scripts surveillés sur chaque fenêtre logée (la fiche peut en ajouter).
local SCRIPTS = { "OnShow", "OnHide", "OnDragStop" }

local loges = {}    -- [id] = { fiche, cadre, mode, zone, origine } : fenêtres que zant tient en ce moment
local dus = setmetatable({}, { __mode = "k" })      -- [cadre] = origine pas encore rendue (attente de fin de combat)
local crochets = setmetatable({}, { __mode = "k" }) -- [cadre] = true : nos HookScript sont posés (une seule fois)
local suivis = setmetatable({}, { __mode = "k" })   -- [objet d'un addon] = true : ses méthodes de reconstruction sont suivies
local essais = {}   -- [id] = { niveau, raison } : résultat du dernier essai
local ecouteurs = {}
local boutonRenvoi  -- bouton « Ranger <addon> » au-dessus de la fenêtre mise à côté (à nous, enfant de zant)
local ecran         -- cadre à nous, sous une fenêtre à côté dont le fond n'écoute plus la souris

-- Les pages s'abonnent pour se redessiner quand l'état change (fenêtre fermée par sa croix...).
function B.Ecouter(fonction) ecouteurs[#ecouteurs + 1] = fonction end

local function prevenir()
	for _, fonction in ipairs(ecouteurs) do fonction() end
end

-- Réglages : lus à la demande (les pages existent même module désactivé), jamais au chargement.
-- Au premier appel : ce que la 0.5.2 a pu enregistrer et qui ne sert plus est effacé (la liste des
-- fenêtres « coupées », le niveau et l'onglet des pages retirées). Le reste n'est pas touché.
local nettoye = false
function B.Reglages()
	local reglages = ns.Reglages(ID, DEFAUTS)
	if not nettoye then
		nettoye = true
		reglages.coupees = nil
		for _, id in ipairs(RETIREES) do
			reglages.niveaux[id], reglages.onglets[id] = nil, nil
		end
	end
	return reglages
end

function B.NiveauVoulu(id)
	local choisi = B.Reglages().niveaux[id]
	if F.EstNiveau(choisi) then return choisi end
	return F.parId[id].niveau
end

function B.ReglerNiveau(id, niveau)
	if F.EstNiveau(niveau) then B.Reglages().niveaux[id] = niveau end
end

local function charge(fiche)
	return C_AddOns.IsAddOnLoaded(fiche.dossier) == true
end

---------------------------------------------------------------------------
-- Appels vers les autres addons : existence vérifiée, pcall, message en mode debug
---------------------------------------------------------------------------
-- Le cadre de l'addon, ou nil (pas encore créé, renommé, addon absent).
function B.Cadre(id)
	local cadre = ns.Resoudre(F.parId[id].cadre)
	if type(cadre) == "table" and type(cadre.IsShown) == "function" and type(cadre.GetPoint) == "function" then
		return cadre
	end
	return nil
end

-- La fonction de bascule de l'addon, prête à appeler ; sinon nil et la raison.
local function ouverture(fiche)
	local nom
	if fiche.methode then
		nom = fiche.objet .. ":" .. fiche.methode
		local objet = ns.Resoudre(fiche.objet)
		if type(objet) == "table" and type(objet[fiche.methode]) == "function" then
			return function() objet[fiche.methode](objet) end
		end
	else
		nom = fiche.fonction
		local fonction = ns.Resoudre(fiche.fonction)
		if type(fonction) == "function" then
			return function() fonction(fiche.argument) end
		end
	end
	if charge(fiche) then return nil, "fonction d'ouverture introuvable (" .. nom .. ")" end
	return nil, "addon non chargé"
end

-- Ces fonctions ouvrent OU ferment : qui veut un résultat précis teste l'état du cadre avant.
local function basculer(fiche)
	local appel, raison = ouverture(fiche)
	if not appel then return false, raison end
	local ok, erreur = pcall(appel)
	if not ok then
		ns.Debug("branchements : erreur dans " .. fiche.titre .. " à l'ouverture : " .. tostring(erreur))
		return false, "erreur dans " .. fiche.titre .. " à l'ouverture"
	end
	return true
end

function B.EstOuvert(id)
	local cadre = B.Cadre(id)
	return cadre ~= nil and cadre:IsShown() == true
end

-- Niveau « bouton » : la bascule de l'addon, telle quelle.
function B.Basculer(id) return basculer(F.parId[id]) end

-- Ouvre la fenêtre si elle ne l'est pas déjà, et vérifie qu'elle est bien là.
function B.Ouvrir(id)
	if B.EstOuvert(id) then return true end
	local ok, raison = basculer(F.parId[id])
	if not ok then return false, raison end
	local cadre = B.Cadre(id)
	if not cadre then return false, "fenêtre introuvable (" .. F.parId[id].cadre .. ")" end
	if not cadre:IsShown() then return false, "la fenêtre ne s'est pas ouverte" end
	return true
end

---------------------------------------------------------------------------
-- Mémoriser, poser, rendre
---------------------------------------------------------------------------
local function secrete(...)
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end

-- Aucun de ces cadres n'est protégé (sonde, Q13). Si l'un le devenait, on attend la fin du combat.
local function agir(cadre, action)
	if cadre:IsProtected() then return ns.QuandPermis(action) end
	action()
	return true
end

-- L'état du cadre avant qu'on y touche ; nil si une valeur est illisible.
local function memoriser(cadre, fiche)
	local origine = { points = {}, echelle = cadre:GetScale(), strate = cadre:GetFrameStrata(), niveau = cadre:GetFrameLevel() }
	if secrete(origine.echelle, origine.strate, origine.niveau) then return nil end
	if fiche.sourisMuette then
		local souris = cadre:IsMouseEnabled()
		-- Réponse illisible ou inattendue : on ne touchera pas à la souris de ce cadre.
		if not secrete(souris) and type(souris) == "boolean" then origine.souris = souris end
	end
	-- Les enfants à faire taire : seulement ceux qui existent, savent le faire et écoutent aujourd'hui.
	for _, cle in ipairs(fiche.enfantsMuets or {}) do
		local enfant = cadre[cle]
		if type(enfant) == "table" and type(enfant.IsMouseEnabled) == "function" and type(enfant.EnableMouse) == "function" then
			local souris = enfant:IsMouseEnabled()
			if not secrete(souris) and souris == true then
				origine.enfants = origine.enfants or {}
				origine.enfants[#origine.enfants + 1] = enfant
			end
		end
	end
	for i = 1, cadre:GetNumPoints() do
		local point, relatif, pointRelatif, x, y = cadre:GetPoint(i)
		if secrete(point, relatif, pointRelatif, x, y) then return nil end
		origine.points[i] = { point, relatif, pointRelatif, x, y }
	end
	return origine
end

local function rendre(cadre, origine)
	if cadre:GetScale() ~= origine.echelle then cadre:SetScale(origine.echelle) end
	if cadre:GetFrameStrata() ~= origine.strate then cadre:SetFrameStrata(origine.strate) end
	if cadre:GetFrameLevel() ~= origine.niveau then cadre:SetFrameLevel(origine.niveau) end
	if origine.souris ~= nil then cadre:EnableMouse(origine.souris) end
	for _, enfant in ipairs(origine.enfants or {}) do enfant:EnableMouse(true) end
	cadre:ClearAllPoints()
	for _, p in ipairs(origine.points) do cadre:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
end

-- L'id de la fenêtre mise à côté de zant en ce moment (une seule), ou nil.
function B.ACote()
	for id, loge in pairs(loges) do
		if loge.mode == "cote" then return id end
	end
	return nil
end

-- Le bouton « Ranger » et l'écran suivent la fenêtre mise à côté. Ce sont nos cadres, enfants de
-- la fenêtre zant (cachés avec elle) ; ils s'ancrent à la fenêtre de l'addon sans rien y changer.
local function suivreACote()
	local id = B.ACote()
	local loge = id and loges[id]
	local hote = ns.Fenetre()
	local visible = loge ~= nil and hote ~= nil and loge.cadre:IsShown() == true
	if visible and not boutonRenvoi then
		boutonRenvoi = CreateFrame("Button", nil, hote, "UIPanelButtonTemplate")
		boutonRenvoi:SetSize(190, 22)
		boutonRenvoi:SetScript("OnClick", function()
			local aCote = B.ACote()
			if aCote then
				B.Ranger(aCote)
				prevenir()
			end
		end)
		B.boutonRenvoi = boutonRenvoi -- pour les essais à blanc
	end
	if boutonRenvoi then
		if visible then
			boutonRenvoi:SetText("Ranger " .. loge.fiche.titre)
			boutonRenvoi:ClearAllPoints()
			boutonRenvoi:SetPoint("TOPLEFT", hote, "TOPRIGHT", 2, -2)
			boutonRenvoi:Show()
		else
			boutonRenvoi:Hide()
		end
	end
	-- Fond muet (voir la fiche) : sans écran, un clic sur le fond traverserait jusqu'au monde.
	local muet = visible and loge.origine.souris == true
	if muet and not ecran then
		ecran = CreateFrame("Frame", nil, hote)
		ecran:EnableMouse(true)
	end
	if ecran then
		if muet then
			local strate, niveau = loge.cadre:GetFrameStrata(), loge.cadre:GetFrameLevel()
			ecran:ClearAllPoints()
			ecran:SetAllPoints(loge.cadre)
			if not secrete(strate, niveau) and type(strate) == "string" and type(niveau) == "number" then
				ecran:SetFrameStrata(strate)
				ecran:SetFrameLevel(math.max(0, niveau - 1))
			end
			ecran:Show()
		else
			ecran:Hide()
		end
	end
end

-- Taille de la zone, dans l'unité du parent du cadre à loger.
local function tailleZone(zone, cadre)
	local largeur, hauteur = zone:GetWidth(), zone:GetHeight()
	if not (largeur and hauteur and largeur > 0 and hauteur > 0) then
		largeur, hauteur = F.ZoneTheorique(ns.FENETRE)
	end
	local parent = cadre:GetParent()
	local echelleZone, echelleParent = zone:GetEffectiveScale(), parent and parent:GetEffectiveScale()
	if echelleZone and echelleParent and echelleZone > 0 and echelleParent > 0 then
		largeur, hauteur = largeur * echelleZone / echelleParent, hauteur * echelleZone / echelleParent
	end
	return largeur, hauteur
end

-- Ce qui dépasse du cadre à droite : la largeur de l'enfant nommé par la fiche si elle se lit, sinon
-- le nombre de la fiche.
local function margeDroite(cadre, fiche)
	local enfant = fiche.margeDroiteDe and cadre[fiche.margeDroiteDe]
	if type(enfant) == "table" and type(enfant.GetWidth) == "function" then
		local largeur = enfant:GetWidth()
		if not secrete(largeur) and type(largeur) == "number" and largeur > 0 then return largeur end
	end
	return fiche.margeDroite
end

-- Lecture seule : où et à quelle échelle poser le cadre. nil et une raison s'il ne tient pas.
local function calculer(loge)
	local cadre, fiche = loge.cadre, loge.fiche
	if loge.mode ~= "colle" then
		-- À côté : à son échelle d'origine, sous le bouton « Ranger ». Le décalage est donné à
		-- SetPoint dans les unités du cadre : on convertit depuis celles de la fenêtre zant.
		local hote, parent = ns.Fenetre(), cadre:GetParent()
		local echelleHote, echelleParent = hote:GetEffectiveScale(), parent and parent:GetEffectiveScale()
		if secrete(echelleHote, echelleParent) then return nil, "échelle illisible pour l'instant" end
		local echelleCadre = echelleParent and echelleParent * loge.origine.echelle
		return { echelle = loge.origine.echelle, x = 0, y = -F.Convertir(F.HAUTEUR_RENVOI, echelleHote, echelleCadre) }
	end
	local largeur, hauteur = cadre:GetWidth(), cadre:GetHeight()
	if secrete(largeur, hauteur) then return nil, "taille illisible pour l'instant" end
	if not (largeur and hauteur and largeur > 0 and hauteur > 0) then largeur, hauteur = fiche.largeur, fiche.hauteur end
	local largeurZone, hauteurZone = tailleZone(loge.zone, cadre)
	if secrete(largeurZone, hauteurZone) then return nil, "taille de la page illisible pour l'instant" end
	return F.Placer(
		{ largeur = largeur, hauteur = hauteur, echelle = loge.origine.echelle, margeDroite = margeDroite(cadre, fiche), margeBas = fiche.margeBas },
		{ largeur = largeurZone, hauteur = hauteurZone })
end

local function appliquer(loge, place)
	local cadre, hote = loge.cadre, ns.Fenetre()
	if cadre:GetScale() ~= place.echelle then cadre:SetScale(place.echelle) end
	-- Le fond n'écoute plus la souris tant que la fenêtre est logée (voir la fiche).
	if loge.origine.souris == true and cadre:IsMouseEnabled() then cadre:EnableMouse(false) end
	-- Ni glisser ni redimensionner tant qu'elle est logée (voir la fiche, `enfantsMuets`).
	for _, enfant in ipairs(loge.origine.enfants or {}) do
		if enfant:IsMouseEnabled() then enfant:EnableMouse(false) end
	end
	cadre:ClearAllPoints()
	if loge.mode == "colle" then
		-- Au-dessus de la fenêtre zant, sinon elle serait cachée derrière.
		local strate = F.StrateAuDessus(cadre:GetFrameStrata(), hote:GetFrameStrata())
		if strate then cadre:SetFrameStrata(strate) end
		cadre:SetPoint("TOPLEFT", loge.zone, "TOPLEFT", place.x, place.y)
	else
		cadre:SetPoint("TOPLEFT", hote, "TOPRIGHT", place.x, place.y)
	end
	suivreACote()
end

-- Repose une fenêtre logée (elle s'est replacée seule, ou a été glissée).
function B.Recoller(id)
	local loge = loges[id]
	if not loge or not loge.cadre:IsShown() then return end
	local place = calculer(loge)
	-- Elle ne tient plus (taille changée) : on refait tout le parcours des niveaux.
	if not place then return B.Montrer(id, loge.zone) end
	agir(loge.cadre, function()
		if loges[id] == loge then appliquer(loge, place) end
	end)
end

-- Recollage à l'image suivante : certains addons se replacent pendant leur OnShow.
local function prevoir(id, loge)
	if loge.prevu then return end
	loge.prevu = true
	C_Timer.After(0, function()
		loge.prevu = nil
		if loges[id] ~= loge or not ns.Actif(ID) then return end
		B.Recoller(id)
		prevenir()
	end)
end

local function surScript(id, cadre, script)
	if not ns.Actif(ID) then return end
	local loge = loges[id]
	-- Pas logée par zant en ce moment (ouverte par son propre bouton, zant fermé...) : on n'y touche pas.
	if not loge or loge.cadre ~= cadre then return end
	if script == "OnHide" then
		suivreACote()
		prevenir() -- fermée par sa croix : la page propose « Rouvrir »
	else
		prevoir(id, loge)
	end
end

local function accrocher(cadre, fiche)
	if crochets[cadre] then return end
	crochets[cadre] = true
	local function poser(script)
		cadre:HookScript(script, function() surScript(fiche.id, cadre, script) end)
	end
	for _, script in ipairs(SCRIPTS) do poser(script) end
	for _, script in ipairs(fiche.scripts or {}) do poser(script) end
end

-- Fermer la fenêtre zant (croix, Échap, /zant) rend tout, y compris la fenêtre mise à côté, même
-- si la page affichée n'est pas une des nôtres. C'est notre cadre : HookScript, une seule fois.
local function accrocherHote()
	local hote = ns.Fenetre()
	if not hote or crochets[hote] then return end
	crochets[hote] = true
	hote:HookScript("OnHide", function()
		B.RangerTout()
		prevenir()
	end)
end

-- Vrai si l'addon a remplacé sa fenêtre : le nom donne aujourd'hui un autre objet que celui qu'on
-- tient (Forever Companion détruit la sienne et en recrée une sous le même nom). C'est l'objet
-- qui compte, pas le nom.
local function remplace(id, loge)
	local actuel = B.Cadre(id)
	return actuel ~= nil and actuel ~= loge.cadre
end

local loger

-- Après une méthode qui peut reconstruire la fenêtre (fiche.reconstruit) : si on tenait l'ancienne,
-- on la lâche sans y toucher et on loge la nouvelle au même niveau, dans la même zone.
local function surReconstruction(id)
	if not ns.Actif(ID) then return end
	local loge = loges[id]
	if not loge or not remplace(id, loge) then return end
	local nouveau, hote = B.Cadre(id), ns.Fenetre()
	B.Ranger(id) -- l'ancienne est abandonnée (voir B.Ranger)
	if nouveau:IsShown() and hote and hote:IsShown() then
		if loger(loge.fiche, loge.mode, loge.zone) then
			prevoir(id, loges[id])
		else
			B.Montrer(id, loge.zone)
		end
	end
	prevenir()
end

-- Suit les méthodes de reconstruction d'une fiche : hooksecurefunc, une seule fois par objet,
-- existence vérifiée. Notre propre appel à la bascule passe aussi par là : rien n'est logé à ce
-- moment, donc rien ne se passe.
local function suivreReconstruction(fiche)
	if not fiche.reconstruit then return end
	local objet = ns.Resoudre(fiche.objet)
	if type(objet) ~= "table" or suivis[objet] then return end
	suivis[objet] = true
	for _, methode in ipairs(fiche.reconstruit) do
		if type(objet[methode]) == "function" then
			hooksecurefunc(objet, methode, function() surReconstruction(fiche.id) end)
		else
			ns.Debug("branchements : " .. fiche.titre .. ", méthode introuvable (" .. fiche.objet .. ":" .. methode .. ")")
		end
	end
end

-- Niveaux « collé » et « à côté ». Renvoie true, ou false, la raison et le niveau à essayer ensuite.
function loger(fiche, mode, zone)
	local id = fiche.id
	suivreReconstruction(fiche)
	-- Sans fenêtre ouverte et trouvée, « à côté » échouerait pareil (et rappeler la bascule la
	-- refermerait) : on passe directement au bouton.
	local ouvert, raison = B.Ouvrir(id)
	if not ouvert then return false, raison, "bouton" end
	local cadre = B.Cadre(id)
	-- Mémorisé APRÈS l'ouverture : c'est l'état que l'addon vient de donner à sa fenêtre.
	local origine = dus[cadre] or memoriser(cadre, fiche)
	if not origine then return false, "position illisible pour l'instant", "bouton" end
	local loge = { fiche = fiche, cadre = cadre, mode = mode, zone = zone, origine = origine }
	local place, pourquoi = calculer(loge)
	if not place then return false, pourquoi, mode == "colle" and "cote" or "bouton" end
	-- Une seule fenêtre à côté : la précédente est rangée.
	if mode == "cote" then
		local autre = B.ACote()
		if autre then B.Ranger(autre) end
	end
	dus[cadre] = nil
	loges[id] = loge
	accrocher(cadre, fiche)
	accrocherHote()
	agir(cadre, function()
		if loges[id] == loge then appliquer(loge, place) end
	end)
	return true
end

-- Cache la fenêtre de l'addon et lui rend points, échelle, strate et niveau.
function B.Ranger(id)
	local loge = loges[id]
	if not loge then return end
	loges[id] = nil
	local cadre, origine = loge.cadre, loge.origine
	-- Fenêtre remplacée par son addon : l'ancienne est morte (cachée, sans parent, plus jamais
	-- montrée). On ne garde ni référence ni état d'origine, et on n'y touche pas.
	if remplace(id, loge) then
		dus[cadre] = nil
		suivreACote()
		return
	end
	dus[cadre] = origine
	agir(cadre, function()
		if dus[cadre] ~= origine then return end -- reprise entre-temps par un nouveau logement
		dus[cadre] = nil
		if cadre:IsShown() then cadre:Hide() end
		rendre(cadre, origine)
	end)
	suivreACote()
end

-- La page de cette fiche n'est plus affichée (autre onglet, autre page) : une fenêtre collée est
-- rangée ; une fenêtre à côté reste, sauf si elle a été fermée entre-temps.
function B.Quitter(id)
	local loge = loges[id]
	if not loge then return end
	if loge.mode == "colle" or not loge.cadre:IsShown() then B.Ranger(id) end
end

function B.RangerTout()
	local ids = {}
	for id in pairs(loges) do ids[#ids + 1] = id end
	for _, id in ipairs(ids) do B.Ranger(id) end
end

-- "colle" ou "cote" si zant tient cette fenêtre en ce moment, nil sinon.
function B.Loge(id) return loges[id] and loges[id].mode end

-- Loge la fenêtre d'un addon pour la page qui donne `zone`. Part du niveau voulu et descend
-- tant que ça échoue. Renvoie le niveau qui tient ("aucun" si même le bouton ne tient pas)
-- et la dernière raison d'échec.
function B.Montrer(id, zone)
	local fiche = F.parId[id]
	B.Ranger(id)
	local niveau, echec = B.NiveauVoulu(id), nil
	if not ns.Actif(ID) then niveau, echec = "bouton", "module désactivé" end
	while niveau ~= "aucun" do
		local ok, raison, suivant
		if niveau == "bouton" then
			ok, raison = ouverture(fiche)
			suivant = "aucun"
		else
			ok, raison, suivant = loger(fiche, niveau, zone)
		end
		if ok then break end
		ns.Debug("branchements : " .. fiche.titre .. ", niveau « " .. niveau .. " » : " .. tostring(raison))
		niveau, echec = suivant, raison
	end
	essais[id] = { niveau = niveau, raison = echec }
	if loges[id] then prevoir(id, loges[id]) end
	return niveau, echec
end

-- Déconnexion ou /reload, fenêtre zant encore ouverte : chaque fenêtre logée est rendue avant que
-- le jeu n'enregistre les positions. Plusieurs de ces addons se déplacent par StartMoving sans
-- noter eux-mêmes leur place (KeepOrToss/Window.lua:119-122, GearQuestForever/Log.lua:16854-16861,
-- ForeverDungeonJournal/Core/Journal.lua:15356-15361, ForeverCompanion/Bislist.lua:638-639) : c'est
-- le jeu qui la garde, et il garderait la place collée. On ne lit rien de l'état du joueur ici
-- (leçon du 23/11/2026, docs/journal.md) : seulement nos propres notes, et des ancres à reposer.
-- PLAYER_LOGOUT : SystemDocumentation.lua:159.
ns.Ecouter("PLAYER_LOGOUT", function() B.RangerTout() end)

---------------------------------------------------------------------------
-- État, pour la page Santé et /zant fenetres
---------------------------------------------------------------------------
-- [id] = { titre, charge, voulu, niveau (celui qui tient), raison (dernier échec), essaye }
-- Tant qu'une fiche n'a pas été essayée, `niveau` est ce qu'on peut dire sans rien ouvrir.
function ns.BranchementsEtat()
	local etat = {}
	for _, fiche in ipairs(F.fiches) do
		local id = fiche.id
		local essai = essais[id]
		local ligne = {
			titre = fiche.titre, voulu = B.NiveauVoulu(id), essaye = essai ~= nil,
			charge = charge(fiche),
		}
		if essai then
			ligne.niveau, ligne.raison = essai.niveau, essai.raison
		else
			local appel, raison = ouverture(fiche)
			if not appel then
				ligne.niveau, ligne.raison = "aucun", raison
			elseif not ns.Actif(ID) then
				ligne.niveau, ligne.raison = "bouton", "module désactivé"
			else
				ligne.niveau = ligne.voulu
			end
		end
		etat[id] = ligne
	end
	return etat
end

ns.Commande("fenetres", function()
	local etat = ns.BranchementsEtat()
	for _, fiche in ipairs(F.fiches) do
		local ligne = etat[fiche.id]
		local texte = ligne.titre .. " : " .. F.LIBELLES[ligne.niveau]
		if ligne.raison then texte = texte .. " — " .. ligne.raison end
		if not ligne.essaye and ligne.niveau ~= "aucun" then texte = texte .. " (pas encore essayé)" end
		ns.Dire(texte)
		-- Mode debug : de quoi régler `margeDroite` et `margeBas` d'une fiche (fenêtre logée seulement).
		local loge = loges[fiche.id]
		if loge and type(loge.cadre.GetBoundsRect) == "function" then
			local largeur, hauteur = loge.cadre:GetWidth(), loge.cadre:GetHeight()
			local _, _, largeurTout, hauteurTout = loge.cadre:GetBoundsRect()
			if not secrete(largeur, hauteur, largeurTout, hauteurTout) then
				ns.Debug(("  %s : cadre %s x %s, avec ses enfants %s x %s, échelle %s"):format(
					fiche.titre, tostring(largeur), tostring(hauteur), tostring(largeurTout), tostring(hauteurTout), tostring(loge.cadre:GetScale())))
			end
		end
	end
end, "/zant fenetres : pour chaque fenêtre d'addon logée dans zant, le niveau qui tient et la dernière raison d'échec")

ns.Module({
	id = ID,
	titre = "Fenêtres des autres addons",
	description = "Loge dans la fenêtre zant celles de DungeonJournal, AtlasLoot, Attune, GearQuest, Forever Companion, Forever Goal Tracker, Keep or Toss et LFG Forever (pages « Donjons et raids », « Équipement », « Quêtes et objectifs », « Tri des objets », « Recherche de groupe »). Si une fenêtre ne tient pas, elle passe à côté de zant, ou reste un simple bouton. Une fenêtre collée remplit la page (même marge pour toutes) et se range quand on quitte la page. Une fenêtre mise à côté reste visible tant que zant est ouvert, une seule à la fois, avec un bouton « Ranger ». À la fermeture de zant, chaque fenêtre est cachée et retrouve sa place, son échelle et son plan d'origine. Seules des fenêtres d'addons sont logées, jamais celles du jeu. État : /zant fenetres. Collage et LFG Forever testés en jeu ; échelle uniforme, fenêtre à côté persistante, fenêtres de Forever Companion et de Keep or Toss jamais testées en jeu.",
	defaut = false,
	-- Les pages sont prévenues à l'image suivante : le noyau ne change l'état du module
	-- qu'après le retour de ces fonctions.
	activer = function()
		B.Reglages()
		essais = {}
		C_Timer.After(0, prevenir)
		return true
	end,
	desactiver = function()
		B.RangerTout()
		essais = {}
		C_Timer.After(0, prevenir)
	end,
})
