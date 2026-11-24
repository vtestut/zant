-- zant, carte et minimap : les SEULS endroits qui lisent ou touchent un autre addon, ou un
-- réglage du jeu, pour la page « Carte et minimap ».
-- Règle absolue : rien n'est changé sans un clic de Virgile dans la page. À l'ouverture on ne
-- fait que lire. Chaque maillon d'un chemin est testé ; chaque lecture, écriture ou appel chez un
-- autre addon passe par pcall (permis ici, avec message en mode debug) ; après un changement on
-- relit. Chaque changement est noté dans ZantDB.carte.historique pour pouvoir être annulé.
-- Les réglages du jeu (CVars) passent par ns.TenirCVar / ns.LacherCVar, sous le module « carte » :
-- le noyau mémorise la valeur d'origine et la rend quand on coupe le module.
local _, ns = ...

local S = ns.Sources
local C = ns.Carte
local A = {}
ns.CarteActions = A

local MODULE = "carte"
A.REPLIER_AU_DEBUT = true -- les essais le coupent pour partir de familles dépliées

local function reglages()
	-- Toute première fois (aucun repli enregistré) : toutes les familles sont repliées, la page
	-- s'ouvre sur une simple liste de titres. Ensuite on garde ce que le joueur a ouvert ou fermé.
	local premiereFois = ZantDB[MODULE] == nil or ZantDB[MODULE].replis == nil
	local r = ns.Reglages(MODULE, { historique = {}, tenues = {}, replis = {} })
	if premiereFois and A.REPLIER_AU_DEBUT then
		for _, definition in ipairs(C.FAMILLES) do r.replis[definition.id] = true end
	end
	return r
end

-- Les réglages du jeu que zant tient pour cette page, sans rien créer (lecture seule).
local function tenues()
	local r = ZantDB and ZantDB[MODULE]
	return type(r) == "table" and type(r.tenues) == "table" and r.tenues or {}
end

-- Appel protégé de quelque chose qui appartient à un autre addon.
local function appeler(quoi, fonction, ...)
	local ok, a, b = pcall(fonction, ...)
	if not ok then
		ns.Debug("carte : " .. quoi .. " a échoué : " .. tostring(a))
		return false
	end
	return true, a, b
end

-- La fonction que désigne un appel, et l'objet auquel elle appartient ; nil si elle n'existe pas.
local function resoudre(appel)
	if type(appel) ~= "table" then return nil end
	if appel.slash then
		local commande = SlashCmdList[appel.slash]
		if type(commande) == "function" then return commande end
		return nil
	end
	local ok, fonction, objet = appeler("recherche de " .. tostring(appel.methode), function()
		local cible
		if appel.questie then
			-- Les modules de Questie ne sont pas des globales : Modules/Libs/QuestieLoader.lua:165.
			local chargeur = S.Suivre(_G, { "QuestieLoader" })
			if type(chargeur) ~= "table" or type(chargeur.ImportModule) ~= "function" then return nil end
			cible = chargeur:ImportModule(appel.questie)
		else
			cible = S.Suivre(_G, appel.objet)
		end
		if type(cible) ~= "table" then return nil end
		return cible[appel.methode], cible
	end)
	if ok and type(fonction) == "function" then return fonction, objet end
	return nil
end

-- Fait un appel ; `etat` : l'état que la ligne vient de prendre. Renvoie false s'il n'a pas pu se faire.
local function lancer(quoi, appel, etat)
	if appel.quand and appel.quand ~= etat then return true end
	local fonction, objet = resoudre(appel)
	if not fonction then return false end
	if appel.slash then return (appeler(quoi, fonction, appel.texte or "")) end
	local avecArgument, argument = C.Argument(appel, etat)
	if appel.soi and avecArgument then return (appeler(quoi, fonction, objet, argument)) end
	if appel.soi then return (appeler(quoi, fonction, objet)) end
	if avecArgument then return (appeler(quoi, fonction, argument)) end
	return (appeler(quoi, fonction))
