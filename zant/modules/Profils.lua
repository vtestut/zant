-- zant, profils : un clic pour passer d'un ensemble de réglages à un autre (balade, donjon, pêche).
-- Un profil garde une « photo » des réglages que zant sait piloter ; l'appliquer remet chacun à
-- la valeur de la photo en passant par LA MÊME fonction que la page du réglage : rien n'est écrit
-- directement dans les réglages d'un autre module, et les interrupteurs des autres addons passent
-- par CarteActions.Cliquer / Cranter et SourcesActions.Cliquer (leur historique et « Annuler mes
-- changements » restent donc justes).
-- Règles : rien sans clic (ou sans /zant profil tapé par le joueur) ; jamais en combat (on attend
-- la fin, et on le dit) ; avant d'appliquer, la photo des réglages du moment est gardée pour
-- « Revenir à mes réglages d'avant » (un seul niveau).
-- Ce module n'appelle aucune fonction du jeu à part InCombatLockdown, date et CallErrorHandler,
-- déjà employées par le noyau. Aucun pcall : les appels vers les autres addons sont faits,
-- protégés, par les modules Carte et Sources. Chaque écriture d'un réglage passe par xpcall avec
-- CallErrorHandler (comme le noyau pour les modules) : l'erreur va à BugSack, rien n'est caché.
local _, ns = ...

local R = ns.ProfilsRegles
local P = {}
ns.Profils = P

local ID = "profils"

local donnees
local catalogue
local enAttente          -- nom du profil à appliquer à la fin du combat
local fileInscrite = false
local observateurs = {}

local function lireDonnees()
	if not donnees or ZantDB[ID] ~= donnees then
		-- Des réglages illisibles (fichier abîmé) : on repart de zéro plutôt que de lever une erreur.
		if type(ZantDB[ID]) ~= "table" then ZantDB[ID] = nil end
		donnees = ns.Reglages(ID, { liste = {}, exemples = false })
		local retires = R.Nettoyer(donnees)
		if retires > 0 then ns.Debug("profils : " .. retires .. " profil(s) illisible(s) retiré(s)") end
	end
	return donnees
end

