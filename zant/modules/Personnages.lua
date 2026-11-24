-- zant, module « Mes personnages » : tient pour tout le compte une fiche par personnage
-- (ZantDB.personnages), mise à jour pendant que ce personnage joue. La page « Mes personnages »
-- les montre toutes. Format et règles : PersonnagesRegles.lua.
-- Rien n'est modifié dans le jeu : le module ne fait que lire.
--
-- Leçon du 23/11/2026 (docs/journal.md) : à PLAYER_LOGOUT le jeu rend déjà 0 pour l'or et l'XP.
-- Ce module n'écoute donc PAS PLAYER_LOGOUT ; la fiche garde le dernier relevé sûr, pris pendant
-- le jeu, et plus rien n'est relevé entre PLAYER_LEAVING_WORLD et PLAYER_ENTERING_WORLD.
--
-- Fonctions du jeu lues ici (preuves dans le code Blizzard de ce client) :
--   GetRealmName              ConnectionDocumentation.lua:69
--   UnitRace                  UnitDocumentation.lua:2925
--   UnitFactionGroup          UnitDocumentation.lua:1207
--   GetXPExhaustion           PlayerScriptDocumentation.lua:1168 (nil = pas de repos)
--   GetAverageItemLevel       Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:1384
--   GetProfessions            Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:21
--   GetProfessionInfo         Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:55
-- Celles-ci sont appelées par leur nom seulement si elles existent : absentes, le champ reste vide.
--
-- Temps de jeu : RequestTimePlayed (PlayerScriptDocumentation.lua:1614) fait écrire le temps dans
-- le chat (Blizzard_ChatFrameBase/Mainline/ChatFrameOverrides.lua:205-207), et le faire taire
-- demanderait de toucher aux cadres de chat du jeu. On ne le demande donc jamais ; si Virgile
-- tape /played, l'annonce TIME_PLAYED_MSG (SystemDocumentation.lua:218) est notée au passage.
local _, ns = ...

local R = ns.PersonnagesRegles

local ID = "personnages"
local DELAI = 1 -- secondes : regroupe les rafales d'événements (équipement à la connexion)

local fiches    -- ZantDB.personnages, posé à l'activation
local cle       -- clé du personnage en jeu, connue au premier relevé
local enSortie  -- vrai entre PLAYER_LEAVING_WORLD et PLAYER_ENTERING_WORLD : on ne relève rien
local demande   -- un relevé groupé est déjà en attente

-- Une valeur secrète ne se compare pas et ne s'enregistre pas : on la traite comme absente.
local function nombre(valeur)
	-- Le test de secret d'abord : comparer une valeur secrète, même à nil, peut lever une erreur.
	if issecretvalue(valeur) or type(valeur) ~= "number" then return nil end
	return valeur
end

local function texte(valeur)
	if issecretvalue(valeur) or type(valeur) ~= "string" or valeur == "" then return nil end
	return valeur
end

-- Appelle une fonction du jeu par son nom si elle existe ; sinon ne renvoie rien.
local function appeler(chemin, ...)
	local fonction = ns.Resoudre(chemin)
	if type(fonction) ~= "function" then return nil end
	return fonction(...)
end

