-- zant, module Chronique : enregistre l'aventure du personnage. D'origine : niveaux, morts,
-- instances, boss, butin rare ou mieux, temps par zone, relevés de session. Ajoutés (version 2) :
-- première visite d'une région ou d'un donjon, lieux découverts, hauts faits, paliers de métier,
-- quêtes notables, premier groupe avec un joueur, captures d'écran, notes du joueur.
-- La page « Chronique » lit ZantCharDB.chronique. Format : voir ChroniqueJournal.lua.
-- Aucun minuteur permanent : tout vient des événements. Rien n'est modifié dans le jeu.
--
-- Les fonctions du jeu propres aux ajouts sont appelées par leur nom (`appeler`) : absente sur ce
-- client, la sorte de moment correspondante ne s'enregistre pas, sans erreur.
local _, ns = ...

local J = ns.ChroniqueJournal

local ID = "chronique"
local MAX_SESSIONS = 500
local DELAI_CAPTURE = 1.5   -- secondes après le moment, le temps que l'annonce du jeu s'affiche
local ATTENTE_CAPTURE = 20  -- secondes pendant lesquelles une capture réussie est comptée comme automatique
local DOUBLON_LIEU = 10     -- secondes : le même lieu annoncé par deux événements ne compte qu'une fois

local DEFAUTS = {
	plafond = J.PLAFOND_DEFAUT,
	capture = false,
	entrees = {},
	zones = {},
	sessions = {},
	compteurs = { morts = 0, boss = 0 },
}

-- Compétences qui ne sont pas des métiers : armes (Blizzard_UIPanels_Game/Camelot/SkillsFrame.lua:11-28)
-- et défense (:34). Les compétences de classe sont écartées par leur catégorie, 7 (:30-32).
local PAS_UN_METIER = {
	[43] = true, [44] = true, [45] = true, [46] = true, [54] = true, [55] = true, [136] = true, [160] = true,
	[172] = true, [173] = true, [176] = true, [226] = true, [228] = true, [229] = true, [162] = true, [3014] = true,
	[95] = true,
}
local CATEGORIE_DE_CLASSE = 7
-- Enum.QuestTag (QuestLogDocumentation.lua:1507-1510).
local GENRES_QUETE = { [1] = "groupe", [62] = "raid", [81] = "donjon" }

local donnees      -- ZantCharDB.chronique, posé à l'activation
local session      -- session en cours (dernier élément de donnees.sessions), nil si fermée
local dernier      -- dernier relevé sûr de la session en cours : { cuivre, niveau, xp }
local enSortie     -- vrai entre PLAYER_LEAVING_WORLD et PLAYER_ENTERING_WORLD : on ne relève plus rien
local zoneCourante -- zone dont on compte le temps, nil si inconnue
local depuis       -- heure serveur du dernier pointage de zone
local guidJoueur
local motifsButin = {}      -- lignes « vous recevez le butin », dans la langue du client
local motifsDecouverte = {} -- lignes « lieu découvert », dans la langue du client
local attenteCapture        -- { t = , entree = } : une capture automatique vient d'être demandée
local dernierLieu, heureLieu

-- Une valeur secrète ne se compare pas, ne se concatène pas, ne s'analyse pas.
local function lisible(valeur)
	-- Le test de secret d'abord : comparer une valeur secrète, même à nil, peut lever une erreur.
	if issecretvalue(valeur) then return false end
	return valeur ~= nil
end

local function texteOuNil(valeur)
	if lisible(valeur) and type(valeur) == "string" and valeur ~= "" then return valeur end
	return nil
end

local function nombreOuNil(valeur)
	if lisible(valeur) and type(valeur) == "number" then return valeur end
	return nil
end

-- Appelle une fonction du jeu par son nom si elle existe ; sinon ne renvoie rien.
local function appeler(chemin, ...)
	local fonction = ns.Resoudre(chemin)
	if type(fonction) ~= "function" then return nil end
	return fonction(...)