end

---------------------------------------------------------------------------
-- Lire
---------------------------------------------------------------------------

-- État du réglage lui-même, lu à l'instant : "non_charge", "sans_objet" (rien à montrer pour ce
-- personnage : la ligne n'est pas affichée), "affiche", "masque" ou "inconnu".
-- Puis la valeur brute, et une remarque à afficher s'il y en a une.
function A.Etat(source)
	if source.niveau == "J" then
		local valeur = C_CVar.GetCVar(source.cvar)
		if valeur == nil or (issecretvalue ~= nil and issecretvalue(valeur)) then return "inconnu" end
		-- Module coupé : la liste des tenues est gardée pour la prochaine activation, mais la valeur
		-- a été rendue ; zant ne garde rien en ce moment.
		local remarque
		if tenues()[source.cvar] ~= nil and ns.Actif(MODULE) then remarque = "gardé par zant" end
		return C.EtatDeValeur(source, valeur), valeur, remarque
	end
	if not C_AddOns.IsAddOnLoaded(source.addon) then return "non_charge" end
	if source.niveau == "C" then return "inconnu" end
	local ok, etat, valeur = appeler("lecture de " .. source.id, C.Etat, source, _G, true)
	if not ok then return "inconnu" end
	return etat, valeur
end

function A.Etats()
	local etats = {}
	for _, source in ipairs(C.liste) do etats[source.id] = A.Etat(source) end
	return etats
end

-- Le contrôle de la ligne : "interrupteur" (un clic change le réglage), "options" (un bouton
-- ouvre les options de l'addon) ou "aucun" ; puis s'il est utilisable.
-- Un interrupteur n'est proposé que si tout ce qu'il faut pour redessiner existe chez l'addon :
-- sinon (mise à jour qui a changé son intérieur) la ligne retombe sur « Ouvrir ses options ».
function A.Controle(source, etat)
	local lisible = etat == "affiche" or etat == "masque"
	if etat == "sans_objet" then return "aucun", false end
	if source.niveau == "J" then return "interrupteur", lisible and ns.Actif(MODULE) end
	if source.niveau ~= "C" and lisible then
		local pret = true
		if source.niveau == "A" then pret = resoudre(source.bascule) ~= nil end
		for _, appel in ipairs(source.apres or {}) do
			if appel.requis and not resoudre(appel) then pret = false end
		end
		if pret then return "interrupteur", true end
	end
	if source.ouvrir then return "options", etat ~= "non_charge" and resoudre(source.ouvrir) ~= nil end
	if source.niveau == "C" then return "aucun", false end
	return "interrupteur", false
end

function A.Historique()
	return reglages().historique
end

-- Les familles repliées de la page ({ [famille] = true }) ; un clic sur un titre les inverse.
function A.Replis()
	return reglages().replis
end

function A.Replier(famille)
	local replis = reglages().replis
	replis[famille] = (not replis[famille]) or nil
end

---------------------------------------------------------------------------
-- Tailles et distances : lire
---------------------------------------------------------------------------

-- État d'un cran : "non_charge", "ok" ou "inconnu" ; puis sa valeur (celle de l'addon par défaut
-- si la clé est absente), et la valeur brute réellement rangée (nil si absente).
function A.EtatCran(cran)
	if not C_AddOns.IsAddOnLoaded(cran.addon) then return "non_charge" end
	local ok, brute, trouve = appeler("lecture de " .. cran.id, S.Suivre, _G, cran.chemin)
	if not ok or not trouve then return "inconnu" end
	local valeur = brute
	if valeur == nil then valeur = cran.defaut end
	if type(valeur) ~= "number" or valeur ~= valeur then return "inconnu" end
	return "ok", valeur, brute
end

function A.EtatsCrans()
	local etats = {}
	for _, cran in ipairs(C.crans) do etats[cran.id] = A.EtatCran(cran) end
	return etats
end

