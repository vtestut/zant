-- zant, module Vente et réparation : à l'ouverture d'un marchand, répare (avec l'or du
-- personnage, jamais la banque de guilde), puis vend les objets gris et ceux de la liste
-- « vendre », sauf ceux de la liste « garder ». Au plus 12 objets par visite : tous restent
-- rachetables. Ne détruit jamais rien. Remplace Scrap. Les règles sont dans VenteRegles.lua.
--
-- Chaque visite tient un journal : ce que le module a vu dans les sacs, objet par objet, ce
-- qu'il a décidé et pourquoi, ce que le jeu en a fait. `/zant vente journal` l'affiche ; avec
-- `/zant debug` actif il est aussi écrit dans ZantDB.vente.journal, pour être relu hors du jeu.
local _, ns = ...

local DEFAUTS = { reparer = true, gris = true, garder = {}, vendre = {} }
-- Une vente par tic : pas de rafale vers le serveur, et l'arrêt est immédiat si le marchand se ferme.
local INTERVALLE = 0.1
-- Après la dernière vente, le temps que le serveur réponde, on regarde si les objets sont partis.
local DELAI_CONTROLE = 0.5
local JOURNAL_MAX = 150 -- lignes par visite

local reglages
-- La visite en cours, de MERCHANT_SHOW à MERCHANT_CLOSED. nil hors d'un marchand.
-- C'est aussi le jeton qui arrête la file : un tic dont la visite n'est plus la courante ne fait rien.
local visite
local dernierJournal -- le journal de la dernière visite de cette session de jeu

local function lireReglages()
	reglages = ns.Reglages("vente", DEFAUTS)
	return reglages
end