-- Les métiers : GetProfessions rend un numéro par métier appris (nil pour une place vide),
-- GetProfessionInfo rend son nom, son icône, son rang et le rang maximum.
local function lireMetiers(...)
	local liste = {}
	for i = 1, select("#", ...) do
		local index = nombre((select(i, ...)))
		if index then
			local nom, _, rang, maximum = appeler("GetProfessionInfo", index)
			nom = texte(nom)
			if nom then liste[#liste + 1] = { nom = nom, rang = nombre(rang), max = nombre(maximum) } end
		end
	end
	return liste
end

local function metiers()
	if type(ns.Resoudre("GetProfessions")) ~= "function" or type(ns.Resoudre("GetProfessionInfo")) ~= "function" then return nil end
	return lireMetiers(appeler("GetProfessions"))
end

-- Relève l'état du personnage en jeu dans sa fiche. `niveauAnnonce` : le niveau donné par
-- PLAYER_LEVEL_UP (à cet instant UnitLevel peut encore rendre l'ancien).
-- Renvoie true si la fiche a été mise à jour.
local function relever(niveauAnnonce)
	if not fiches or enSortie then return false end
	local maintenant = nombre(GetServerTime())
	if not maintenant then return false end

	local nom = ns.Style.NomComplet("player")
	local royaume = texte(appeler("GetRealmName"))
	local guid = texte(UnitGUID("player"))
	local nouvelle = R.Cle(guid, nom, royaume)
	-- Identifiant illisible cette fois-ci : on garde la fiche déjà connue (celle de ce relevé de
	-- jeu, sinon celle qui porte ce nom et ce royaume) plutôt que d'en ouvrir une seconde.
	if not guid then nouvelle = cle or R.CleConnue(fiches, nom, royaume) or nouvelle end
	if not nouvelle then return false end
	-- Pas de fiche sans nom : elle serait illisible dans la page.
	if type(fiches[nouvelle]) ~= "table" and not nom then return false end

	local nomClasse, jetonClasse = ns.Style.Classe()
	local race, jetonRace = appeler("UnitRace", "player")
	local faction, nomFaction = appeler("UnitFactionGroup", "player")
	local niveau = nombre(UnitLevel("player"))
	niveauAnnonce = nombre(niveauAnnonce)
	if niveauAnnonce and (not niveau or niveauAnnonce > niveau) then niveau = niveauAnnonce end

	local releve = {
		nom = nom, royaume = royaume,
		classe = nomClasse, classeJeton = jetonClasse,
		race = texte(race), raceJeton = texte(jetonRace),
		faction = texte(faction), factionNom = texte(nomFaction),
		niveau = niveau,
		xp = nombre(UnitXP("player")), xpMax = nombre(UnitXPMax("player")),
		cuivre = nombre(GetMoney()),
		zone = texte(GetZoneText()),
		metiers = metiers(),
	}
	-- Repos : la fonction rend nil quand il n'y en a pas ; on note alors zéro, pas « inconnu ».
	if type(ns.Resoudre("GetXPExhaustion")) == "function" then
		local repos = appeler("GetXPExhaustion")
		if issecretvalue(repos) then releve.repos = nil elseif repos == nil then releve.repos = 0 else releve.repos = nombre(repos) end
	end
	-- Niveau d'objet : le second résultat est celui de l'équipement porté. Zéro = pas encore connu.
	local _, objets = appeler("GetAverageItemLevel")
	objets = nombre(objets)
	if objets and objets > 0 then releve.objets = math.floor(objets) end

	local fiche = R.Fiche(fiches, nouvelle, guid and R.CleDeSecours(nom, royaume))
	cle = nouvelle
	local ok, raison = R.Noter(fiche, releve, maintenant)
	if not ok then ns.Debug("personnages : relevé refusé (" .. tostring(raison) .. ") — le jeu se ferme ?") end
	return ok
end

-- Un seul relevé pour une rafale d'événements.
local function demander()
	if demande then return end
	demande = true
	C_Timer.After(DELAI, function()
		demande = false
		if ns.Actif(ID) then relever() end
	end)
end

---------------------------------------------------------------------------
-- Événements (chacun est dans la documentation générée de ce client)
---------------------------------------------------------------------------
-- Or : CurrencyInfoDocumentation.lua:637.
ns.Ecouter("PLAYER_MONEY", function()
	if ns.Actif(ID) then relever() end
end)

-- Expérience : UnitDocumentation.lua:3998.
ns.Ecouter("PLAYER_XP_UPDATE", function(unite)
	if ns.Actif(ID) and (unite == nil or unite == "player") then relever() end
end)

-- Niveau : UnitDocumentation.lua:3832 (le premier argument est le nouveau niveau).
ns.Ecouter("PLAYER_LEVEL_UP", function(niveau)
	if ns.Actif(ID) then relever(niveau) end
end)

-- Zone : MapDocumentation.lua:665.
ns.Ecouter("ZONE_CHANGED_NEW_AREA", function()
	if ns.Actif(ID) then relever() end
end)

-- Repos : UnitDocumentation.lua:4913, écouté par Blizzard_StatusTrackingBar/Shared/ExpBar.lua:120.
ns.Ecouter("UPDATE_EXHAUSTION", function()
	if ns.Actif(ID) then demander() end
end)

-- Équipement : PaperDollInfoDocumentation.lua:386 et :380, écoutés par
-- Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:338 et 2055.
ns.Ecouter("PLAYER_EQUIPMENT_CHANGED", function()
	if ns.Actif(ID) then demander() end
end)
ns.Ecouter("PLAYER_AVG_ITEM_LEVEL_UPDATE", function()
	if ns.Actif(ID) then demander() end
end)

-- Métiers : SkillInfoDocumentation.lua:105, écouté par Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:327.
ns.Ecouter("SKILL_LINES_CHANGED", function()
	if ns.Actif(ID) then demander() end
end)

-- Temps de jeu, seulement quand le jeu l'annonce de lui-même (/played) : SystemDocumentation.lua:218.
ns.Ecouter("TIME_PLAYED_MSG", function(total)
	if not ns.Actif(ID) or enSortie or not cle or type(fiches[cle]) ~= "table" then return end
	R.NoterTempsJoue(fiches[cle], nombre(total), nombre(GetServerTime()))
end)

-- On quitte le monde (écran de chargement ou déconnexion ; SystemDocumentation.lua:147) :
-- plus aucun relevé jusqu'au retour. PLAYER_LOGOUT n'est volontairement pas écouté.
ns.Ecouter("PLAYER_LEAVING_WORLD", function()
	enSortie = true
end)

ns.Ecouter("PLAYER_ENTERING_WORLD", function()
	enSortie = false
	if ns.Actif(ID) then relever() end
end)

---------------------------------------------------------------------------
-- Module et accès pour la page
---------------------------------------------------------------------------
ns.Personnages = {}

-- Relevé immédiat (la page l'appelle à chaque affichage). Sans effet si le module est coupé.
function ns.Personnages.Relever()
	if not ns.Actif(ID) then return false end
	return relever()
end

-- La clé du personnage en jeu, ou nil tant qu'aucun relevé n'a réussi.
function ns.Personnages.CleCourante()
	return cle
end

-- Oublie un personnage (jamais celui en jeu). Renvoie true si une fiche a été retirée.
function ns.Personnages.Oublier(cleAOublier)
	if type(ZantDB.personnages) ~= "table" then return false end
	return R.Oublier(ZantDB.personnages, cleAOublier, cle)
end

ns.Module({
	id = ID,
	titre = "Mes personnages",
	description = "Tient une fiche de chaque personnage du compte (niveau, expérience, or, zone, métiers, dernière visite) pour la page « Mes personnages ». Un personnage y entre à sa première connexion avec zant. Désactivé : les fiches restent, mais ne sont plus mises à jour.",
	activer = function()
		fiches = ns.Reglages(ID, {})
		relever()
		return true
	end,
	desactiver = function() end,
})