end

local function noter(entree)
	entree.t = GetServerTime()
	return J.Ajouter(donnees, entree)
end

local function releve()
	return { t = GetServerTime(), cuivre = GetMoney(), niveau = UnitLevel("player"), xp = UnitXP("player") }
end

-- Dans une instance ? nil si le jeu ne le dit pas.
local function dansInstance()
	local dedans = IsInInstance()
	if not lisible(dedans) then return nil end
	return dedans and true or false
end

---------------------------------------------------------------------------
-- Temps par zone : on solde la zone quittée à chaque pointage.
-- `annoncer` : une région jamais vue devient un moment du journal (pas à la connexion : la
-- région où l'on se trouve quand le journal commence n'est pas une découverte).
---------------------------------------------------------------------------
local function pointerZone(annoncer)
	local maintenant = GetServerTime()
	if zoneCourante and depuis then J.CumulerZone(donnees.zones, zoneCourante, maintenant - depuis) end
	zoneCourante = texteOuNil(GetZoneText())
	depuis = maintenant
	if not zoneCourante then return end
	local vues = donnees.vus.zones
	if vues[zoneCourante] or donnees.zones[zoneCourante] then return end
	-- Dans une instance, le nom de zone est celui de l'instance : c'est `suivreInstance` qui l'annonce.
	local dedans = dansInstance()
	if dedans == nil then return end
	vues[zoneCourante] = true
	if annoncer and not dedans then noter({ type = "zone", nom = zoneCourante }) end
end

---------------------------------------------------------------------------
-- Instances : l'instance en cours est enregistrée, pour qu'un /reload ou une
-- reconnexion à l'intérieur ne compte pas comme une nouvelle entrée
---------------------------------------------------------------------------
local function suivreInstance()
	local dedans = dansInstance()
	if dedans == nil then return end
	local actuelle
	if dedans then
		local nom, genre = GetInstanceInfo()
		nom = texteOuNil(nom)
		if not nom then return end
		actuelle = { nom = nom, genre = texteOuNil(genre) }
	end
	local avant = donnees.instance
	if avant and actuelle and avant.nom == actuelle.nom then return end
	if avant then noter({ type = "sortie", nom = avant.nom, genre = avant.genre }) end
	if actuelle then
		local vues = donnees.vus.instances
		local premiere = not vues[actuelle.nom] or nil
		vues[actuelle.nom] = true
		noter({ type = "entree", nom = actuelle.nom, genre = actuelle.genre, premiere = premiere })
	end
	donnees.instance = actuelle
end

---------------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------------
-- Le relevé de fin ne se prend PAS à la déconnexion : à PLAYER_LOGOUT, quand on quitte vraiment
-- le jeu (pas sur un /reload), GetMoney() et UnitXP() rendent déjà 0 et UnitLevel() peut rendre
-- un ancien niveau. Constaté dans les données du 22/11/2026 : 10 fins de session sur 32 à
-- « 0 cuivre, 0 XP », toutes juste avant une vraie reconnexion (docs/journal.md).
-- On tient donc à jour, pendant le jeu, le dernier relevé sûr, et c'est lui qui sert de fin.
local function suivre()
	if not session or enSortie then return end
	local cuivre, niveau, xp = GetMoney(), UnitLevel("player"), UnitXP("player")
	if not lisible(cuivre) or not lisible(niveau) or not lisible(xp) then return end
	if type(cuivre) ~= "number" or type(niveau) ~= "number" or type(xp) ~= "number" then return end
	-- La signature du jeu en train de se fermer : tout à zéro d'un coup. On garde l'ancien relevé.
	if cuivre == 0 and xp == 0 and (dernier.cuivre ~= 0 or dernier.xp ~= 0) then
		ns.Debug("chronique : relevé à zéro ignoré (le jeu se ferme ?)")
		return
	end
	dernier.cuivre, dernier.xp = cuivre, xp
	-- Un niveau ne se perd pas : un UnitLevel en retard ne fait pas reculer le relevé.
	if niveau > dernier.niveau then dernier.niveau = niveau end
