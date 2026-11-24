-- zant, règles du mode cinéma (module Situations) : logique pure, aucun appel au jeu. Essayée
-- hors jeu par outils/essais/essai-situations.lua. Situations.lua lit le jeu et applique ces règles.
--
-- Une situation = une condition sur le contexte, une priorité, des effets cochés dans les
-- réglages. Une seule situation active à la fois : la plus prioritaire. La marche automatique
-- (« voyage ») est le cœur du mode cinéma ; « absent » et « repos » restent en option.
--
-- Ce qui suspend tout : le combat, la mort, et la pause qui suit un combat (le délai de reprise).
--
-- Le raccourci (/zant cinema) montre ou cache le mode cinéma « à la main », partout :
--  * un mode posé à la main (etat.main) tient jusqu'à l'appui suivant, que la marche
--    automatique commence ou finisse entre-temps ; le combat le suspend, il reprend après ;
--  * un appui pour cacher pendant une situation automatique (la marche, l'absence...) la
--    congédie : elle ne revient pas tant qu'elle dure, puis tout repart comme avant.
-- C'est le raccourci qui décide (retour du test 0.5.0). La marche automatique ne lance le mode
-- seule que si « voyage » est activée dans les réglages (« Se lancer tout seul avec la marche
-- automatique », dans les réglages avancés, sur « non » au départ) ; de même pour « absent ».
-- Ces options sur « non » et le raccourci non pressé : rien ne se pose, jamais. L'ancien
-- interrupteur général (reglages.cinema) n'est plus lu ; le champ reste pour ne pas changer la
-- forme des réglages.
--
-- Ce qui reste visible quand l'interface est effacée : reglages.visible[élément] vaut
-- « toujours », « survol » ou « jamais » (R.ELEMENTS, R.ChoixElement, R.ReglerVisible).
-- L'infobulle du jeu n'en fait pas partie (elle n'apparaît que sous la souris) : un simple
-- Oui / Non, reglages.infobulle (R.Infobulle).
--
-- La vue de repos (seconde vue mémorisée) : mode cinéma allumé, la caméra la rejoint quand un
-- des déclencheurs choisis par Virgile devient vrai (noté absent, immobile depuis N secondes,
-- zone de repos), et revient à la première vue quand plus aucun ne l'est (R.ReposDeclenche,
-- R.ReposVoulu). Mode éteint, rien.
--
-- contexte : { combat, mort, pause, marcheAuto, repos, absent, monture, immobile = bool,
--              forme = nombre, essai = id d'une situation essayée depuis la page, ou nil }
-- reglages : voir R.Defauts
-- etat     : { active = id ou nil, congediee = id ou nil, main = true ou nil,
--              effets = { [effet] = true } }
local _, ns = ...

local R = {}
ns.SituationsRegles = R

-- Dans l'ordre où ils sont posés, et affichés dans la page.
R.EFFETS = {
	{ id = "voile", libelle = "Interface effacée" },
	{ id = "vue", libelle = "Vue mémorisée" },
	{ id = "epaule", libelle = "Caméra d'épaule" },
	{ id = "zoom", libelle = "Zoom" },
}

-- Distance de caméra de l'effet « zoom », en mètres.
R.DISTANCE_DEFAUT, R.DISTANCE_MIN, R.DISTANCE_MAX = 10, 2, 39
-- Secondes entre la fin d'un combat et la reprise du mode cinéma.
R.DELAI_DEFAUT, R.DELAI_MIN, R.DELAI_MAX = 15, 0, 120
-- Hauteur de chaque bande noire, en centièmes de la hauteur de l'écran (0 : pas de bandes).
R.BANDES_DEFAUT, R.BANDES_MIN, R.BANDES_MAX = 5, 0, 15
-- Secondes pendant lesquelles le chat reste affiché après un message ou une saisie.
R.CHAT_DEFAUT, R.CHAT_MIN, R.CHAT_MAX = 8, 2, 60
-- Secondes sans bouger avant de rejoindre la vue de repos (déclencheur « immobile »).
R.IMMOBILE_DEFAUT, R.IMMOBILE_MIN, R.IMMOBILE_MAX = 30, 5, 600

-- Ce qui fait rejoindre la vue de repos, dans l'ordre de la page. `reglage` : le Oui / Non des
-- réglages ; `contexte` : le champ du contexte qui dit si c'est vrai en ce moment.
R.DECLENCHEURS_REPOS = {
	{ id = "absent", reglage = "reposAbsent", contexte = "absent", defaut = true },
	{ id = "immobile", reglage = "reposImmobile", contexte = "immobile", defaut = false },
	{ id = "zone", reglage = "reposZone", contexte = "repos", defaut = false },
}

-- Le mode posé à la main : pas une situation des réglages, mais il en tient lieu dans
-- etat.active. Ses effets sont ceux de la marche automatique (le haut de la page).
R.MAIN, R.PRINCIPALE = "main", "voyage"

-- ANCIEN réglage (0.4.2 à 0.5.0) : ce qui réapparaissait au survol, coché ou non. Remplacé par
-- R.ELEMENTS et reglages.visible ; le champ reglages.survol reste dans les réglages (rien n'est
-- perdu) mais n'est plus lu après la migration 2.
R.SURVOLS = {
	{ id = "chat", libelle = "Le chat", defaut = true },
	{ id = "minimap", libelle = "La minimap", defaut = false },
	{ id = "barres", libelle = "Les barres d'action", defaut = false },
	{ id = "joueur", libelle = "Mon portrait et celui de ma cible", defaut = false },
	{ id = "quetes", libelle = "Le suivi des quêtes", defaut = false },
	{ id = "sacs", libelle = "Les sacs et le micro-menu", defaut = false },
}
-- Secondes pendant lesquelles un élément survolé reste affiché une fois la souris partie.
R.SURVOL_DUREE = 1.5

-- Ce qui reste visible quand l'interface est effacée : pour chaque élément, un choix à trois
-- positions (reglages.visible[id]). Dans l'ordre des boutons de la page.
R.TOUJOURS, R.SURVOL, R.JAMAIS = "toujours", "survol", "jamais"
R.CHOIX_VISIBLE = {
	{ valeur = "toujours", texte = "Toujours" },
	{ valeur = "survol", texte = "Au survol" },
	{ valeur = "jamais", texte = "Jamais" },
}
-- Les éléments, dans l'ordre de la page. `ancien` : la case de reglages.survol dont il hérite à
-- la migration 2. Les cadres du jeu et des addons sont nommés dans Situations.lua.
R.ELEMENTS = {
	{ id = "chat", libelle = "Le chat", defaut = "survol", ancien = "chat" },
	{ id = "minimap", libelle = "La minimap", defaut = "jamais", ancien = "minimap" },
	{ id = "barres", libelle = "Les barres d'action", defaut = "jamais", ancien = "barres" },
	{ id = "joueur", libelle = "Mon portrait", defaut = "jamais", ancien = "joueur" },
	{ id = "cible", libelle = "Le portrait de ma cible", defaut = "jamais", ancien = "joueur" },
	{ id = "auras", libelle = "Mes buffs et débuffs", defaut = "jamais" },
	{ id = "quetes", libelle = "Le suivi des quêtes", defaut = "jamais", ancien = "quetes" },
	{ id = "sacs", libelle = "Les sacs et le micro-menu", defaut = "jamais", ancien = "sacs" },
	{ id = "experience", libelle = "La barre d'expérience et de réputation", defaut = "jamais" },
	{ id = "tiroir", libelle = "Le bouton du tiroir de zant", defaut = "jamais" },
}
-- Ce qui ne se lance plus tout seul depuis la migration 2 (retour du test 0.5.0 : « c'est le
-- raccourci qui décide »). Le repos était déjà sur « non ».
R.AUTOMATIQUES_COUPEES = { "voyage", "absent" }
-- Numéro de la dernière migration des réglages (voir R.Migrer).
R.MIGRATION = 2

-- Numéros de canal de zone (7e argument de CHAT_MSG_CHANNEL). 1 = Général : constaté dans
-- LayerSwap.lua:10-11 (0 = canal personnalisé). 2 = Commerce : NON PROUVÉ hors jeu.
R.CANAL_GENERAL, R.CANAL_COMMERCE = 1, 2

-- Les familles de messages qui peuvent faire réapparaître le chat. `canal` : la famille dépend
-- du numéro de canal de zone, pas seulement de l'événement.
R.FAMILLES_CHAT = {
	{ id = "chuchotement", libelle = "Chuchotements", defaut = true, evenements = { "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER" } },
	{ id = "groupe", libelle = "Groupe et raid", defaut = true, evenements = {
		"CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
		"CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" } },
	{ id = "guilde", libelle = "Guilde", defaut = true, evenements = { "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER" } },
	{ id = "dire", libelle = "Dire et crier", defaut = true, evenements = { "CHAT_MSG_SAY", "CHAT_MSG_YELL" } },
	{ id = "emotes", libelle = "Émotes des joueurs", defaut = false, evenements = { "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE" } },
	{ id = "general", libelle = "Canal Général", defaut = false, canal = true },
	{ id = "commerce", libelle = "Canal Commerce", defaut = false, canal = true },
	{ id = "canaux", libelle = "Autres canaux", defaut = false, canal = true },
	{ id = "pnj", libelle = "Personnages non joueurs", defaut = false, evenements = {
		"CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE", "CHAT_MSG_MONSTER_WHISPER",
		"CHAT_MSG_MONSTER_PARTY", "CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_RAID_BOSS_WHISPER" } },
	{ id = "butin", libelle = "Butin et argent", defaut = false, evenements = { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_CURRENCY" } },
	{ id = "systeme", libelle = "Système, expérience, réputation", defaut = false, evenements = {
		"CHAT_MSG_SYSTEM", "CHAT_MSG_SKILL", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_COMBAT_FACTION_CHANGE", "CHAT_MSG_COMBAT_HONOR_GAIN" } },
}

-- Ce qui reste visible quand la minimap est cachée par le mode cinéma : la flèche du personnage
-- (dessinée par le jeu sur la minimap), la flèche de guidage vers l'objectif (le cadre d'un
-- autre addon), les deux, ou rien. « personnage » est ce qui se passait avant ce réglage.
R.FLECHES = {
	{ id = "personnage", libelle = "Mon personnage", personnage = true, objectif = false },
	{ id = "objectif", libelle = "Mon objectif", personnage = false, objectif = true },
	{ id = "deux", libelle = "Les deux", personnage = true, objectif = true },
	{ id = "aucune", libelle = "Aucune", personnage = false, objectif = false },
}
R.FLECHES_DEFAUT = "personnage"

-- Un choix de flèches acceptable, quoi qu'on lui donne.
function R.Fleches(valeur)
	for _, choix in ipairs(R.FLECHES) do
		if choix.id == valeur then return valeur end
	end
	return R.FLECHES_DEFAUT
end

-- Ce qu'il faut garder visible pendant que l'interface est effacée : { personnage = , objectif = }.
-- Minimap affichée en entier : la flèche du personnage en fait partie, on ne la cache pas.
function R.FlechesVoulues(reglages)
	local id = R.Fleches(reglages.fleches)
	local entiere = reglages.minimap == true or R.ChoixElement(reglages, "minimap") == R.TOUJOURS
	for _, choix in ipairs(R.FLECHES) do
		if choix.id == id then
			return { personnage = choix.personnage or entiere, objectif = choix.objectif }
		end
	end
end

---------------------------------------------------------------------------
-- Ce qui reste visible : « toujours », « survol » ou « jamais », élément par élément
---------------------------------------------------------------------------
function R.Element(id)
	for _, element in ipairs(R.ELEMENTS) do
		if element.id == id then return element end
	end
	return nil
end

-- Un choix acceptable, quoi qu'on lui donne (`defaut` : « jamais » si rien n'est précisé).
function R.Choix(valeur, defaut)
	for _, choix in ipairs(R.CHOIX_VISIBLE) do
		if choix.valeur == valeur then return valeur end
	end
	return defaut or R.JAMAIS
end

-- Le choix en cours pour un élément ; réglages incomplets ou élément inconnu tolérés.
function R.ChoixElement(reglages, id)
	local element = R.Element(id)
	if not element then return R.JAMAIS end
	local visible = reglages.visible
	return R.Choix(type(visible) == "table" and visible[id] or nil, element.defaut)
end

-- Remet reglages.visible d'aplomb : une table, un choix valable par élément. Rien d'autre n'est
-- touché (une clé inconnue, laissée par une version plus récente, reste en place).
function R.Visibles(reglages)
	if type(reglages.visible) ~= "table" then reglages.visible = {} end
	for _, element in ipairs(R.ELEMENTS) do
		reglages.visible[element.id] = R.Choix(reglages.visible[element.id], element.defaut)
	end
	-- L'ancien champ suit, pour ce qui le lirait encore.
	reglages.minimap = reglages.visible.minimap == R.TOUJOURS
	return reglages.visible
end

-- Enregistre un choix. Renvoie le choix retenu, ou nil si l'élément n'existe pas.
-- Pour la minimap, on retient aussi le dernier choix qui n'était pas « toujours » : c'est là
-- que son raccourci la ramène.
function R.ReglerVisible(reglages, id, choix)
	local element = R.Element(id)
	if not element then return nil end
	R.Visibles(reglages)
	choix = R.Choix(choix, element.defaut)
	reglages.visible[id] = choix
	if id == "minimap" then
		if choix ~= R.TOUJOURS then reglages.minimapAvant = choix end
		reglages.minimap = choix == R.TOUJOURS
	end
	return choix
end

-- Le raccourci de la minimap : il la fait passer sur « toujours », et l'appui suivant la remet
-- comme elle était avant (« au survol » ou « jamais »). `montrer` nil : bascule.
-- Renvoie le choix retenu.
function R.BasculerMinimap(reglages, montrer)
	if montrer == nil then montrer = R.ChoixElement(reglages, "minimap") ~= R.TOUJOURS end
	if montrer then return R.ReglerVisible(reglages, "minimap", R.TOUJOURS) end
	local avant = R.Choix(reglages.minimapAvant, R.JAMAIS)
	if avant == R.TOUJOURS then avant = R.JAMAIS end
	return R.ReglerVisible(reglages, "minimap", avant)
end

-- L'infobulle au passage de la souris : Oui tant que Virgile n'a pas dit Non (un réglage absent,
-- venu d'une version plus ancienne, ou illisible vaut Oui : pas de migration nécessaire).
function R.Infobulle(reglages)
	return reglages.infobulle ~= false
end

-- « Remettre ma vue quand je lance la course automatique » : Oui tant que Virgile n'a pas dit
-- Non (réglage absent, venu d'une version plus ancienne, ou illisible : Oui, sans migration).
function R.VueCourse(reglages)
	return reglages.vueCourse ~= false
end

-- La course automatique vient de démarrer : faut-il ramener la caméra à la vue mémorisée ?
-- Oui seulement si l'option le veut, qu'une vue est mémorisée, et que le mode cinéma tient en
-- ce moment l'effet « vue » (donc mode allumé, ni combat, ni mort, ni pause d'après combat, et
-- « ma vue » sur Oui). Mode éteint : etat.effets est vide, donc jamais.
function R.RetourVue(etat, reglages)
	if not R.VueCourse(reglages) or reglages.vueMemorisee ~= true then return false end
	return etat.active ~= nil and type(etat.effets) == "table" and etat.effets.vue == true
end

---------------------------------------------------------------------------
-- La vue de repos
---------------------------------------------------------------------------
-- Ce déclencheur est-il sur Oui ? Réglage absent (venu d'une version plus ancienne) ou
-- illisible : sa valeur de départ, sans migration.
function R.ReposActif(reglages, id)
	for _, declencheur in ipairs(R.DECLENCHEURS_REPOS) do
		if declencheur.id == id then
			local valeur = reglages[declencheur.reglage]
			if type(valeur) ~= "boolean" then return declencheur.defaut end
			return valeur
		end
	end
	return false
end

-- Le premier déclencheur sur Oui qui est vrai en ce moment (son id), ou nil. Ne regarde ni le
-- mode cinéma ni la vue : seulement « Virgile est-il au repos, au sens qu'il a choisi ? ».
function R.ReposDeclenche(contexte, reglages)
	for _, declencheur in ipairs(R.DECLENCHEURS_REPOS) do
		if contexte[declencheur.contexte] == true and R.ReposActif(reglages, declencheur.id) then return declencheur.id end
	end
	return nil
end

-- La caméra doit-elle être à la vue de repos ? Oui seulement si une vue de repos est mémorisée,
-- que le mode cinéma est allumé pour de bon (ni combat, ni mort, ni pause d'après combat : alors
-- etat.active est nil), hors d'un essai de 5 secondes, et qu'un déclencheur est vrai.
function R.ReposVoulu(etat, contexte, reglages)
	if reglages.vueReposMemorisee ~= true or etat.active == nil or contexte.essai ~= nil then return false end
	return R.ReposDeclenche(contexte, reglages) ~= nil
end

-- Faut-il compter les secondes d'immobilité ? Seulement si cela peut servir : déclencheur sur
-- Oui, vue de repos mémorisée, mode cinéma allumé.
function R.ImmobileUtile(etat, reglages)
	return reglages.vueReposMemorisee == true and reglages.reposImmobile == true and etat.active ~= nil
end

-- Le congé enregistré d'une séance à l'autre (voir Situations.lua, « Le congé survit ») : un id
-- de situation connu, ou nil.
function R.CongeConnu(id)
	if type(id) ~= "string" then return nil end
	for _, situation in ipairs(R.situations) do
		if situation.id == id then return id end
	end
	return nil
end

local EVENEMENT_CANAL = "CHAT_MSG_CHANNEL"
local familleParEvenement = {}
for _, famille in ipairs(R.FAMILLES_CHAT) do
	for _, evenement in ipairs(famille.evenements or {}) do familleParEvenement[evenement] = famille.id end
end

-- Tous les événements de chat à écouter (une liste neuve à chaque appel).
function R.EvenementsChat()
	local liste = { EVENEMENT_CANAL }
	for _, famille in ipairs(R.FAMILLES_CHAT) do
		for _, evenement in ipairs(famille.evenements or {}) do liste[#liste + 1] = evenement end
	end
	return liste
end

-- La famille d'un message, ou nil s'il n'en a pas. `canalZone` : pour CHAT_MSG_CHANNEL seulement ;
-- illisible (nil ou pas un nombre) : « autres canaux ».
function R.FamilleChat(evenement, canalZone)
	if evenement == EVENEMENT_CANAL then
		if canalZone == R.CANAL_GENERAL then return "general" end
		if canalZone == R.CANAL_COMMERCE then return "commerce" end
		return "canaux"
	end
	return familleParEvenement[evenement]
end

-- Ce message doit-il faire réapparaître le chat ?
function R.ChatDeclenche(evenement, canalZone, reglages)
	local famille = R.FamilleChat(evenement, canalZone)
	local chat = reglages.chat
	if not famille or type(chat) ~= "table" or type(chat.familles) ~= "table" then return false end
	return chat.familles[famille] == true
end

-- De la plus prioritaire à la moins prioritaire.
R.situations = {
	{
		id = "absent", titre = "Absent", priorite = 30,
		description = "Tu es noté absent (AFK).",
		condition = function(contexte) return contexte.absent == true end,
		-- Sur « non » au départ depuis la 0.5.1 : mode cinéma éteint, rien ne se passe.
		defauts = { active = false, effets = { voile = true, vue = false, epaule = false, zoom = false } },
	},
	{
		id = "voyage", titre = "Marche automatique", priorite = 20,
		description = "Le cœur du mode cinéma : la marche automatique est lancée.",
		condition = function(contexte) return contexte.marcheAuto == true end,
		-- La caméra d'épaule est décochée au départ depuis la 0.4.2 (retour du test 0.4.1).
		-- « Se lancer tout seul » est sur « non » au départ depuis la 0.5.1 (retour du test 0.5.0).
		defauts = { active = false, effets = { voile = true, vue = true, epaule = false, zoom = false } },
	},
	{
		id = "repos", titre = "Repos", priorite = 10,
		description = "Tu es en ville ou dans une auberge.",
		condition = function(contexte) return contexte.repos == true end,
		defauts = { active = false, effets = { voile = false, vue = false, epaule = false, zoom = true } },
	},
}

function R.Situation(id)
	for _, situation in ipairs(R.situations) do
		if situation.id == id then return situation end
	end
	return nil
end

-- Réglages de départ (une table neuve à chaque appel).
function R.Defauts()
	local defauts = {
		cinema = true,                 -- ancien interrupteur général : plus lu depuis la 0.4.2
		migration = 0,                 -- dernière migration faite (R.Migrer) ; 0 : réglages d'avant
		survol = {},                   -- ANCIEN (R.SURVOLS) : plus lu après la migration 2
		visible = {},                  -- ce qui reste visible : « toujours », « survol », « jamais » (R.ELEMENTS)
		minimapAvant = R.JAMAIS,       -- où le raccourci de la minimap la ramène (« survol » ou « jamais »)
		infobulle = true,              -- l'infobulle du jeu se voit quand la souris passe sur le décor (R.Infobulle)
		delaiCombat = R.DELAI_DEFAUT,
		bandes = R.BANDES_DEFAUT,
		minimap = false,               -- ANCIEN : suit visible.minimap == « toujours » (R.Visibles)
		fleches = R.FLECHES_DEFAUT,    -- minimap cachée : quelles flèches restent visibles (R.FLECHES)
		clicRend = true,               -- un clic sur un élément d'interface invisible rend l'interface
		vueMemorisee = false,          -- Virgile a cliqué « Mémoriser la vue actuelle »
		cameraLibre = true,            -- vue en place : le jeu ne ramène plus la caméra de lui-même
		vueCourse = true,              -- mode allumé : la course automatique qui démarre ramène la vue (R.VueCourse)
		vueReposMemorisee = false,     -- Virgile a cliqué « Mémoriser ma vue de repos »
		reposAbsent = true,            -- vue de repos quand il est noté absent (R.DECLENCHEURS_REPOS)
		reposImmobile = false,         -- vue de repos quand il ne bouge plus depuis reposDelai secondes
		reposDelai = R.IMMOBILE_DEFAUT,
		reposZone = false,             -- vue de repos dans une zone de repos (auberge, ville)
		accordCamera = false,
		distanceZoom = R.DISTANCE_DEFAUT,
		chat = { duree = R.CHAT_DEFAUT, familles = {} },
		situations = {},
	}
	for _, famille in ipairs(R.FAMILLES_CHAT) do defauts.chat.familles[famille.id] = famille.defaut end
	for _, survol in ipairs(R.SURVOLS) do defauts.survol[survol.id] = survol.defaut end
	for _, element in ipairs(R.ELEMENTS) do defauts.visible[element.id] = element.defaut end
	for _, situation in ipairs(R.situations) do
		local effets = {}
		for effet, coche in pairs(situation.defauts.effets) do effets[effet] = coche end
		defauts.situations[situation.id] = { active = situation.defauts.active, effets = effets }
	end
	return defauts
end

-- Mise à niveau, chaque étape une seule fois, de réglages enregistrés par une version plus
-- ancienne. Renvoie true si une étape a été faite.
-- Migration 1 (0.4.2) : la caméra d'épaule passe à « non » partout ; Virgile n'en veut plus par
-- défaut, et peut la recocher dans les réglages avancés.
-- Migration 2 (0.5.1, retour du test 0.5.0) :
--  * plus rien ne se lance tout seul : « marche automatique » et « absent » passent à « non »
--    (R.AUTOMATIQUES_COUPEES) ; Virgile peut les remettre dans les réglages avancés ;
--  * les cases « au survol » deviennent des choix à trois positions : coché → « survol »,
--    décoché → « jamais » ; « minimap affichée » → « toujours » (et le raccourci de la minimap
--    la ramènera à son ancienne case) ; les éléments nouveaux prennent leur valeur de départ.
--    reglages.survol et reglages.fleches ne sont pas modifiés.
function R.Migrer(reglages)
	local faite = tonumber(reglages.migration) or 0
	if faite >= R.MIGRATION then return false end
	local situations = type(reglages.situations) == "table" and reglages.situations or {}
	if faite < 1 then
		for _, choix in pairs(situations) do
			if type(choix) == "table" and type(choix.effets) == "table" then choix.effets.epaule = false end
		end
	end
	if faite < 2 then
		for _, id in ipairs(R.AUTOMATIQUES_COUPEES) do
			if type(situations[id]) == "table" then situations[id].active = false end
		end
		if type(reglages.visible) ~= "table" then reglages.visible = {} end
		local anciens = type(reglages.survol) == "table" and reglages.survol or {}
		for _, element in ipairs(R.ELEMENTS) do
			local ancien = element.ancien and anciens[element.ancien]
			if type(ancien) == "boolean" then
				reglages.visible[element.id] = ancien and R.SURVOL or R.JAMAIS
			else
				reglages.visible[element.id] = R.Choix(reglages.visible[element.id], element.defaut)
			end
		end
		reglages.minimapAvant = reglages.visible.minimap
		if reglages.minimap == true then reglages.visible.minimap = R.TOUJOURS end
	end
	reglages.migration = R.MIGRATION
	return true
end

local function borner(valeur, defaut, mini, maxi)
	valeur = tonumber(valeur) or defaut
	valeur = math.floor(valeur + 0.5)
	return math.max(mini, math.min(maxi, valeur))
end

-- Des valeurs acceptables, quoi qu'on leur donne.
function R.Distance(valeur) return borner(valeur, R.DISTANCE_DEFAUT, R.DISTANCE_MIN, R.DISTANCE_MAX) end
function R.Delai(valeur) return borner(valeur, R.DELAI_DEFAUT, R.DELAI_MIN, R.DELAI_MAX) end
function R.Bandes(valeur) return borner(valeur, R.BANDES_DEFAUT, R.BANDES_MIN, R.BANDES_MAX) end
function R.DureeChat(valeur) return borner(valeur, R.CHAT_DEFAUT, R.CHAT_MIN, R.CHAT_MAX) end
function R.DelaiImmobile(valeur) return borner(valeur, R.IMMOBILE_DEFAUT, R.IMMOBILE_MIN, R.IMMOBILE_MAX) end

-- "combat", "mort", "pause" (le délai après un combat), ou nil : ce qui suspend tout.
function R.Suspendu(contexte)
	if contexte.combat then return "combat" end
	if contexte.mort then return "mort" end
	if contexte.pause then return "pause" end
	return nil
end

-- La situation est activée dans les réglages et sa condition est vraie (sans regarder le
-- combat ni l'interrupteur général).
function R.Remplie(id, contexte, reglages)
	local situation = R.Situation(id)
	local choix = reglages.situations[id]
	if not situation or not choix or choix.active ~= true then return false end
	return situation.condition(contexte) == true
end

-- La situation remplie la plus prioritaire, sans regarder le combat, l'essai ni le congé.
function R.Candidate(contexte, reglages)
	local meilleure
	for _, situation in ipairs(R.situations) do
		if R.Remplie(situation.id, contexte, reglages) and (not meilleure or situation.priorite > meilleure.priorite) then
			meilleure = situation
		end
	end
	return meilleure and meilleure.id or nil
end

-- La situation qui doit être active maintenant (R.MAIN pour le mode posé à la main), ou nil.
-- `congediee` : situation renvoyée par un retour forcé ou par un appui pour cacher ; elle ne
-- revient pas tant qu'elle dure. `main` : le mode a été posé à la main.
function R.Gagnante(contexte, reglages, congediee, main)
	local suspendu = R.Suspendu(contexte)
	if suspendu == "combat" or suspendu == "mort" then return nil end
	-- L'essai demandé depuis la page passe avant la pause.
	if contexte.essai and R.Situation(contexte.essai) then return contexte.essai end
	if suspendu then return nil end
	if main == true then return R.MAIN end
	local candidate = R.Candidate(contexte, reglages)
	if candidate and candidate == congediee then return nil end
	return candidate
end

-- Le mode cinéma est-il voulu en ce moment ? Vrai aussi quand le combat, la mort ou la pause
-- le suspendent : il reprendra. C'est ce que montre le gros interrupteur de la page.
function R.Pose(etat, contexte, reglages)
	if etat.main == true then return true end
	local candidate = R.Candidate(contexte, reglages)
	return candidate ~= nil and candidate ~= etat.congediee
end

-- Un appui sur le raccourci : montrer si le mode n'est pas posé, cacher s'il l'est.
-- Renvoie la nouvelle valeur de `main`, le nouveau congé, et true si le mode est maintenant voulu.
--  * cacher : le mode à la main tombe, et la situation automatique en cours (s'il y en a une)
--    est congédiée, donc cachée jusqu'à ce qu'elle cesse d'elle-même ;
--  * montrer : le mode est posé à la main et tout congé est levé.
function R.Appui(etat, contexte, reglages)
	if R.Pose(etat, contexte, reglages) then
		return nil, R.Candidate(contexte, reglages), false
	end
	return true, nil, true
end

-- Les effets à tenir pour une situation : { [effet] = true }.
--  * la caméra d'épaule ne compte que si l'accord a été donné ;
--  * la vue mémorisée ne compte que si une vue a été mémorisée ;
--  * la vue mémorisée porte déjà sa distance : avec elle, le zoom ne compte pas.
function R.EffetsVoulus(id, reglages)
	local voulus = {}
	if id == R.MAIN then id = R.PRINCIPALE end
	local choix = id and reglages.situations[id]
	if not choix then return voulus end
	for _, effet in ipairs(R.EFFETS) do
		if choix.effets[effet.id] == true then voulus[effet.id] = true end
	end
	if reglages.accordCamera ~= true then voulus.epaule = nil end
	if reglages.vueMemorisee ~= true then voulus.vue = nil end
	if voulus.vue then voulus.zoom = nil end
	return voulus
end

-- Le cœur : de l'état actuel au nouvel état.
-- Renvoie le nouvel état, la liste des effets à poser et celle des effets à retirer.
-- Un effet commun à l'ancienne et à la nouvelle situation n'est ni retiré ni reposé.
function R.Resoudre(etat, contexte, reglages)
	local congediee = etat.congediee
	-- Le congé tombe quand la situation congédiée cesse d'elle-même.
	if congediee and not R.Remplie(congediee, contexte, reglages) then congediee = nil end
	local main = etat.main == true or nil
	local active = R.Gagnante(contexte, reglages, congediee, main)
	local voulus = R.EffetsVoulus(active, reglages)
	local aPoser, aRetirer = {}, {}
	for _, effet in ipairs(R.EFFETS) do
		local tenu = etat.effets[effet.id] == true
		if voulus[effet.id] and not tenu then
			aPoser[#aPoser + 1] = effet.id
		elseif tenu and not voulus[effet.id] then
			aRetirer[#aRetirer + 1] = effet.id
		end
	end
	return { active = active, congediee = congediee, main = main, effets = voulus }, aPoser, aRetirer
end

-- La ligne à écrire en mode debug quand on passe de l'état `avant` à l'état `apres`, ou nil si
-- rien n'a réellement changé (même situation, même congé). Jamais « nil » : « aucune ».
function R.LigneJournal(avant, apres)
	if avant.active == apres.active and avant.congediee == apres.congediee then return nil end
	return "situations : " .. (apres.active or "aucune")
		.. (apres.congediee and (" (congédiée : " .. apres.congediee .. ")") or "")
end