function P.Observer(fonction) observateurs[#observateurs + 1] = fonction end

local function prevenir()
	for _, fonction in ipairs(observateurs) do fonction() end
end

---------------------------------------------------------------------------
-- Le catalogue : chaque réglage piloté, avec de quoi le lire et l'écrire
---------------------------------------------------------------------------
-- Un réglage : { cle, chapitre, libelle, lire = function() -> valeur ou nil (illisible),
--                ecrire = function(valeur), texte = function(valeur), choix = { ... } }.
-- Un autre module peut manquer (fichier absent) ou ne plus offrir une fonction : le réglage
-- n'entre alors pas au catalogue, et un profil qui le contient le laisse de côté.

local function ouiNon(oui, non)
	return function(valeur) return valeur and oui or non end
end

local function fonction(table_, nom)
	local f = type(table_) == "table" and table_[nom]
	if type(f) == "function" then return f end
	return nil
end

local function ajouter(liste, reglage)
	if type(reglage.lire) ~= "function" or type(reglage.ecrire) ~= "function" then return end
	reglage.chapitre = R.Chapitre(reglage.cle)
	liste[#liste + 1] = reglage
end

local function chapitreModules(liste)
	for _, id in ipairs(ns.ordreModules) do
		if id ~= ID then
			ajouter(liste, {
				cle = "module:" .. id, libelle = "Module « " .. tostring(ns.modules[id].titre or id) .. " »",
				texte = ouiNon("Activé", "Désactivé"),
				lire = function() return ns.ModuleVoulu(id) and true or false end,
				ecrire = function(valeur) ns.ReglerModule(id, valeur) end,
				-- Un module demandé qui n'a pas pu démarrer (indisponible, en erreur) n'est pas « changé ».
				pris = function(valeur) return not valeur or ns.modules[id].etat == "actif" end,
			})
		end
	end
end

local function chapitreCinema(liste)
	local S, SR = ns.Situations, ns.SituationsRegles
	if type(S) ~= "table" or type(SR) ~= "table" or not fonction(S, "Reglages") then return end
	local function r() return S.Reglages() end
	local function champ(nom)
		return function()
			local valeur = r()[nom]
			if R.Simple(valeur) then return valeur end
			return nil
		end
	end
	local function unite(mot)
		return function(valeur) return tostring(valeur) .. mot end
	end

	local choixVisible, texteVisible = {}, {}
	for _, choix in ipairs(SR.CHOIX_VISIBLE or {}) do
		choixVisible[#choixVisible + 1] = choix.valeur
		texteVisible[choix.valeur] = choix.texte
	end
	local reglerVisible = fonction(S, "ReglerVisible")
	for _, element in ipairs(SR.ELEMENTS or {}) do
		local id = element.id
		ajouter(liste, {
			cle = "cinema:visible:" .. id, libelle = "Mode cinéma, reste visible : " .. element.libelle,
			choix = choixVisible, texte = function(valeur) return texteVisible[valeur] end,
			lire = function() return SR.ChoixElement(r(), id) end,
			ecrire = reglerVisible and function(valeur) reglerVisible(id, valeur) end,
		})
	end

	local choixFleches, texteFleches = {}, {}
	for _, choix in ipairs(SR.FLECHES or {}) do
		choixFleches[#choixFleches + 1] = choix.id
		texteFleches[choix.id] = choix.libelle
	end
	local simples = {
		{ "infobulle", "infobulle", "ReglerInfobulle", "l'infobulle au passage de la souris" },
		{ "fleches", "fleches", "ReglerFleches", "flèches gardées quand la minimap est cachée", choixFleches, function(v) return texteFleches[v] end },
		{ "bandes", "bandes", "ReglerBandes", "épaisseur des bandes noires", nil, unite(" %") },
		{ "delai", "delaiCombat", "ReglerDelai", "attente après un combat", nil, unite(" s") },
		{ "clic", "clicRend", "ReglerClic", "un clic sur l'interface cachée la rend" },
		{ "cameraLibre", "cameraLibre", "ReglerCameraLibre", "caméra libre une fois en place" },
		{ "vueCourse", "vueCourse", "ReglerVueCourse", "remettre ma vue au départ de la course automatique" },
		{ "reposAbsent", "reposAbsent", "ReglerReposAbsent", "vue de repos quand je suis absent" },
		{ "reposImmobile", "reposImmobile", "ReglerReposImmobile", "vue de repos quand je ne bouge plus" },
		{ "reposZone", "reposZone", "ReglerReposZone", "vue de repos dans une auberge ou une ville" },
		{ "reposDelai", "reposDelai", "ReglerReposDelai", "délai d'immobilité avant la vue de repos", nil, unite(" s") },
		{ "distance", "distanceZoom", "ReglerDistance", "distance du zoom", nil, unite(" m") },
	}
	for _, s in ipairs(simples) do
		ajouter(liste, {
			cle = "cinema:" .. s[1], libelle = "Mode cinéma, " .. s[4], choix = s[5], texte = s[6],
			lire = champ(s[2]), ecrire = fonction(S, s[3]),
		})
	end

	local dureeChat, familleChat = fonction(S, "ReglerDureeChat"), fonction(S, "ReglerFamilleChat")
	ajouter(liste, {
		cle = "cinema:chat:duree", libelle = "Mode cinéma, durée d'affichage du chat", texte = unite(" s"),
		lire = function()
			local chat = r().chat
			return type(chat) == "table" and type(chat.duree) == "number" and chat.duree or nil
		end,
		ecrire = dureeChat,
	})
	for _, famille in ipairs(SR.FAMILLES_CHAT or {}) do
		local id = famille.id
		ajouter(liste, {
			cle = "cinema:chat:famille:" .. id, libelle = "Mode cinéma, le chat revient pour : " .. famille.libelle,
			lire = function()
				local chat = r().chat
				if type(chat) ~= "table" or type(chat.familles) ~= "table" then return nil end
				return chat.familles[id] == true
			end,
			ecrire = familleChat and function(valeur) familleChat(id, valeur) end,
		})
	end

	local reglerSituation, reglerEffet = fonction(S, "ReglerSituation"), fonction(S, "ReglerEffet")
	local SEUL = { voyage = "avec la marche automatique", absent = "quand je suis absent", repos = "au repos" }
	for _, situation in ipairs(SR.situations or {}) do
		local id = situation.id
		local function choix()
			local situations = r().situations
			local c = type(situations) == "table" and situations[id]
			if type(c) == "table" and type(c.effets) == "table" then return c end
			return nil
		end
		ajouter(liste, {
			cle = "cinema:situation:" .. id .. ":active",
			libelle = "Mode cinéma, se lancer tout seul " .. (SEUL[id] or ("(" .. tostring(situation.titre) .. ")")),
			lire = function()
				local c = choix()
				if not c then return nil end
				return c.active == true
			end,
			ecrire = reglerSituation and function(valeur) reglerSituation(id, valeur) end,
		})
		for _, effet in ipairs(SR.EFFETS or {}) do
			local idEffet = effet.id
			ajouter(liste, {
				cle = "cinema:situation:" .. id .. ":effet:" .. idEffet,
				libelle = "Mode cinéma (" .. tostring(situation.titre) .. "), " .. effet.libelle,
				lire = function()
					local c = choix()
					if not c then return nil end
					return c.effets[idEffet] == true
				end,
				ecrire = reglerEffet and function(valeur) reglerEffet(id, idEffet, valeur) end,
			})
		end
	end
end

local ETATS = { "affiche", "masque" }

-- Un interrupteur d'une page qui pilote un autre addon (ou un réglage du jeu) : on lit l'état
-- par `actions.Etat`, et on le change par `actions.Cliquer`, le clic de la page, seulement si la
-- page elle-même offrirait un interrupteur utilisable à cet instant.
local function interrupteur(actions, source, cle, libelle, texte)
	local function etat()
		local e = actions.Etat(source)
		if e == "affiche" or e == "masque" then return e end
		return nil
	end
	return {
		cle = cle, libelle = libelle, choix = ETATS, texte = texte,
		lire = function()
			local e = etat()
			if not e then return nil end
			-- Une ligne qui n'offre que « Ouvrir ses options » ne se pilote pas : hors du profil.
			if actions.Controle(source, e) ~= "interrupteur" then return nil end
			return e
		end,
		ecrire = function(valeur)
			local e = etat()
			if not e or e == valeur then return end
			local controle, pret = actions.Controle(source, e)
			if controle ~= "interrupteur" or not pret then return end
			local reussi, phrase = actions.Cliquer(source)
			if not reussi then ns.Debug("profils : " .. tostring(phrase)) end
		end,
	}
end

local function chapitreCarte(liste)
	local C, A = ns.Carte, ns.CarteActions
	if type(C) ~= "table" or type(A) ~= "table" then return end
	if fonction(A, "Etat") and fonction(A, "Controle") and fonction(A, "Cliquer") and fonction(C, "Mot") then
		for _, source in ipairs(C.liste or {}) do
			if source.niveau ~= "C" then
				ajouter(liste, interrupteur(A, source, "carte:" .. source.id,
					tostring(source.nom) .. ", " .. tostring(source.clair),
					function(valeur) return C.Mot(source, valeur) end))
			end
		end
	end
	if not (fonction(A, "EtatCran") and fonction(A, "CranPret") and fonction(A, "Cranter") and fonction(C, "CranSuivant")) then return end
	for _, cran in ipairs(C.crans or {}) do
		local function valeurLue()
			local etat, valeur = A.EtatCran(cran)
			if etat ~= "ok" or not A.CranPret(cran, etat) or type(valeur) ~= "number" then return nil end
			return valeur
		end
		ajouter(liste, {
			cle = "carte:taille:" .. cran.id, libelle = tostring(cran.nom) .. ", " .. tostring(cran.clair),
			texte = fonction(C, "TexteCran") and function(valeur) return C.TexteCran(cran, valeur) end,
			lire = valeurLue,
			-- Cran par cran, comme les boutons - et + de la page, sans jamais dépasser la valeur voulue.
			ecrire = function(voulue)
				for _ = 1, 80 do
					local valeur = valeurLue()
					if not valeur or R.Egal(valeur, voulue) then return end
					local sens = voulue > valeur and 1 or -1
					local suivante = C.CranSuivant(cran, valeur, sens)
					if suivante == nil then return end
					if not R.Egal(suivante, voulue) and ((sens > 0 and suivante > voulue) or (sens < 0 and suivante < voulue)) then return end
					if not A.Cranter(cran, sens) then return end
				end
			end,
		})
	end
end

local function chapitreSources(liste)
	local S, A = ns.Sources, ns.SourcesActions
	if type(S) ~= "table" or type(A) ~= "table" then return end
	if not (fonction(A, "Etat") and fonction(A, "Controle") and fonction(A, "Cliquer")) then return end
	for _, source in ipairs(S.liste or {}) do
		if source.niveau ~= "C" then
			ajouter(liste, interrupteur(A, source, "sources:" .. source.id,
				tostring(source.nom) .. ", " .. tostring(source.clair or source.court),
				function(valeur) return valeur == "affiche" and "Affiché" or "Caché" end))
		end
	end
end

local function chapitreTiroir(liste)
	local M, MR = ns.Minimap, ns.MinimapRegles
	if type(M) ~= "table" or type(MR) ~= "table" or not fonction(M, "Reglages") then return end
	local function champ(nom, sorte)
		return function()
			local valeur = M.Reglages()[nom]
			if type(valeur) == sorte then return valeur end
			return nil
		end
	end
	ajouter(liste, { cle = "tiroir:colonnes", libelle = "Tiroir de minimap, nombre de colonnes",
		lire = champ("colonnes", "number"), ecrire = fonction(M, "ReglerColonnes") })
	ajouter(liste, { cle = "tiroir:sens", libelle = "Tiroir de minimap, côté d'ouverture", choix = MR.SENS,
		texte = function(valeur) return type(MR.NOMS_SENS) == "table" and MR.NOMS_SENS[valeur] or nil end,
		lire = champ("sens", "string"), ecrire = fonction(M, "ReglerSens") })
	ajouter(liste, { cle = "tiroir:opacite", libelle = "Tiroir de minimap, fond",
		texte = function(valeur) return type(MR.NOMS_OPACITE) == "table" and MR.NOMS_OPACITE[valeur] or nil end,
		lire = champ("opacite", "number"), ecrire = fonction(M, "ReglerOpacite") })
	ajouter(liste, { cle = "tiroir:menu", libelle = "Tiroir de minimap, le menu « Add-ons » du jeu dedans",
		lire = champ("menuDansTiroir", "boolean"), ecrire = fonction(M, "MenuDansTiroir") })
	ajouter(liste, { cle = "tiroir:detection", libelle = "Tiroir de minimap, détection des boutons faits à la main",
		lire = champ("detection", "boolean"), ecrire = fonction(M, "ReglerDetection") })
end

local function chapitrePeche(liste)
	local Pe = ns.Peche
	if type(Pe) ~= "table" or not fonction(Pe, "Reglages") then return end
	local regler = fonction(Pe, "Regler")
	local options = {
		{ "son", "sons de la pêche montés" },
		{ "ramassage", "butin ramassé tout seul" },
		{ "equiper", "équiper la canne avec la touche" },
	}
	for _, option in ipairs(options) do
		local nom = option[1]
		ajouter(liste, {
			cle = "peche:" .. nom, libelle = "Pêche, " .. option[2],
			lire = function()
				local valeur = Pe.Reglages()[nom]
				if type(valeur) == "boolean" then return valeur end
				return nil
			end,
			ecrire = regler and function(valeur) regler(nom, valeur) end,
		})
	end
	ajouter(liste, {
		cle = "peche:delai", libelle = "Pêche, délai avant de tout rendre",
		texte = function(valeur) return tostring(valeur) .. " s" end,
		lire = function()
			local valeur = Pe.Reglages().delai
			if type(valeur) == "number" then return valeur end
			return nil
		end,
		ecrire = fonction(Pe, "ReglerDelai"),
	})
end

local function chapitreEmotes(liste)
	local E, ER = ns.Emotes, ns.EmotesRegles
	if type(E) ~= "table" or type(ER) ~= "table" or not fonction(E, "Reglages") then return end
	ajouter(liste, {
		cle = "emotes:duree", libelle = "Émotes, durée de la proposition",
		texte = function(valeur) return tostring(valeur) .. " s" end,
		lire = function()
			local valeur = E.Reglages().duree
			if type(valeur) == "number" then return valeur end
			return nil
		end,
		ecrire = fonction(E, "ReglerDuree"),
	})
	local regler = fonction(E, "ReglerDeclencheur")
	for _, declencheur in ipairs(ER.declencheurs or {}) do
		local id = declencheur.id
		ajouter(liste, {
			cle = "emotes:declencheur:" .. id, libelle = "Émotes, proposer pour : " .. tostring(declencheur.libelle),
			lire = function()
				local declencheurs = E.Reglages().declencheurs
				if type(declencheurs) ~= "table" then return nil end
				return declencheurs[id] == true
			end,
			ecrire = regler and function(valeur) regler(id, valeur) end,
		})
	end
end

-- Construit une fois, au premier besoin (tous les fichiers sont alors chargés).
function P.Catalogue()
	if not catalogue then
		catalogue = {}
		chapitreModules(catalogue)
		chapitreCinema(catalogue)
		chapitreCarte(catalogue)
		chapitreSources(catalogue)
		chapitreTiroir(catalogue)
		chapitrePeche(catalogue)
		chapitreEmotes(catalogue)
	end
	return catalogue
end

-- La photo des réglages de maintenant. Lecture seule : rien n'est changé nulle part.
function P.Photo()
	local photo = {}
	for _, reglage in ipairs(P.Catalogue()) do
		local valeur = reglage.lire()
		if R.Simple(valeur) then photo[reglage.cle] = valeur end
	end
	return photo
end

---------------------------------------------------------------------------
-- Lire les profils (pour la page et la commande)
---------------------------------------------------------------------------
function P.Liste() return lireDonnees().liste end

function P.Trouver(nom) return R.Trouver(lireDonnees().liste, nom) end

-- Ce qu'appliquer cette photo changerait maintenant : différences, puis ce qui est laissé de côté.
-- `photoActuelle` : facultative, pour ne pas relire tous les réglages à chaque carte de la page.
function P.Differences(photo, photoActuelle)
	return R.Differences(photo, photoActuelle or P.Photo(), P.Catalogue())
end

-- { dernier = nom du profil appliqué en dernier (ou nil), modifie = les réglages ont changé
--   depuis, partiel = réglages qui n'avaient pas pu être changés, avant = { pour = , date = } ou nil,
--   attente = profil qui attend la fin du combat (ou nil) }.
function P.Etat(photoActuelle)
	local d = lireDonnees()
	local etat = { attente = enAttente }
	if d.dernier then
		etat.dernier = d.dernier.nom
		etat.partiel = tonumber(d.dernier.rates) or 0
		etat.modifie = R.Modifie(d.dernier.photo, photoActuelle or P.Photo())
	end
	if d.avant then etat.avant = { pour = d.avant.pour, date = d.avant.date } end
	return etat
end

---------------------------------------------------------------------------
-- Appliquer
---------------------------------------------------------------------------
-- Amène un par un les réglages qui diffèrent à la valeur de la photo. Après chaque écriture on
-- relit : seul ce qui a réellement pris compte. Renvoie : faits, ratés.
local function passer(photo, seulementModules)
	local faits, rates = 0, 0
	local differences = R.Differences(photo, P.Photo(), P.Catalogue())
	for _, difference in ipairs(differences) do
		local reglage = difference.reglage
		if (reglage.chapitre == "module") == seulementModules then
			local actuelle = reglage.lire()
			if actuelle == nil or not R.Acceptable(reglage, difference.a, actuelle) then
				rates = rates + 1
			elseif not R.Egal(actuelle, difference.a) then
				-- Une écriture qui lève une erreur ne doit pas laisser le profil à moitié appliqué sans
				-- le dire : l'erreur est remise à BugSack (CallErrorHandler, comme le noyau), le réglage
				-- est compté « raté », et les suivants sont appliqués.
				local voulue = difference.a
				local sansErreur = xpcall(function() reglage.ecrire(voulue) end, CallErrorHandler)
				if sansErreur and R.Egal(reglage.lire(), voulue) and (not reglage.pris or reglage.pris(voulue)) then
					faits = faits + 1
				else
					rates = rates + 1
				end
			end
		end
	end
	return faits, rates
end

-- Les modules d'abord, puis une nouvelle comparaison : un module qu'on vient d'activer rend
-- pilotables des réglages qui ne l'étaient pas (les trois réglages du jeu de la page Carte).
local function amener(photo)
	local faitsModules, ratesModules = passer(photo, true)
	local faits, rates = passer(photo, false)
	local _, ecartes = R.Differences(photo, P.Photo(), P.Catalogue())
	return faitsModules + faits, ratesModules + rates, ecartes
end

local function horodatage()
	return date("%d/%m/%Y à %H:%M")
end

local function appliquerMaintenant(profil)
	local d = lireDonnees()
	local avant = P.Photo()
	-- De quoi revenir en arrière : les réglages d'avant, et le profil qui était marqué. Écrit AVANT
	-- d'appliquer (une erreur en route laisse quand même de quoi revenir), puis gardé seulement si
	-- quelque chose a réellement bougé : un réglage changé sans atteindre la valeur du profil
	-- (valeur bornée, cran arrêté avant) compte aussi.
	local ancienAvant = d.avant
	d.avant = { photo = avant, pour = profil.nom, date = horodatage(), dernier = d.dernier }
	local faits, rates, ecartes = amener(profil.photo)
	if not R.Modifie(avant, P.Photo()) then d.avant = ancienAvant end
	d.dernier = { nom = profil.nom, photo = P.Photo(), rates = rates }
	local phrase = R.Bilan(profil.nom, faits, rates, ecartes)
	prevenir()
	return true, phrase
end

-- Applique le profil de ce nom. En combat : il attend la fin du combat (un seul à la fois, le
-- dernier demandé). Renvoie : appliqué tout de suite (true/false), puis la phrase pour le joueur.
function P.Appliquer(nom)
	if not ns.Actif(ID) then return false, "Les profils sont désactivés (page « Réglages et santé »)." end
	local _, profil = P.Trouver(nom)
	if not profil then return false, "Aucun profil ne s'appelle « " .. tostring(nom) .. " »." end
	if InCombatLockdown() then
		enAttente = profil.nom
		if not fileInscrite then
			fileInscrite = true
			ns.QuandPermis(function()
				fileInscrite = false
				local attendu = enAttente
				enAttente = nil
				if not attendu or not ns.Actif(ID) then
					prevenir()
					return
				end
				local _, phrase = P.Appliquer(attendu)
				ns.Dire(phrase)
			end)
		end
		prevenir()
		return false, "En combat : le profil « " .. profil.nom .. " » sera appliqué à la fin du combat."
	end
	return appliquerMaintenant(profil)
end

-- Le joueur change d'avis pendant le combat.
function P.AnnulerAttente()
	enAttente = nil
	prevenir()
end

-- « Revenir à mes réglages d'avant » : un seul niveau. Hors combat seulement.
function P.Revenir()
	if not ns.Actif(ID) then return false, "Les profils sont désactivés (page « Réglages et santé »)." end
	local d = lireDonnees()
	if not d.avant then return false, "Rien à annuler : aucun profil n'a changé tes réglages." end
	if InCombatLockdown() then return false, "En combat : réessaie après le combat." end
	local avant = d.avant
	local faits, rates, ecartes = amener(avant.photo)
	-- Tout n'a pas été remis (écriture refusée, addon pas chargé) : l'état d'avant est gardé, pour
	-- un nouvel essai ; il n'est oublié qu'une fois tout remis.
	local reste = rates > 0 or ecartes.illisibles > 0
	if not reste then d.avant = nil end
	d.dernier = type(avant.dernier) == "table" and avant.dernier or nil
	local phrase = "Réglages d'avant « " .. tostring(avant.pour) .. " » remis : " .. R.Pluriel(faits, "réglage") .. " changé" .. (faits > 1 and "s" or "") .. "."
	if rates > 0 then phrase = phrase .. " " .. R.Pluriel(rates, "réglage") .. " n'" .. (rates > 1 and "ont" or "a") .. " pas pu l'être." end
	if ecartes.illisibles > 0 then phrase = phrase .. " " .. R.LignesEcartes({ illisibles = ecartes.illisibles, inconnus = 0 })[1] end
	if reste then phrase = phrase .. " Tu pourras réessayer : « Revenir à mes réglages d'avant » reste disponible." end
	prevenir()
	return true, phrase
end

---------------------------------------------------------------------------
-- Créer, mettre à jour, renommer, supprimer (uniquement depuis un clic)
---------------------------------------------------------------------------
-- Un nouveau profil, photo des réglages actuels. Il devient « le dernier appliqué » : les
-- réglages du moment sont exactement les siens.
function P.Creer(nom, icone)
	local d = lireDonnees()
	local photo = P.Photo()
	local profil, raison = R.Creer(d.liste, nom, icone, photo)
	if not profil then return false, raison end
	d.dernier = { nom = profil.nom, photo = photo, rates = 0 }
	prevenir()
	return true, "Profil « " .. profil.nom .. " » créé avec tes réglages actuels (" .. R.Pluriel(R.Compter(photo), "réglage") .. ")."
end

function P.MettreAJour(nom)
	local d = lireDonnees()
	local _, profil = P.Trouver(nom)
	if not profil then return false, "Ce profil n'existe plus." end
	local photo = P.Photo()
	profil.photo = R.Fusionner(profil.photo, photo)
	d.dernier = { nom = profil.nom, photo = photo, rates = 0 }
	prevenir()
	return true, "Profil « " .. profil.nom .. " » mis à jour avec tes réglages actuels."
end

function P.Renommer(ancien, nouveau)
	local d = lireDonnees()
	local rang, profil = P.Trouver(ancien)
	if not profil then return false, "Ce profil n'existe plus." end
	local avant = profil.nom
	local nom, raison = R.Renommer(d.liste, rang, nouveau)
	if not nom then return false, raison end
	if d.dernier and d.dernier.nom == avant then d.dernier.nom = nom end
	if d.avant and d.avant.pour == avant then d.avant.pour = nom end
	if d.avant and type(d.avant.dernier) == "table" and d.avant.dernier.nom == avant then d.avant.dernier.nom = nom end
	if enAttente == avant then enAttente = nom end
	prevenir()
	return true, "« " .. avant .. " » s'appelle maintenant « " .. nom .. " »."
end

-- Supprime le profil. Les réglages actuels ne bougent pas.
function P.Supprimer(nom)
	local d = lireDonnees()
	local rang, profil = P.Trouver(nom)
	if not profil then return false, "Ce profil n'existe plus." end
	R.Supprimer(d.liste, rang)
	if d.dernier and d.dernier.nom == profil.nom then d.dernier = nil end
	if d.avant and type(d.avant.dernier) == "table" and d.avant.dernier.nom == profil.nom then d.avant.dernier = nil end
	if enAttente == profil.nom then enAttente = nil end
	prevenir()
	return true, "Profil « " .. profil.nom .. " » supprimé. Tes réglages n'ont pas changé."
end

function P.ChangerIcone(nom)
	local _, profil = P.Trouver(nom)
	if not profil then return nil end
	profil.icone = R.IconeSuivante(profil.icone)
	return profil.icone
end

-- Les exemples : proposés tant que le joueur n'a ni accepté ni refusé, et qu'il en manque.
function P.ExemplesAProposer()
	local d = lireDonnees()
	if d.exemples == true then return {} end
	return R.ExemplesManquants(d.liste)
end

-- Ce que chaque exemple à créer aurait de différent : { { nom, note, raisons = { ... } } }.
function P.ApercuExemples()
	local photo, apercu = P.Photo(), {}
	for _, exemple in ipairs(P.ExemplesAProposer()) do
		local _, raisons = R.Exemple(photo, exemple)
		apercu[#apercu + 1] = { nom = exemple.nom, note = exemple.note, raisons = raisons }
	end
	return apercu
end

-- Crée les exemples manquants : des copies des réglages actuels, avec leurs quelques différences.
-- Rien n'est appliqué : ce ne sont que des profils de plus dans la liste.
function P.CreerExemples()
	local d = lireDonnees()
	local photo, crees = P.Photo(), {}
	for _, exemple in ipairs(P.ExemplesAProposer()) do
		local profil = R.Creer(d.liste, exemple.nom, exemple.icone, (R.Exemple(photo, exemple)), exemple.note)
		if profil then crees[#crees + 1] = profil.nom end
	end
	d.exemples = true
	prevenir()
	if #crees == 0 then return false, "Aucun profil d'exemple à créer." end
	return true, "Profils créés : " .. table.concat(crees, ", ") .. ". Ils ne changent rien tant que tu ne cliques pas sur « Appliquer »."
end

function P.RefuserExemples()
	lireDonnees().exemples = true
	prevenir()
end

---------------------------------------------------------------------------
-- Module et commande
---------------------------------------------------------------------------
ns.Module({
	id = ID,
	titre = "Profils",
	description = "Un clic pour passer d'un ensemble de réglages à un autre (balade, donjon, pêche) : modules de zant, mode cinéma, carte et minimap, infobulles et sacs, tiroir, pêche, émotes. Rien ne change sans un clic sur « Appliquer » ou la commande /zant profil ; jamais en combat ; « Revenir à mes réglages d'avant » annule le dernier profil appliqué.",
	icone = "Interface\\Icons\\inv_chest_cloth_17", -- Blizzard_Collections/Classic/Blizzard_Wardrobe.lua:122
	activer = function()
		lireDonnees()
		return true
	end,
	desactiver = function()
		enAttente = nil
	end,
})

-- /zant profil <nom> : applique. /zant profil : la liste. /zant profil retour : réglages d'avant.
ns.Commande("profil", function(suite)
	local nom = strtrim(suite or "")
	if not ns.Actif(ID) then
		ns.Dire("profils : le module est désactivé (page « Réglages et santé »).")
		return
	end
	if nom == "" then
		local noms = {}
		for _, profil in ipairs(P.Liste()) do noms[#noms + 1] = profil.nom end
		if #noms == 0 then
			ns.Dire("profils : aucun profil pour l'instant. Ils se créent dans la page « Profils » de /zant.")
		else
			ns.Dire("profils : " .. table.concat(noms, ", ") .. ". Pour en appliquer un : /zant profil " .. noms[1])
		end
		return
	end
	-- Le mot réservé d'abord : sinon un profil « Retour au calme » serait appliqué à sa place
	-- (P.Trouver accepte un début de nom).
	if R.CleNom(nom) == R.RETOUR then
		local _, phrase = P.Revenir()
		ns.Dire(phrase)
		return
	end
	local _, phrase = P.Appliquer(nom)
	ns.Dire(phrase)
end, "/zant profil <nom> : applique un profil de réglages (/zant profil : la liste ; /zant profil retour : mes réglages d'avant)")