end

local function ouvrirSession()
	if session then return end
	session = { debut = releve() }
	local debut = session.debut
	dernier = {
		cuivre = type(debut.cuivre) == "number" and debut.cuivre or 0,
		niveau = type(debut.niveau) == "number" and debut.niveau or 0,
		xp = type(debut.xp) == "number" and debut.xp or 0,
	}
	local sessions = donnees.sessions
	sessions[#sessions + 1] = session
	while #sessions > MAX_SESSIONS do table.remove(sessions, 1) end
	-- Les fins fausses déjà enregistrées (voir plus haut) : l'or et l'expérience ne bougent pas
	-- hors ligne, donc la vraie fin d'une session est le début de la suivante.
	local reparees = J.ReparerSessions(sessions)
	if reparees > 0 then ns.Debug("chronique : " .. reparees .. " fin(s) de session fausse(s) recalculée(s)") end
end

-- `deconnexion` : vrai à PLAYER_LOGOUT, où le jeu ne se lit plus ; sinon (module coupé en jeu)
-- on relit une dernière fois.
local function fermer(deconnexion)
	if not donnees then return end
	if deconnexion then
		-- À la déconnexion on solde le temps de la zone sans rien relire du jeu (docs/journal.md, 23/11/2026).
		if zoneCourante and depuis then J.CumulerZone(donnees.zones, zoneCourante, GetServerTime() - depuis) end
	else
		pointerZone(false)
	end
	zoneCourante, depuis = nil, nil
	attenteCapture = nil
	if session then
		if not deconnexion then suivre() end
		session.fin = { t = GetServerTime(), cuivre = dernier.cuivre, niveau = dernier.niveau, xp = dernier.xp, sur = true }
		session, dernier = nil, nil
	end
end

---------------------------------------------------------------------------
-- Captures d'écran
---------------------------------------------------------------------------
-- La position du joueur sur sa carte, en pour cent (45,2 / 61,8), ou rien (en instance, le jeu
-- ne la donne pas). C_Map.GetBestMapForUnit : MapDocumentation.lua:49 ; C_Map.GetPlayerMapPosition :
-- MapDocumentation.lua:437 ; GetXY : Blizzard_SharedXML/Vector2D.lua:77.
local function position()
	local carte = nombreOuNil((appeler("C_Map.GetBestMapForUnit", "player")))
	if not carte then return nil end
	local point = appeler("C_Map.GetPlayerMapPosition", carte, "player")
	if not lisible(point) or type(point) ~= "table" or type(point.GetXY) ~= "function" then return nil end
	local x, y = point:GetXY()
	x, y = nombreOuNil(x), nombreOuNil(y)
	if not x or not y then return nil end
	return math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10
end

-- Capture automatique après un moment majeur (option coupée par défaut). Screenshot :
-- ClientDocumentation.lua:95, appelée ainsi par Blizzard_FrameXML/Bindings_Camelot.xml:1323.
-- La documentation ne lui connaît aucune restriction ; par prudence elle attend quand même la
-- fin du combat (file « quand c'est permis » du noyau).
local function captureAutomatique(entree)
	if not donnees.capture then return end
	C_Timer.After(DELAI_CAPTURE, function()
		if not ns.Actif(ID) or not donnees.capture then return end
		ns.QuandPermis(function()
			if not ns.Actif(ID) or enSortie then return end
			attenteCapture = { t = GetServerTime(), entree = entree }
			Screenshot()
		end)
	end)
end

-- Une capture vient d'être enregistrée par le jeu, qu'elle vienne du joueur (touche Impr. écran)
-- ou de zant. SCREENSHOT_SUCCEEDED : VideoDocumentation.lua:179, écouté par
-- Blizzard_ActionStatus/Mainline/ActionStatus.lua:12.
ns.Ecouter("SCREENSHOT_SUCCEEDED", function()
	if not ns.Actif(ID) then return end
	local maintenant = GetServerTime()
	local attente = attenteCapture
	attenteCapture = nil
	local auto = attente ~= nil and maintenant - attente.t <= ATTENTE_CAPTURE
	if auto and attente.entree then attente.entree.capture = maintenant end
	local x, y = position()
	noter({
		type = "capture",
		zone = texteOuNil(GetZoneText()),
		sousZone = texteOuNil(GetSubZoneText()),
		x = x, y = y,
		auto = auto or nil,
		fichier = J.NomDeCapture(maintenant),
	})
end)

---------------------------------------------------------------------------
-- Butin
---------------------------------------------------------------------------
local function ajouterMotif(liste, format)
	local motif = J.MotifDeFormat(format)
	if motif then liste[#liste + 1] = motif end
end

local function monGuid()
	if not guidJoueur then guidJoueur = texteOuNil(UnitGUID("player")) end
	return guidJoueur
end

-- Le 12e argument est le GUID de celui qui reçoit le butin (même usage dans
-- ForeverGoalTracker/Core.lua:15517). La ligne doit en plus être un « vous recevez le
-- butin » : les jets de dés et les objets fabriqués passent aussi par cet événement.
ns.Ecouter("CHAT_MSG_LOOT", function(texte, _, _, _, _, _, _, _, _, _, _, guid)
	if not ns.Actif(ID) then return end
	if not lisible(texte) or not lisible(guid) then return end
	if type(texte) ~= "string" then return end
	local ligneDeButin = #motifsButin == 0 or J.CorrespondA(texte, motifsButin)
	if guid ~= monGuid() then
		if ligneDeButin and #motifsButin > 0 then ns.Debug("chronique : butin à moi d'après le texte, mais GUID différent ; ignoré") end
		return
	end
	if not ligneDeButin then return end
	local butin = J.LireButin(texte)
	if not butin then return end
	if butin.qualite == nil then
		-- Lien d'une autre forme : on demande au jeu ; nil si l'objet n'est pas encore en cache.
		local qualite = C_Item.GetItemQualityByID(butin.id)
		if lisible(qualite) then butin.qualite = qualite end
	end
	if butin.qualite == nil then
		ns.Debug("chronique : qualité inconnue pour l'objet " .. butin.id .. " ; ignoré")
		return
	end
	if butin.qualite < J.QUALITE_RARE then return end
	butin.type = "butin"
	butin.zone = texteOuNil(GetZoneText())
	noter(butin)
end)

---------------------------------------------------------------------------
-- Lieux découverts : le jeu l'annonce par une phrase (« Découverte de %s : %d points
-- d'expérience »). Les formats ERR_ZONE_EXPLORED_XP et ERR_ZONE_EXPLORED sont lus dans le client
-- (Spoken_Places/Autoplay.lua:84 ; QuestieTrace/Modules/Privacy.lua:286). On ne sait pas par
-- lequel de ces trois événements la phrase arrive sur ce client : on écoute les trois, et le même
-- lieu annoncé deux fois de suite ne compte qu'une fois.
---------------------------------------------------------------------------
local function lireDecouverte(texte)
	if not ns.Actif(ID) or #motifsDecouverte == 0 then return end
	if not lisible(texte) or type(texte) ~= "string" then return end
	local nom = J.Extraire(texte, motifsDecouverte)
	if not nom then return end
	local maintenant = GetServerTime()
	if nom == dernierLieu and heureLieu and maintenant - heureLieu <= DOUBLON_LIEU then return end
	dernierLieu, heureLieu = nom, maintenant
	noter({ type = "decouverte", nom = nom, zone = texteOuNil(GetZoneText()) })
end

ns.Ecouter("UI_INFO_MESSAGE", function(_, message) lireDecouverte(message) end)   -- SystemDocumentation.lua:251
ns.Ecouter("CHAT_MSG_SYSTEM", function(texte) lireDecouverte(texte) end)          -- ChatInfoDocumentation.lua:2454
ns.Ecouter("CHAT_MSG_COMBAT_XP_GAIN", function(texte) lireDecouverte(texte) end)  -- ChatInfoDocumentation.lua:1458

---------------------------------------------------------------------------
-- Hauts faits (ACHIEVEMENT_EARNED : AchievementInfoDocumentation.lua:96 ; le nom est le deuxième
-- retour de GetAchievementInfo : Blizzard_Statistics/Camelot/StatisticsFrame.lua:123)
---------------------------------------------------------------------------
ns.Ecouter("ACHIEVEMENT_EARNED", function(id, dejaGagne)
	if not ns.Actif(ID) then return end
	id = nombreOuNil(id)
	if not id then return end
	-- `dejaGagne` peut être absent (Nilable) ; secret ou vrai, on ne note rien.
	if issecretvalue(dejaGagne) or dejaGagne == true then return end
	local _, nom = appeler("GetAchievementInfo", id)
	noter({ type = "hautfait", id = id, nom = texteOuNil(nom) or ("haut fait n° " .. id), zone = texteOuNil(GetZoneText()) })
end)

---------------------------------------------------------------------------
-- Métiers : un palier de 75 points franchi (SKILL_LINES_CHANGED : SkillInfoDocumentation.lua:105 ;
-- C_SkillInfo.GetNumSkillLines et GetSkillLineInfo : :41 et :59, employées par
-- Blizzard_UIPanels_Game/Camelot/SkillsFrame.lua:153-154). Le premier relevé d'une compétence ne
-- dit rien : il sert de point de départ.
---------------------------------------------------------------------------
local function lireMetiers()
	local nombre = nombreOuNil((appeler("C_SkillInfo.GetNumSkillLines")))
	if not nombre then return end
	for i = 1, nombre do
		local info = appeler("C_SkillInfo.GetSkillLineInfo", i)
		if lisible(info) and type(info) == "table" and lisible(info.isHeader) and not info.isHeader then
			local nom, rang, id, categorie = texteOuNil(info.name), nombreOuNil(info.rank), nombreOuNil(info.skillID), nombreOuNil(info.skillLineCategoryID)
			if nom and rang and not (id and PAS_UN_METIER[id]) and categorie ~= CATEGORIE_DE_CLASSE then
				local palier = J.PalierFranchi(donnees.metiers[nom], rang)
				donnees.metiers[nom] = rang
				if palier then noter({ type = "metier", nom = nom, rang = palier, zone = texteOuNil(GetZoneText()) }) end
			end
		end
	end
end

ns.Ecouter("SKILL_LINES_CHANGED", function()
	if ns.Actif(ID) and not enSortie then lireMetiers() end
end)

---------------------------------------------------------------------------
-- Quêtes notables : élite, de groupe, de donjon ou de raid (QUEST_TURNED_IN :
-- QuestLogDocumentation.lua:1396 ; C_QuestLog.GetQuestTagInfo : :525, champs :1594-1605 ;
-- C_QuestLog.GetTitleForQuestID : :668). Une quête ordinaire n'est pas notée.
---------------------------------------------------------------------------
ns.Ecouter("QUEST_TURNED_IN", function(idQuete)
	if not ns.Actif(ID) then return end
	idQuete = nombreOuNil(idQuete)
	if not idQuete then return end
	local info = appeler("C_QuestLog.GetQuestTagInfo", idQuete)
	if not lisible(info) or type(info) ~= "table" then return end
	local genre = GENRES_QUETE[nombreOuNil(info.tagID) or 0]
	if not genre and lisible(info.isElite) and info.isElite == true then genre = "elite" end
	if not genre then return end
	local titre = texteOuNil((appeler("C_QuestLog.GetTitleForQuestID", idQuete)))
	noter({ type = "quete", id = idQuete, genre = genre, nom = titre or ("quête n° " .. idQuete), zone = texteOuNil(GetZoneText()) })
end)

---------------------------------------------------------------------------
-- Rencontres : la première fois qu'on fait équipe avec un joueur (GROUP_ROSTER_UPDATE :
-- PartyInfoDocumentation.lua:680 ; UnitName("party"..i) : Blizzard_GroupFinder/Shared/LFGFrame.lua:318).
-- Sur Forever un personnage a un prénom et un nom : UnitName rend les deux (Fenetre.lua, S.NomComplet).
---------------------------------------------------------------------------
ns.Ecouter("GROUP_ROSTER_UPDATE", function()
	if not ns.Actif(ID) or enSortie then return end
	local joueurs = donnees.vus.joueurs
	for i = 1, 4 do
		local unite = "party" .. i
		local prenom, nom = appeler("UnitName", unite)
		prenom, nom = texteOuNil(prenom), texteOuNil(nom)
		if prenom then
			local complet = nom and (prenom .. " " .. nom) or prenom
			-- Deux clés, l'identifiant et le nom : l'identifiant peut être secret un jour et lisible
			-- le lendemain, et le même joueur ne doit pas être « rencontré » deux fois.
			local guid = texteOuNil(UnitGUID(unite))
			local connu = joueurs[complet] or (guid and joueurs[guid])
			if connu then
				if guid and not joueurs[guid] then joueurs[guid] = connu end
				if not joueurs[complet] then joueurs[complet] = connu end
			else
				local maintenant = GetServerTime()
				joueurs[complet] = maintenant
				if guid then joueurs[guid] = maintenant end
				J.BornerVus(joueurs, J.MAX_JOUEURS)
				noter({ type = "groupe", nom = complet, zone = texteOuNil(GetZoneText()) })
			end
		end
	end
end)

---------------------------------------------------------------------------
-- Autres événements
---------------------------------------------------------------------------
ns.Ecouter("PLAYER_LEVEL_UP", function(niveau)
	if not ns.Actif(ID) then return end
	local entree = noter({ type = "niveau", niveau = niveau, zone = texteOuNil(GetZoneText()) })
	-- À cet instant UnitLevel peut encore rendre l'ancien niveau : on prend celui de l'événement.
	if dernier and lisible(niveau) and type(niveau) == "number" and niveau > dernier.niveau then dernier.niveau = niveau end
	captureAutomatique(entree)
end)

ns.Ecouter("PLAYER_DEAD", function()
	if not ns.Actif(ID) then return end
	noter({
		type = "mort",
		zone = texteOuNil(GetZoneText()),
		sousZone = texteOuNil(GetSubZoneText()),
		niveau = UnitLevel("player"),
	})
end)

ns.Ecouter("ENCOUNTER_END", function(_, nom, _, _, succes)
	if not ns.Actif(ID) then return end
	if not lisible(nom) or not lisible(succes) then return end
	local entree = noter({ type = "boss", nom = nom, reussite = succes == 1, zone = texteOuNil(GetZoneText()) })
	if entree.reussite then captureAutomatique(entree) end
end)

ns.Ecouter("ZONE_CHANGED_NEW_AREA", function()
	if not ns.Actif(ID) then return end
	pointerZone(true)
end)

-- L'or et l'expérience : relevés à chaque changement (PLAYER_MONEY : CurrencyInfoDocumentation.lua:637 ;
-- PLAYER_XP_UPDATE : UnitDocumentation.lua:3998).
ns.Ecouter("PLAYER_MONEY", function()
	if ns.Actif(ID) then suivre() end
end)

ns.Ecouter("PLAYER_XP_UPDATE", function(unite)
	if ns.Actif(ID) and (unite == nil or unite == "player") then suivre() end
end)

-- On quitte le monde (écran de chargement ou déconnexion ; SystemDocumentation.lua:147) :
-- plus aucun relevé jusqu'au retour.
ns.Ecouter("PLAYER_LEAVING_WORLD", function()
	enSortie = true
end)

ns.Ecouter("PLAYER_ENTERING_WORLD", function(connexion, rechargement)
	enSortie = false
	if not ns.Actif(ID) then return end
	if rechargement and session then session.recharge = true end
	suivre()
	-- Après un simple écran de chargement (bateau, portail), une région nouvelle est un moment.
	pointerZone(not connexion and not rechargement)
	suivreInstance()
	lireMetiers()
end)

ns.Ecouter("PLAYER_LOGOUT", function()
	if not ns.Actif(ID) then return end
	fermer(true)
end)

---------------------------------------------------------------------------
-- Ce que la page demande au module
---------------------------------------------------------------------------
ns.Chronique = {}

-- Écrit une ligne libre du joueur dans le journal. Renvoie l'entrée, ou nil et la raison.
function ns.Chronique.Noter(texte)
	if not ns.Actif(ID) or not donnees then return nil, "Le module Chronique est désactivé : la note n'a pas été enregistrée." end
	texte = J.NettoyerNote(texte)
	if not texte then return nil, "Écris d'abord quelques mots." end
	return noter({ type = "note", texte = texte, zone = texteOuNil(GetZoneText()) })
end

-- Allume ou éteint la capture automatique. Renvoie le nouvel état, ou nil et la raison.
function ns.Chronique.ReglerCapture(active)
	if not ns.Actif(ID) or not donnees then return nil, "Le module Chronique est désactivé : réglage inchangé." end
	donnees.capture = active and true or false
	return donnees.capture
end

---------------------------------------------------------------------------
-- Module et commande
---------------------------------------------------------------------------
ns.Module({
	id = ID,
	titre = "Chronique",
	description = "Tient le journal d'aventure du personnage : niveaux, morts, donjons, boss, butin rare ou mieux, régions et lieux découverts, hauts faits, métiers, quêtes notables, compagnons de groupe, captures d'écran, notes, temps passé par zone, or et expérience par session. Résumé : /zant chronique. Désactivé : plus rien n'est enregistré, ce qui l'est déjà reste.",
	activer = function()
		donnees = ns.ReglagesPerso(ID, DEFAUTS)
		if J.Migrer(donnees) then ns.Debug("chronique : données mises au format " .. J.VERSION) end
		motifsButin, motifsDecouverte = {}, {}
		ajouterMotif(motifsButin, LOOT_ITEM_SELF)
		ajouterMotif(motifsButin, LOOT_ITEM_SELF_MULTIPLE)
		ajouterMotif(motifsDecouverte, ns.Resoudre("ERR_ZONE_EXPLORED_XP"))
		ajouterMotif(motifsDecouverte, ns.Resoudre("ERR_ZONE_EXPLORED"))
		ouvrirSession()
		pointerZone(false)
		return true
	end,
	desactiver = function() fermer(false) end,
})

ns.Commande("chronique", function()
	local d = ZantCharDB.chronique
	if not d or not d.entrees then
		ns.Dire("chronique : rien d'enregistré pour ce personnage.")
		return
	end
	if ns.Actif(ID) then pointerZone(false) else ns.Dire("chronique : module désactivé, rien n'est enregistré en ce moment.") end
	ns.Dire(("chronique : %d entrées, niveau %d, %d mort(s), %d boss vaincu(s), %d session(s)."):format(
		#d.entrees, UnitLevel("player"), d.compteurs.morts, d.compteurs.boss, #d.sessions))
	for i = math.max(1, #d.entrees - 4), #d.entrees do
		ns.Dire("  " .. J.Formater(d.entrees[i]))
	end
	for rang, zone in ipairs(J.ZonesLesPlusLongues(d.zones, 3)) do
		ns.Dire(("  zone n° %d : %s, %s"):format(rang, zone.nom, J.Duree(zone.secondes)))
	end
end, "/zant chronique : résumé de l'aventure enregistrée (dernières entrées, zones)")
