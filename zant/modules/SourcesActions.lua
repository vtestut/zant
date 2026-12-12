-- zant, sources d'affichage : les SEULS endroits qui lisent ou touchent un autre addon.
-- Règle absolue : rien n'est changé chez un autre addon sans un clic de Virgile dans la page
-- « Infobulles et sacs ». Au chargement, à la connexion et dans `/zant sources`, on ne fait que lire.
-- Chaque maillon d'un chemin est testé ; chaque lecture, écriture ou appel passe par pcall
-- (code d'un autre addon : permis ici, avec message en mode debug) ; après un changement on relit.
-- Chaque changement est noté dans ZantDB.sources.historique pour pouvoir être annulé.
local _, ns = ...

local S = ns.Sources
local A = {}
ns.SourcesActions = A
A.REPLIER_AU_DEBUT = true -- les essais le coupent pour partir de groupes dépliés

local function reglages()
	-- Toute première fois (aucun repli enregistré) : tous les groupes sont repliés, la page
	-- s'ouvre sur une simple liste de titres. Ensuite on garde ce que le joueur a ouvert ou fermé.
	local premiereFois = ZantDB.sources == nil or ZantDB.sources.replis == nil
	local r = ns.Reglages("sources", { historique = {}, replis = {} })
	if premiereFois and A.REPLIER_AU_DEBUT then
		for _, groupe in ipairs(S.ORDRE_GROUPES) do r.replis[groupe] = true end
	end
	return r
end

-- Les groupes repliés de la page ({ [groupe] = true }) ; un clic sur un titre les inverse.
-- Comme sur la page « Carte et minimap » (CarteActions.lua) : rien n'est gardé pour un groupe déplié.
function A.Replis()
	return reglages().replis
end

function A.Replier(groupe)
	local replis = reglages().replis
	replis[groupe] = (not replis[groupe]) or nil
end

-- Appel protégé de quelque chose qui appartient à un autre addon.
local function appeler(quoi, fonction, ...)
	local ok, a, b, c = pcall(fonction, ...)
	if not ok then
		ns.Debug("sources : " .. quoi .. " a échoué : " .. tostring(a))
		return false
	end
	return true, a, b, c
end

local function fonctionDe(chemin)
	local ok, trouve, valeur = appeler("recherche de " .. table.concat(chemin, "."), function()
		local v, t = S.Suivre(_G, chemin)
		return t, v
	end)
	if ok and trouve and type(valeur) == "function" then return valeur end
	return nil
end

-- Le widget de coin est-il posé dans un coin de Baganator ? true, false, ou nil si on ne sait pas.
local function coinActif(id)
	if not C_AddOns.IsAddOnLoaded("Baganator") then return nil end
	local fonction = fonctionDe({ "Baganator", "API", "IsCornerWidgetActive" })
	if not fonction then return nil end
	local ok, actif = appeler("Baganator.API.IsCornerWidgetActive", fonction, id)
	if ok and type(actif) == "boolean" then return actif end
	return nil
end

---------------------------------------------------------------------------
-- Lire
---------------------------------------------------------------------------

-- État réel d'une source, lu à l'instant : "non_charge", "affiche", "masque" ou "inconnu".
-- Puis la valeur brute du réglage, une remarque à afficher s'il y en a une, et true si le réglage
-- lu est celui « pour ce personnage seulement » de l'addon (voir `cheminPerso`).
function A.Etat(source)
	if not C_AddOns.IsAddOnLoaded(source.addon) then return "non_charge" end
	if source.niveau == "C" and source.coin then
		local actif = coinActif(source.coin)
		if actif == nil then return "inconnu" end
		return actif and "affiche" or "masque"
	end
	local ok, etat, valeur, perso = appeler("lecture de " .. source.id, S.Etat, source, _G, true)
	if not ok then return "inconnu" end
	local remarque
	if etat == "affiche" and source.coin and coinActif(source.coin) == false then
		remarque = "retiré des coins de Baganator"
	elseif perso == true and (etat == "affiche" or etat == "masque") then
		remarque = "réglage de ce personnage"
	end
	return etat, valeur, remarque, perso == true
end

function A.Etats()
	local etats = {}
	for _, source in ipairs(S.liste) do etats[source.id] = A.Etat(source) end
	return etats
end

-- Le contrôle de la ligne : "interrupteur" (un clic change le réglage), "options" (un bouton
-- ouvre les options de l'addon) ou "aucun" ; puis s'il est utilisable.
function A.Controle(source, etat)
	if source.niveau == "C" then
		if not source.ouvrir then return "aucun", false end
		return "options", etat ~= "non_charge" and type(SlashCmdList[source.ouvrir.slash]) == "function"
	end
	local pret = etat == "affiche" or etat == "masque"
	if pret and source.niveau == "A" then pret = fonctionDe(source.bascule) ~= nil end
	return "interrupteur", pret
end

function A.Historique()
	return reglages().historique
end

---------------------------------------------------------------------------
-- Changer (uniquement depuis un clic)
---------------------------------------------------------------------------

local function ecrire(source, valeur)
	-- Là où l'addon lit en ce moment : sa table du personnage si elle existe, sinon celle du compte.
	local chemin = S.CheminDe(source, _G)
	local parent, trouve = S.Suivre(_G, chemin, #chemin - 1)
	if not trouve or type(parent) ~= "table" then return false end
	parent[chemin[#chemin]] = valeur
	return true
end

-- Demande à l'addon de redessiner tout de suite, si la source le prévoit et si la fonction existe.
local function redessiner(source)
	if not source.apres then return end
	local fonction = fonctionDe(source.apres.chemin)
	if not fonction then return end
	if source.apres.soi then
		local ok, soi = appeler("recherche de l'addon", S.Suivre, _G, source.apres.soi)
		if ok and type(soi) == "table" then appeler("redessin de " .. source.id, fonction, soi) end
	else
		appeler("redessin de " .. source.id, fonction)
	end
end

-- Amène la source à l'état `voulu`. Niveau B : `exacte` (dans une table, pour porter nil) donne
-- la valeur précise à écrire. Renvoie : réussi, valeur avant, valeur après, quelque chose a changé.
local function amener(source, voulu, exacte)
	local etat, avant = A.Etat(source)
	if etat ~= "affiche" and etat ~= "masque" then return false end
	if source.niveau == "A" then
		if etat == voulu then return true, avant, avant, false end
		local bascule = fonctionDe(source.bascule)
		if not bascule then return false end
		appeler("bascule de " .. source.id, bascule)
	elseif source.niveau == "B" then
		local valeur
		-- S.ValeurPour, et pas « a and b or c » : faux dès que la valeur « affiché » est false.
		if exacte then valeur = exacte.valeur else valeur = S.ValeurPour(source, voulu) end
		if avant == valeur then return true, avant, avant, false end
		appeler("écriture de " .. source.id, ecrire, source, valeur)
	else
		return false
	end
	-- Relecture : on ne croit que ce que l'addon a réellement en mémoire.
	local etatApres, apres = A.Etat(source)
	local change = apres ~= avant
	if change then redessiner(source) end
	return etatApres == voulu, avant, apres, change
end

local function ouvrir(source)
	local commande = source.ouvrir and SlashCmdList[source.ouvrir.slash]
	if type(commande) ~= "function" or not C_AddOns.IsAddOnLoaded(source.addon) then
		return false, source.nom .. " : impossible d'ouvrir ses options."
	end
	if not appeler("ouverture des options de " .. source.addon, commande, source.ouvrir.texte) then
		return false, source.nom .. " : ses options n'ont pas pu s'ouvrir."
	end
	return true, source.nom .. " : options ouvertes."
end

-- Le clic sur le bouton d'une ligne. Renvoie réussi, puis une phrase pour Virgile.
function A.Cliquer(source)
	if InCombatLockdown() then return false, "En combat : réessaie après le combat." end
	if source.niveau == "C" then return ouvrir(source) end
	local etat, _, _, perso = A.Etat(source)
	if etat ~= "affiche" and etat ~= "masque" then
		return false, source.nom .. " : réglage introuvable, rien n'a été changé."
	end
	local voulu = (etat == "affiche") and "masque" or "affiche"
	local reussi, avant, apres, change = amener(source, voulu)
	if change then
		local historique = reglages().historique
		-- perso : le changement a été fait dans les réglages « pour ce personnage seulement » de
		-- l'addon ; l'annulation ne remet la valeur que dans cette même table.
		historique[#historique + 1] = { source = source.id, avant = avant, apres = apres, date = date("%d/%m/%Y %H:%M:%S"),
			perso = perso or nil }
	end
	if not reussi then return false, source.nom .. " : le réglage n'a pas pris, rien n'est sûr. Regarde ses options." end
	return true, source.nom .. ", « " .. source.clair .. " » : " .. (voulu == "masque" and "caché." or "affiché.")
end

-- Le clic sur « Annuler mes changements » : remet les anciennes valeurs, de la plus récente
-- à la plus ancienne. Ce qui n'a pas pu être remis (addon non chargé…) reste dans l'historique.
-- Une note sur un réglage que zant ne connaît plus (l'addon l'a supprimé) est retirée : il n'y a
-- plus rien à remettre.
function A.Annuler()
	if InCombatLockdown() then return false, "En combat : réessaie après le combat." end
	local r = reglages()
	local restants, rendus, disparus = {}, 0, 0
	for i = #r.historique, 1, -1 do
		local entree = r.historique[i]
		local source = S.ParId(entree.source)
		if not source then
			disparus = disparus + 1
		elseif source.cheminPerso and select(4, A.Etat(source)) ~= (entree.perso == true) then
			-- L'addon est passé des réglages du compte à ceux du personnage (ou l'inverse) depuis le
			-- clic : la valeur notée n'appartient pas à la table en service. On ne l'écrit pas ailleurs.
			table.insert(restants, 1, entree)
		elseif amener(source, S.EtatDeValeur(source, entree.avant), { valeur = entree.avant }) then
			rendus = rendus + 1
		else
			table.insert(restants, 1, entree)
		end
	end
	r.historique = restants
	local suite = ""
	if disparus > 0 then suite = " " .. disparus .. " note(s) sur un réglage qui n'existe plus : retirée(s)." end
	if #restants > 0 then
		return false, rendus .. " changement(s) annulé(s), " .. #restants .. " impossible(s) pour l'instant (addon non chargé ou réglage introuvable) : ils restent notés." .. suite
	end
	return true, rendus .. " changement(s) annulé(s) : les anciennes valeurs sont remises." .. suite
end

---------------------------------------------------------------------------
-- /zant sources : lecture seule
---------------------------------------------------------------------------
ns.Commande("sources", function()
	for _, ligne in ipairs(S.Resume(A.Etats())) do ns.Dire(ligne) end
end, "/zant sources : qui affiche quoi en ce moment dans les infobulles et sur les sacs")