---------------------------------------------------------------------------
-- Journal de la visite
---------------------------------------------------------------------------
local function noter(v, texte)
	local lignes = v.journal.lignes
	if #lignes < JOURNAL_MAX then
		lignes[#lignes + 1] = texte
	elseif #lignes == JOURNAL_MAX then
		lignes[#lignes + 1] = "(journal plein : la suite n'est pas notée)"
	end
end

local function nouvelleVisite()
	local v = {
		vendus = 0, gain = 0, reparation = 0, restants = 0, refuses = 0,
		file = {}, tentes = {},
		journal = { date = date("%d/%m/%Y %H:%M:%S"), lignes = {} },
	}
	dernierJournal = v.journal
	-- La table est partagée : ce qui est noté ensuite arrive aussi dans ZantDB.
	if ZantDB.debug then reglages.journal = v.journal end
	return v
end

local function ouiNon(valeur) return valeur and "oui" or "non" end

local function nomObjet(itemID, lien)
	if lien and lien:find("|H", 1, true) then return lien end
	local _, lienConnu = C_Item.GetItemInfo(itemID)
	return lienConnu or ("objet n° " .. tostring(itemID))
end

---------------------------------------------------------------------------
-- Fin de visite : contrôle des ventes, résumé
---------------------------------------------------------------------------

-- Une vente demandée n'est comptée que si l'objet a quitté son emplacement (ou y est verrouillé :
-- la vente est en route). S'il y est toujours, libre, le jeu ou le marchand l'a refusée.
local function controler(v)
	if v.controle then return end
	v.controle = true
	for _, tente in ipairs(v.tentes) do
		local info = C_Container.GetContainerItemInfo(tente.sac, tente.emplacement)
		if info and info.itemID == tente.itemID and not info.isLocked then
			v.refuses = v.refuses + 1
			noter(v, "  toujours dans le sac après la vente (refusée) : " .. tente.nom)
		else
			v.vendus = v.vendus + 1
			v.gain = v.gain + tente.prix * tente.nombre
			noter(v, "  vendu : " .. tente.nom)
		end
	end
end

local function resumer(v)
	if v.resume then return end
	v.resume = true
	controler(v)
	local morceaux = {}
	if v.vendus > 0 then
		morceaux[#morceaux + 1] = v.vendus .. (v.vendus > 1 and " objets vendus" or " objet vendu") ..
			" pour " .. GetMoneyString(v.gain)
	end
	if v.reparation > 0 then morceaux[#morceaux + 1] = "réparation : " .. GetMoneyString(v.reparation) end
	if v.restants > 0 then
		morceaux[#morceaux + 1] = v.restants .. " encore à vendre (rouvrir le marchand : 12 par visite, pour que tout reste rachetable)"
	end
	if v.refuses > 0 then
		morceaux[#morceaux + 1] = v.refuses .. (v.refuses > 1 and " objets sont restés" or " objet est resté") ..
			" dans les sacs malgré la vente demandée (détail : /zant vente journal)"
	end
	if #morceaux > 0 then
		local texte = table.concat(morceaux, " ; ") .. "."
		noter(v, "résumé : " .. texte)
		ns.Dire(texte)
	else
		noter(v, "résumé : rien à vendre, rien à réparer (aucun message dans le chat).")
		ns.Debug("vente : rien à vendre, rien à réparer (détail : /zant vente journal)")
	end
end

---------------------------------------------------------------------------
-- Réparation
---------------------------------------------------------------------------
local function reparer(v)
	if not reglages.reparer then
		noter(v, "réparation : coupée dans les réglages")
		return
	end
	if not CanMerchantRepair() then
		noter(v, "réparation : ce marchand ne répare pas")
		return
	end
	local cout, possible = GetRepairAllCost()
	if not possible or not cout or cout <= 0 then
		noter(v, "réparation : rien à réparer")
		return
	end
	if GetMoney() < cout then
		noter(v, "réparation : pas assez d'or")
		ns.Dire("réparation non faite : il faut " .. GetMoneyString(cout) .. ".")
		return
	end
	RepairAllItems() -- sans argument : l'or du personnage, pas la banque de guilde
	v.reparation = cout
	noter(v, "réparation : demandée")
end

---------------------------------------------------------------------------
-- Lecture des sacs
---------------------------------------------------------------------------

-- Tous les objets des sacs, dans l'ordre, sous la forme attendue par les règles.
-- `quality` peut manquer (ContainerDocumentation.lua:773, Nilable) : on demande alors la qualité
-- par l'itemID (C_Item.GetItemQualityByID, ItemDocumentation.lua:906) ; toujours inconnue,
-- l'objet n'est pas vendu comme gris et le journal le dit.
local function lireSacs()
	local objets = {}
	for sac = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for emplacement = 1, C_Container.GetContainerNumSlots(sac) do
			local info = C_Container.GetContainerItemInfo(sac, emplacement)
			if info then
				local qualite = info.quality
				if qualite == nil and info.itemID then qualite = C_Item.GetItemQualityByID(info.itemID) end
				objets[#objets + 1] = {
					sac = sac, emplacement = emplacement, lien = info.hyperlink,
					itemID = info.itemID, nombre = info.stackCount or 1,
					gris = qualite == Enum.ItemQuality.Poor,
					qualiteInconnue = qualite == nil,
					sansValeur = info.hasNoValue,
					verrouille = info.isLocked,
				}
			end
		end
	end
	return objets
end

-- Note dans le journal ce qui a été vu et décidé, objet par objet. Les objets ordinaires (ni
-- gris, ni dans une liste) sont seulement comptés, sauf en mode debug où ils sont notés aussi.
local function decrire(v, objets)
	local aVendre, ordinaires = 0, 0
	for _, objet in ipairs(objets) do
		local decision, raison, ordinaire = ns.VenteRaison(objet, reglages)
		if ordinaire then ordinaires = ordinaires + 1 end
		if not ordinaire or ZantDB.debug then
			local sort
			if decision == "vendre" then
				aVendre = aVendre + 1
				sort = aVendre <= ns.VENTE_PLAFOND and "à vendre" or "à vendre à la prochaine visite"
			elseif decision == "garder" then
				sort = "gardé"
			else
				sort = "laissé"
			end
			noter(v, ("  sac %d, place %d : %s x%d — %s (%s)"):format(
				objet.sac, objet.emplacement, nomObjet(objet.itemID, objet.lien), objet.nombre, sort, raison))
		end
	end
	noter(v, ("sacs : %d objets vus, dont %d à vendre maintenant, %d à la prochaine visite, %d ordinaires laissés"):format(
		#objets, #v.file, v.restants, ordinaires))
end

---------------------------------------------------------------------------
-- Vente
---------------------------------------------------------------------------
local function vendreSuivant(v)
	-- Marchand fermé, module coupé ou nouvelle visite : on s'arrête là. C'est vital :
	-- hors d'un marchand, UseContainerItem utiliserait l'objet au lieu de le vendre.
	if visite ~= v or not ns.Actif("vente") then return end
	-- Ceinture et bretelles : si la fenêtre du marchand n'est plus affichée, on ne vend plus rien,
	-- même si MERCHANT_CLOSED n'est pas (encore) arrivé.
	if not (MerchantFrame and MerchantFrame:IsShown()) then
		noter(v, "arrêt : la fenêtre du marchand n'est pas affichée")
		resumer(v)
		return
	end
	-- Le combat a commencé pendant la file : on ne demande plus rien au jeu.
	if InCombatLockdown() then
		noter(v, "arrêt : combat commencé, " .. #v.file .. " vente(s) non demandée(s)")
		v.file = {}
		resumer(v)
		return
	end
	local objet = table.remove(v.file, 1)
	if not objet then
		-- Plus rien à vendre. S'il y a eu des ventes, on laisse au serveur le temps de répondre
		-- avant de compter (resumer ne fait rien si la fermeture du marchand l'a déjà appelé).
		if #v.tentes > 0 then
			C_Timer.After(DELAI_CONTROLE, function() resumer(v) end)
		else
			resumer(v)
		end
		return
	end
	-- Les sacs ont pu changer depuis la lecture : on revérifie l'emplacement juste avant de vendre.
	local info = C_Container.GetContainerItemInfo(objet.sac, objet.emplacement)
	local nom = nomObjet(objet.itemID, objet.lien)
	if info and info.itemID == objet.itemID and not info.isLocked and not info.hasNoValue then
		local prix = select(11, C_Item.GetItemInfo(info.hyperlink))
		C_Container.UseContainerItem(objet.sac, objet.emplacement)
		v.tentes[#v.tentes + 1] = {
			sac = objet.sac, emplacement = objet.emplacement, itemID = objet.itemID,
			nombre = info.stackCount or 1, prix = prix or 0, nom = nom,
		}
		noter(v, "  vente demandée : " .. nom)
	else
		noter(v, "  sauté, l'emplacement a changé depuis la lecture des sacs : " .. nom)
	end
	C_Timer.After(INTERVALLE, function() vendreSuivant(v) end)
end

ns.Ecouter("MERCHANT_SHOW", function()
	if not ns.Actif("vente") then return end
	-- Une seule série par visite, même si l'événement arrive deux fois.
	if visite then
		noter(visite, "MERCHANT_SHOW reçu une deuxième fois : ignoré")
		return
	end
	local v = nouvelleVisite()
	if InCombatLockdown() then
		noter(v, "marchand ouvert en combat : rien n'est fait")
		ns.Debug("vente : marchand ouvert en combat, rien n'est fait")
		return
	end
	visite = v
	-- La fenêtre du marchand est affichée par un autre événement que celui-ci
	-- (PLAYER_INTERACTION_MANAGER_FRAME_SHOW : Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua:166-173,
	-- puis MerchantFrame_MerchantShow : Mainline/MerchantFrame.lua:68-69). Rien dans le code de
	-- Blizzard ne dit lequel arrive le premier : on note ce qu'il en est, et la première vente
	-- attend un tic au lieu d'exiger la fenêtre tout de suite.
	noter(v, "marchand ouvert ; fenêtre du marchand déjà affichée à cet instant : " .. ouiNon(MerchantFrame and MerchantFrame:IsShown()))
	noter(v, ("réglages : réparer %s, vendre les gris %s, liste « garder » %d, liste « vendre » %d"):format(
		ouiNon(reglages.reparer), ouiNon(reglages.gris), #ns.VenteListe(reglages, "garder"), #ns.VenteListe(reglages, "vendre")))
	reparer(v)
	local objets = lireSacs()
	v.file, v.restants = ns.VenteChoisir(objets, reglages, ns.VENTE_PLAFOND)
	decrire(v, objets)
	C_Timer.After(INTERVALLE, function() vendreSuivant(v) end)
end)

ns.Ecouter("MERCHANT_CLOSED", function()
	local v = visite
	visite = nil
	-- Fermé avant la fin : on dit quand même ce qui a été fait.
	if v then
		if #v.file > 0 then noter(v, "marchand fermé avant la fin : " .. #v.file .. " vente(s) non demandée(s)") end
		resumer(v)
	end
end)

ns.Module({
	id = "vente",
	titre = "Vente et réparation",
	description = "Chez un marchand : répare l'équipement avec ton or (jamais la banque de guilde), puis vend les objets gris et ceux de ta liste « vendre », jamais ceux de ta liste « garder ». Au plus 12 objets par visite, pour que tout reste rachetable. Ne détruit jamais rien. Un message dans le chat dit ce qui a été vendu ou réparé ; s'il n'y avait rien à faire, pas de message. Pour savoir ce que le module a vu et pourquoi : /zant vente journal. Listes : /zant garder <lien>, /zant vendre <lien>.",
	remplace = { "Scrap" },
	activer = function()
		lireReglages()
		return true
	end,
	desactiver = function() visite = nil end,
})

---------------------------------------------------------------------------
-- Commandes : /zant garder <lien>, /zant vendre <lien> (bascule), sans argument : la liste
---------------------------------------------------------------------------
local function commande(nom)
	return function(suite)
		lireReglages()
		if suite == "" then
			local ids = ns.VenteListe(reglages, nom)
			if #ids == 0 then
				ns.Dire("liste « " .. nom .. " » : vide. Ajouter : /zant " .. nom .. " <lien d'objet> (Maj+clic sur l'objet).")
				return
			end
			ns.Dire("liste « " .. nom .. " » (" .. #ids .. ") :")
			for _, id in ipairs(ids) do ns.Dire("  " .. nomObjet(id)) end
			return
		end
		local itemID = ns.VenteItemID(suite)
		if not itemID then
			ns.Dire("objet non reconnu. Usage : /zant " .. nom .. " <lien d'objet> (Maj+clic sur l'objet).")
			return
		end
		local ajoute, retireDeLAutre = ns.VenteBasculer(reglages, nom, itemID)
		local texte = nomObjet(itemID, suite) .. (ajoute and " ajouté à" or " retiré de") .. " la liste « " .. nom .. " »"
		if retireDeLAutre then texte = texte .. ", et retiré de la liste « " .. (nom == "garder" and "vendre" or "garder") .. " »" end
		ns.Dire(texte .. ".")
	end
end

ns.Commande("garder", commande("garder"), "/zant garder <lien d'objet> : ne jamais vendre cet objet (refaire pour l'enlever ; sans lien : la liste)")
ns.Commande("vendre", commande("vendre"), "/zant vendre <lien d'objet> : toujours vendre cet objet (refaire pour l'enlever ; sans lien : la liste)")

---------------------------------------------------------------------------
-- Commande : /zant vente (état), /zant vente journal (la dernière visite chez un marchand)
---------------------------------------------------------------------------
ns.Commande("vente", function(suite)
	lireReglages()
	if suite:lower() == "journal" then
		-- Celui de cette session de jeu, sinon celui gardé dans ZantDB par le mode debug.
		local journal = dernierJournal or reglages.journal
		if type(journal) ~= "table" or type(journal.lignes) ~= "table" then
			ns.Dire("vente : aucune visite chez un marchand notée depuis la connexion. Ouvre un marchand, puis refais /zant vente journal.")
			return
		end
		ns.Dire("vente, visite du " .. tostring(journal.date) .. " :")
		for _, ligne in ipairs(journal.lignes) do ns.Dire(ligne) end
		if not ZantDB.debug then
			ns.Dire("(pour noter aussi les objets ordinaires et garder ce journal après la déconnexion : /zant debug, puis rouvrir le marchand)")
		end
		return
	end
	ns.Dire(("vente : module %s ; réparer %s ; vendre les gris %s ; liste « garder » %d, liste « vendre » %d. Dernière visite : /zant vente journal."):format(
		ns.Actif("vente") and "actif" or "coupé", ouiNon(reglages.reparer), ouiNon(reglages.gris),
		#ns.VenteListe(reglages, "garder"), #ns.VenteListe(reglages, "vendre")))
end, "/zant vente : état du module de vente ; /zant vente journal : ce qu'il a vu et fait chez le dernier marchand")