-- Les boutons - et + ne sont proposés que si l'addon a toujours de quoi redessiner.
function A.CranPret(cran, etat)
	if etat ~= "ok" then return false end
	for _, appel in ipairs(cran.apres or {}) do
		if appel.requis and not resoudre(appel) then return false end
	end
	return true
end

---------------------------------------------------------------------------
-- Changer (uniquement depuis un clic)
---------------------------------------------------------------------------

local function ecrire(source, valeur)
	local chemin = source.chemin
	local parent, trouve = S.Suivre(_G, chemin, #chemin - 1)
	if not trouve or type(parent) ~= "table" then return false end
	parent[chemin[#chemin]] = valeur
	return true
end

-- Réglage du jeu : zant le tient à la valeur voulue, ou le lâche (le noyau rend alors l'origine).
-- Déjà tenu à la valeur voulue, mais changé ailleurs entre-temps (options du jeu) : on le tient de
-- nouveau, ce qui le réécrit ; le lâcher rendrait l'origine, qui n'est pas ce qui est demandé.
-- L'origine que garde le noyau est toujours la valeur lue au premier clic : celle de Virgile.
local function amenerJeu(source, voulu)
	if not ns.Actif(MODULE) then return false end
	local r = reglages()
	local valeur = C.ValeurPour(source, voulu)
	local tenue = r.tenues[source.cvar]
	if tenue ~= nil and not ns.MemeValeur(tenue, valeur) then
		ns.LacherCVar(MODULE, source.cvar)
		r.tenues[source.cvar] = nil
	else
		if not ns.TenirCVar(MODULE, source.cvar, valeur) then return false end
		r.tenues[source.cvar] = valeur
	end
	return true
end

-- Amène la source à l'état `voulu`. Niveau B : `exacte` (dans une table, pour porter nil) donne
-- la valeur précise à écrire. Renvoie : réussi, valeur avant, valeur après, quelque chose a changé.
local function amener(source, voulu, exacte)
	local etat, avant = A.Etat(source)
	if etat ~= "affiche" and etat ~= "masque" then return false end
	if source.niveau == "J" then
		if etat == voulu then return true, avant, avant, false end
		if not amenerJeu(source, voulu) then return false end
	elseif source.niveau == "A" then
		if etat == voulu then return true, avant, avant, false end
		if not lancer("bascule de " .. source.id, source.bascule, voulu) then return false end
	elseif source.niveau == "B" then
		local valeur
		if exacte and not (exacte.valeur == nil and source.sansNil) then
			valeur = exacte.valeur
		else
			valeur = C.ValeurPour(source, voulu)
		end
		if avant == valeur then return true, avant, avant, false end
		appeler("écriture de " .. source.id, ecrire, source, valeur)
	else
		return false
	end
	-- Relecture : on ne croit que ce que l'addon (ou le jeu) a réellement en mémoire.
	local etatApres, apres = A.Etat(source)
	local change = apres ~= avant
	if change and etatApres == voulu then
		for _, appel in ipairs(source.apres or {}) do lancer("redessin de " .. source.id, appel, voulu) end
	end
	return etatApres == voulu, avant, apres, change
end

-- La fenêtre d'options que cet appel ouvre ET referme est-elle déjà à l'écran ? (Voir Carte.lua :
-- `cadre`, son nom global, ou `ouverte`, un appel de l'addon qui rend vrai.) Dans le doute : non.
local function dejaOuverte(appel)
	if appel.cadre then
		local ok, cadre = appeler("recherche de " .. appel.cadre, S.Suivre, _G, { appel.cadre })
		if ok and type(cadre) == "table" and type(cadre.IsShown) == "function" then
			local lu, montre = appeler(appel.cadre .. ":IsShown", cadre.IsShown, cadre)
			if lu and montre == true then return true end
		end
	end
	if appel.ouverte then
		local fonction, objet = resoudre(appel.ouverte)
		if fonction then
			local lu, montre
			if appel.ouverte.soi then
				lu, montre = appeler(tostring(appel.ouverte.methode), fonction, objet)
			else
				lu, montre = appeler(tostring(appel.ouverte.methode), fonction)
			end
			if lu and montre == true then return true end
		end
	end
	return false
end

local function ouvrir(source)
	if not source.ouvrir or (source.addon and not C_AddOns.IsAddOnLoaded(source.addon)) or not resoudre(source.ouvrir) then
		return false, source.nom .. " : impossible d'ouvrir ses options."
	end
	-- Sa commande bascule : un second appel refermerait la fenêtre.
	if dejaOuverte(source.ouvrir) then return true, source.nom .. " : ses options sont déjà ouvertes." end
	if not lancer("ouverture des options de " .. source.nom, source.ouvrir) then
		return false, source.nom .. " : ses options n'ont pas pu s'ouvrir."
	end
	return true, source.nom .. " : options ouvertes."
end

-- Le clic sur le bouton d'une ligne. Renvoie réussi, puis une phrase pour Virgile.
function A.Cliquer(source)
	if InCombatLockdown() then return false, "En combat : réessaie après le combat." end
	local etat = A.Etat(source)
	local controle, pret = A.Controle(source, etat)
	if controle == "options" then return ouvrir(source) end
	if controle ~= "interrupteur" or not pret then
		if source.niveau == "J" and (etat == "affiche" or etat == "masque") then
			return false, "Active d'abord « " .. C.TITRE_MODULE .. " » dans la page Réglages."
		end
		return false, source.nom .. " : réglage introuvable, rien n'a été changé."
	end
	local voulu = (etat == "affiche") and "masque" or "affiche"
	local reussi, avant, apres, change = amener(source, voulu)
	if change then
		local historique = reglages().historique
		historique[#historique + 1] = { source = source.id, avant = avant, apres = apres, date = date("%d/%m/%Y %H:%M:%S") }
	end
	if not reussi then return false, source.nom .. " : le réglage n'a pas pris, rien n'est sûr. Regarde ses options." end
	return true, source.nom .. ", « " .. source.clair .. " » : " .. C.Mot(source, voulu):lower() .. "."
end

-- Écrit la valeur exacte d'un cran (nil : la clé est retirée, l'addon reprend sa valeur par
-- défaut), relit, et fait redessiner l'addon. Renvoie : la valeur est bien celle voulue, la
-- valeur brute avant, après.
local function poserCran(cran, valeur)
	local etat, _, avant = A.EtatCran(cran)
	if not A.CranPret(cran, etat) then return false end
	if avant == valeur then return true, avant, avant end
	appeler("écriture de " .. cran.id, ecrire, cran, valeur)
	local etatApres, _, apres = A.EtatCran(cran)
	if apres ~= avant and etatApres == "ok" then
		for _, appel in ipairs(cran.apres or {}) do lancer("redessin de " .. cran.id, appel) end
	end
	return etatApres == "ok" and apres == valeur, avant, apres
end

-- Le clic sur - (sens = -1) ou + (sens = 1) d'un cran. Renvoie réussi, puis une phrase.
function A.Cranter(cran, sens)
	if InCombatLockdown() then return false, "En combat : réessaie après le combat." end
	local etat, valeur = A.EtatCran(cran)
	if not A.CranPret(cran, etat) then return false, cran.nom .. " : réglage introuvable, rien n'a été changé." end
	local nouvelle = C.CranSuivant(cran, valeur, sens)
	if nouvelle == nil then
		return false, cran.nom .. ", « " .. cran.clair .. " » : déjà au " .. (sens > 0 and "maximum" or "minimum") .. " (" .. C.TexteCran(cran, valeur) .. ")."
	end
	local reussi, avant, apres = poserCran(cran, nouvelle)
	if apres ~= avant then
		-- Plusieurs clics de suite sur le même cran : une seule note, qui garde la toute première valeur.
		local historique = reglages().historique
		local derniere = historique[#historique]
		if derniere and derniere.source == cran.id then
			derniere.apres, derniere.date = apres, date("%d/%m/%Y %H:%M:%S")
			if derniere.apres == derniere.avant then historique[#historique] = nil end
		else
			historique[#historique + 1] = { source = cran.id, avant = avant, apres = apres, date = date("%d/%m/%Y %H:%M:%S") }
		end
	end
	if not reussi then return false, cran.nom .. " : le réglage n'a pas pris, rien n'est sûr. Regarde ses options." end
	local suite = cran.effet and (" Le changement " .. cran.effet .. ".") or ""
	return true, cran.nom .. ", « " .. cran.clair .. " » : " .. C.TexteCran(cran, nouvelle) .. "." .. suite
end

-- Le clic sur « Annuler mes changements » : remet les anciennes valeurs, de la plus récente à la
-- plus ancienne. Ce qui n'a pas pu être remis (addon non chargé…) reste dans l'historique. Une
-- note sur un réglage que zant ne connaît plus est retirée : il n'y a plus rien à remettre.
function A.Annuler()
	if InCombatLockdown() then return false, "En combat : réessaie après le combat." end
	local r = reglages()
	local restants, rendus, disparus = {}, 0, 0
	for i = #r.historique, 1, -1 do
		local entree = r.historique[i]
		local source = C.ParId(entree.source)
		local cran = C.CranParId(entree.source)
		if cran then
			if poserCran(cran, entree.avant) then
				rendus = rendus + 1
			else
				table.insert(restants, 1, entree)
			end
		elseif not source then
			disparus = disparus + 1
		elseif source.niveau == "J" then
			-- Réglage du jeu : annuler, c'est le lâcher. Le noyau rend la valeur d'origine (déjà
			-- rendue si le module est coupé : il ne reste alors qu'à oublier la tenue).
			if r.tenues[source.cvar] ~= nil then
				ns.LacherCVar(MODULE, source.cvar)
				r.tenues[source.cvar] = nil
			end
			rendus = rendus + 1
		elseif amener(source, C.EtatDeValeur(source, entree.avant), { valeur = entree.avant }) then
			rendus = rendus + 1
		else
			table.insert(restants, 1, entree)
		end
	end
	r.historique = restants
	local suite = ""
	if disparus > 0 then suite = " " .. disparus .. " note(s) sur un réglage qui n'existe plus : retirée(s)." end
	if #restants > 0 then
		return false, rendus .. " changement(s) annulé(s), " .. #restants .. " impossible(s) pour l'instant (addon non chargé, module coupé ou réglage introuvable) : ils restent notés." .. suite
	end
	return true, rendus .. " changement(s) annulé(s) : les anciennes valeurs sont remises." .. suite
end

---------------------------------------------------------------------------
-- Module : seulement pour les réglages du jeu que la page tient
---------------------------------------------------------------------------
ns.Module({
	id = MODULE,
	titre = C.TITRE_MODULE,
	description = "Facultatif : la page « Carte et minimap » et tous ses interrupteurs d'addons marchent sans ce module, même quand il est désactivé. Il ne sert qu'à trois lignes de cette page, celles du jeu lui-même : la minimap qui tourne, la carte transparente quand on marche, les objectifs de quête du jeu. Activé, zant garde ta valeur d'origine et la remet si tu le coupes. Jamais testé en jeu.",
	defaut = false,
	icone = "Interface\\Icons\\INV_Misc_Map02",
	activer = function()
		local r = reglages()
		for cvar, valeur in pairs(r.tenues) do
			-- Réglage disparu du client : on l'oublie, il n'y a plus rien à tenir.
			if not ns.TenirCVar(MODULE, cvar, valeur) then r.tenues[cvar] = nil end
		end
		return true
	end,
	desactiver = function()
		-- Les valeurs d'origine sont rendues ; la liste est gardée pour la prochaine activation.
		for cvar in pairs(reglages().tenues) do ns.LacherCVar(MODULE, cvar) end
	end,
})
