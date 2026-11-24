-- zant, émotes proposées : les règles. Logique pure, aucun appel au jeu :
-- le catalogue des émotes, la table des déclencheurs et leurs réserves, le tirage des quatre
-- émotes montrées, l'anti-répétition, la pause entre deux propositions et les textes.
-- Les jetons d'émote viennent tous de Blizzard_ChatFrameBase/Mainline/ChatEmoteConstants.lua
-- (lignes 62 à 321 : EMOTE21_TOKEN = "CHEER", EMOTE98_TOKEN = "THANK", etc.), fichier chargé sur
-- ce client par Blizzard_ChatFrameBase.toc:28. C'est ce jeton que C_ChatInfo.PerformEmote reçoit
-- quand on tape la commande (Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:277).
local _, ns = ...

local R = {}
ns.EmotesRegles = R

R.DELAI_REPETITION = 30 -- secondes pendant lesquelles la même proposition ne revient pas
R.DELAI_OUBLI = 900     -- au-delà, une proposition passée est oubliée
R.DUREE_DEFAUT = 8      -- secondes d'affichage de la petite fenêtre
R.DUREE_MIN, R.DUREE_MAX = 2, 60
R.PAUSE_DEFAUT = 15     -- secondes au moins entre deux propositions
R.PAUSE_MIN, R.PAUSE_MAX = 0, 300
R.MAX_CHOIX = 4         -- émotes montrées à la fois
R.QUALITE_RARE = 3      -- Enum.ItemQuality.Rare (ItemQualitiesDocumentation.lua:16)
R.PALIER_METIER = 75    -- comme la Chronique

-- Le ton des propositions : ce qui accompagne l'émote « évidente » de la situation.
R.TON_DEFAUT = "mixte"
R.TONS = {
	{ valeur = "sage", texte = "Sage" },
	{ valeur = "mixte", texte = "Un peu de tout" },
	{ valeur = "drole", texte = "Surtout drôle" },
}
-- Pour les trois places après l'émote évidente : « s » sage, « d » drôle, « x » l'un ou l'autre.
local PLANS = {
	sage = { "s", "s", "s" },
	mixte = { "s", "d", "x" },
	drole = { "d", "d", "d" },
}

---------------------------------------------------------------------------
-- Le catalogue : [jeton] = { libellé du bouton, drôle ? }. Le nombre en commentaire est le n de
-- EMOTE<n>_TOKEN dans ChatEmoteConstants.lua. Un jeton absent de ce fichier n'entre pas ici.
-- Les libellés sont les nôtres (courts, pour tenir sur un bouton) ; la vraie commande du jeu
-- est montrée dans l'infobulle du bouton.
---------------------------------------------------------------------------
R.EMOTES = {
	-- sages
	THANK = { "Remercier" },            -- 98
	WAVE = { "Saluer" },                -- 102
	HELLO = { "Dire bonjour" },         -- 56
	BYE = { "Dire au revoir" },         -- 19
	CHEER = { "Acclamer" },             -- 21
	APPLAUD = { "Applaudir" },          -- 5
	CONGRATULATE = { "Féliciter" },     -- 26
	BOW = { "S'incliner" },             -- 17
	SALUTE = { "Salut militaire" },     -- 79
	WELCOME = { "De rien" },            -- 103
	VICTORY = { "Crier victoire" },     -- 101
	HUG = { "Faire un câlin" },         -- 57
	SMILE = { "Sourire" },              -- 145
	HAPPY = { "Être content" },         -- 55
	GREET = { "Accueillir" },           -- 49
	PRAISE = { "Louer" },               -- 123
	COMMEND = { "Complimenter" },       -- 154
	HIGHFIVE = { "Tope là !" },         -- 380
	NOD = { "Hocher la tête" },         -- 68
	KNEEL = { "S'agenouiller" },        -- 60
	READY = { "Prêt !" },               -- 127
	PROUD = { "Être fier" },            -- 413
	-- HUZZAH (624) et IMPRESSED (625) retirées le 24/11/2026 : le client les connaît (liste
	-- moderne), mais elles ne font rien sur le serveur de Forever (constaté en jeu, D36).
	WINK = { "Clin d'œil" },            -- 168
	LUCK = { "Bonne chance" },          -- 404
	SIT = { "S'asseoir" },              -- 87
	DRINK = { "Boire un coup" },        -- 36
	YAWN = { "Bâiller" },               -- 107
	KISS = { "Bisou" },                 -- 59
	-- drôles ou impertinentes
	DANCE = { "Danser", true },             -- 35
	CHICKEN = { "Faire le poulet", true },  -- 22
	BURP = { "Roter", true },               -- 18
	FART = { "Péter", true },               -- 40
	ROAR = { "Rugir", true },               -- 76
	ROFL = { "Pleurer de rire", true },     -- 77
	MOCK = { "Se moquer", true },           -- 120
	TAUNT = { "Provoquer", true },          -- 137
	RASP = { "Tirer la langue", true },     -- 146
	FLEX = { "Gros bras", true },           -- 42
	GLOAT = { "Jubiler", true },            -- 48
	BONK = { "Bonk !", true },              -- 13
	TICKLE = { "Chatouiller", true },       -- 142
	LICK = { "Lécher", true },              -- 117
	VIOLIN = { "Petit violon", true },      -- 144
	MOO = { "Meugler", true },              -- 153
	GOLFCLAP = { "Bravo mou", true },       -- 170
	WHINE = { "Pleurnicher", true },        -- 104
	DING = { "Ding !", true },              -- 389
	FLOP = { "S'écrouler", true },          -- 151
	SURRENDER = { "Se rendre", true },      -- 93
	GROVEL = { "Ramper", true },            -- 52
	BEG = { "Mendier", true },              -- 8
	COWER = { "Trembler", true },           -- 29
	DROOL = { "Baver", true },              -- 37
	SHOO = { "Ouste !", true },             -- 130
	CHALLENGE = { "Défier", true },         -- 386
	THREATEN = { "Menacer", true },         -- 99
	OOPS = { "Oups !", true },              -- 518
	TEASE = { "Taquiner", true },           -- 138
	CRY = { "Pleurer", true },              -- 32
}

function R.JetonConnu(jeton)
	return R.EMOTES[jeton] ~= nil
end

---------------------------------------------------------------------------
-- Les déclencheurs, rangés par familles pour la page.
-- `reserve` : les émotes possibles ; la première est l'émote « évidente », toujours montrée
--   (pour « emote », elle est remplacée par la réponse qui convient à l'émote reçue).
-- `annonce` : titre court de la petite fenêtre ; `libelle` : nom du réglage.
-- `question` : la phrase sous le titre quand personne n'est visé.
-- `repetition` : secondes avant de reproposer la même chose (défaut R.DELAI_REPETITION).
-- Pas de proposition à la mort : un mort ne peut pas faire d'émote (constaté en jeu le 22/11/2026).
-- L'ancien déclencheur « mort » a été retiré ; R.Nettoyer l'enlève des réglages enregistrés.
---------------------------------------------------------------------------
R.familles = {
	{ id = "moi", titre = "Ce qui m'arrive" },
	{ id = "joueurs", titre = "Les autres joueurs" },
	{ id = "groupe", titre = "En groupe" },
}

R.declencheurs = {
	{ id = "niveau", famille = "moi", libelle = "Niveau gagné", annonce = "Niveau gagné !", question = "Fêter ça ?", defaut = true,
		reserve = { "CHEER", "VICTORY", "HAPPY", "PROUD", "BOW", "DANCE", "DING", "FLEX", "ROAR", "CHICKEN", "GLOAT", "BURP" } },
	{ id = "hautFait", famille = "moi", libelle = "Haut fait obtenu", annonce = "Haut fait !", question = "Fêter ça ?", defaut = true,
		reserve = { "CHEER", "VICTORY", "PROUD", "HAPPY", "APPLAUD", "DANCE", "FLEX", "GLOAT", "ROAR", "DING", "CHICKEN" } },
	{ id = "butin", famille = "moi", libelle = "Je gagne un objet rare", annonce = "Beau butin !", question = "Fêter ça ?", defaut = true,
		reserve = { "CHEER", "HAPPY", "VICTORY", "PROUD", "KISS", "DANCE", "GLOAT", "FLEX", "DROOL", "ROAR" } },
	{ id = "metier", famille = "moi", libelle = "Palier de métier franchi", annonce = "Métier en progrès", question = "Fêter ça ?", defaut = true,
		note = "tous les 75 points",
		reserve = { "CHEER", "PROUD", "HAPPY", "VICTORY", "BOW", "FLEX", "DANCE", "DING", "GLOAT", "BURP" } },
	{ id = "resurrection", famille = "moi", libelle = "Résurrection reçue", annonce = "De retour à la vie", defaut = true,
		reserve = { "THANK", "BOW", "HUG", "PRAISE", "KNEEL", "CHEER", "KISS", "DANCE", "OOPS", "FLOP", "WHINE", "GROVEL", "LICK", "ROFL" } },
	{ id = "repos", famille = "moi", libelle = "J'entre dans une auberge ou une ville", annonce = "Un lieu de repos", question = "Saluer la compagnie ?",
		defaut = false, repetition = 600, note = "10 min d'écart au moins",
		reserve = { "HELLO", "WAVE", "BOW", "SIT", "DRINK", "SMILE", "YAWN", "DANCE", "BURP", "CHICKEN", "ROAR", "FART", "MOO" } },

	{ id = "emote", famille = "joueurs", libelle = "Un joueur me fait une émote", annonce = "Une émote pour vous", defaut = true,
		reserve = { "WAVE", "HELLO", "SMILE", "BOW", "NOD", "WINK", "HUG", "DANCE", "TICKLE", "RASP", "MOCK", "CHICKEN", "BONK", "TEASE" } },
	{ id = "echange", famille = "joueurs", libelle = "Échange terminé", defaut = true,
		reserve = { "THANK", "BOW", "SMILE", "NOD", "SALUTE", "HUG", "WINK", "DANCE", "GROVEL", "BURP", "LICK", "BEG" } },
	{ id = "duel", famille = "joueurs", libelle = "On me propose un duel", annonce = "Duel proposé", defaut = true,
		reserve = { "BOW", "SALUTE", "READY", "LUCK", "NOD", "SMILE", "CHALLENGE", "TAUNT", "MOCK", "FLEX", "ROAR", "CHICKEN", "THREATEN", "COWER", "SURRENDER" } },
	{ id = "buff", famille = "joueurs", libelle = "Un joueur me donne un buff", annonce = "Un buff reçu", defaut = false, experimental = true,
		note = "hors combat",
		reserve = { "THANK", "BOW", "SALUTE", "SMILE", "HUG", "PRAISE", "FLEX", "DANCE", "ROAR", "LICK", "BURP" } },

	{ id = "groupeRejoint", famille = "groupe", libelle = "J'arrive dans un groupe", annonce = "Vous rejoignez un groupe", question = "Dire bonjour ?", defaut = true,
		reserve = { "HELLO", "WAVE", "GREET", "BOW", "SALUTE", "SMILE", "READY", "DANCE", "CHICKEN", "ROAR", "FLEX", "BURP", "MOO" } },
	{ id = "groupeArrivee", famille = "groupe", libelle = "Quelqu'un rejoint mon groupe", annonce = "Un compagnon arrive", question = "Souhaiter la bienvenue ?", defaut = true,
		reserve = { "HELLO", "WAVE", "GREET", "BOW", "SALUTE", "SMILE", "HUG", "CHEER", "DANCE", "TICKLE", "CHICKEN", "BONK", "ROAR", "TEASE" } },
	{ id = "groupeDepart", famille = "groupe", libelle = "Quelqu'un part, ou le groupe se sépare", annonce = "Un compagnon s'en va", question = "Dire au revoir ?", defaut = true,
		reserve = { "BYE", "WAVE", "THANK", "BOW", "SALUTE", "HUG", "CRY", "VIOLIN", "WHINE", "SHOO", "DANCE", "MOCK" } },
	{ id = "niveauGroupe", famille = "groupe", libelle = "Un compagnon gagne un niveau", annonce = "Un compagnon gagne un niveau", defaut = true,
		reserve = { "CONGRATULATE", "CHEER", "APPLAUD", "HIGHFIVE", "PRAISE", "COMMEND", "DING", "GOLFCLAP", "DANCE", "MOCK", "ROFL", "TICKLE" } },
	{ id = "butinGroupe", famille = "groupe", libelle = "Un compagnon gagne un objet rare", annonce = "Beau butin pour un compagnon", defaut = true,
		reserve = { "CONGRATULATE", "APPLAUD", "CHEER", "COMMEND", "HIGHFIVE", "GOLFCLAP", "DROOL", "BEG", "WHINE", "MOCK", "CRY", "VIOLIN" } },
	{ id = "boss", famille = "groupe", libelle = "Boss vaincu", annonce = "Boss vaincu !", question = "Fêter la victoire ?", defaut = true,
		reserve = { "VICTORY", "CHEER", "APPLAUD", "SALUTE", "HIGHFIVE", "PROUD", "DANCE", "ROAR", "FLEX", "GLOAT", "CHICKEN", "BURP", "TAUNT" } },
	{ id = "quete", famille = "groupe", libelle = "Quête rendue en groupe", annonce = "Quête terminée", question = "Fêter ça ?", defaut = false,
		note = "peut revenir souvent",
		reserve = { "CHEER", "VICTORY", "HIGHFIVE", "APPLAUD", "THANK", "HAPPY", "DANCE", "FLEX", "ROAR", "CHICKEN", "BURP" } },
}

-- La réserve de l'essai (bouton « Essayer » et /zant emote).
R.RESERVE_ESSAI = { "CHEER", "WAVE", "THANK", "BOW", "HELLO", "DANCE", "CHICKEN", "ROAR", "MOCK", "BURP", "RASP" }

function R.Trouver(id)
	for _, declencheur in ipairs(R.declencheurs) do
		if declencheur.id == id then return declencheur end
	end
	return nil
end

-- Les déclencheurs d'une famille, dans l'ordre de la table.
function R.DeLaFamille(famille)
	local liste = {}
	for _, declencheur in ipairs(R.declencheurs) do
		if declencheur.famille == famille then liste[#liste + 1] = declencheur end
	end
	return liste
end

-- Défauts pour ns.Reglages : { [id] = true/false }.
function R.Defauts()
	local defauts = {}
	for _, declencheur in ipairs(R.declencheurs) do defauts[declencheur.id] = declencheur.defaut end
	return defauts
end

-- Enlève des réglages enregistrés les déclencheurs qui n'existent plus (« mort », retiré le
-- 22/11/2026). Renvoie le nombre de clés enlevées. Une table illisible est laissée telle quelle.
function R.Nettoyer(declencheurs)
	if type(declencheurs) ~= "table" then return 0 end
	local perimes = {}
	for id in pairs(declencheurs) do
		if not R.Trouver(id) then perimes[#perimes + 1] = id end
	end
	for _, id in ipairs(perimes) do declencheurs[id] = nil end
	return #perimes
end

-- Un mort ou un fantôme ne peut pas faire d'émote : aucune proposition dans cet état.
-- `mortOuFantome` : true, false, ou nil quand le jeu ne le dit pas (valeur secrète) ; dans le
-- doute on propose, le clic ne fera simplement rien.
function R.EmotePossible(mortOuFantome)
	return mortOuFantome ~= true
end

local function borner(valeur, mini, maxi, defaut)
	valeur = tonumber(valeur)
	if not valeur then return defaut end
	return math.max(mini, math.min(maxi, valeur))
end

-- Durée d'affichage : un nombre entre DUREE_MIN et DUREE_MAX, sinon le défaut.
function R.Duree(valeur)
	return borner(valeur, R.DUREE_MIN, R.DUREE_MAX, R.DUREE_DEFAUT)
end

-- Pause entre deux propositions : un nombre entre PAUSE_MIN et PAUSE_MAX, sinon le défaut.
function R.Pause(valeur)
	return borner(valeur, R.PAUSE_MIN, R.PAUSE_MAX, R.PAUSE_DEFAUT)
end

-- Le ton s'il est connu, sinon le défaut.
function R.Ton(valeur)
	if PLANS[valeur] then return valeur end
	return R.TON_DEFAUT
end

---------------------------------------------------------------------------
-- Mémoire : { vues = { [clé] = heure }, selections = { [id] = dernier tirage }, derniere = heure }
---------------------------------------------------------------------------
function R.NouvelleMemoire()
	return { vues = {}, selections = {} }
end

function R.Cle(id, cible)
	return id .. ":" .. (cible or "")
end

function R.Repetee(memoire, cle, maintenant, delai)
	local derniere = memoire.vues[cle]
	return derniere ~= nil and maintenant - derniere < (delai or R.DELAI_REPETITION)
end

-- Note la proposition et oublie les très anciennes.
function R.Noter(memoire, cle, maintenant)
	for autre, heure in pairs(memoire.vues) do
		if maintenant - heure >= R.DELAI_OUBLI then memoire.vues[autre] = nil end
	end
	memoire.vues[cle] = maintenant
	memoire.derniere = maintenant
end

---------------------------------------------------------------------------
-- Tirage des émotes montrées
---------------------------------------------------------------------------
-- Renvoie jusqu'à R.MAX_CHOIX jetons : d'abord `premier` (ou la première émote de la réserve),
-- puis trois autres tirées dans la réserve selon le ton.
-- `hasard(n)` rend un entier de 1 à n (math.random par défaut) ; `disponible(jeton)` (facultatif)
-- dit si le jeu connaît cette émote : une émote inconnue du client n'est jamais montrée.
function R.Tirer(reserve, ton, hasard, premier, disponible)
	hasard = hasard or math.random
	local function utilisable(jeton)
		return R.EMOTES[jeton] ~= nil and (not disponible or disponible(jeton))
	end
	local choix, pris, sages, droles = {}, {}, {}, {}
	premier = premier or reserve[1]
	if premier and utilisable(premier) then
		choix[1] = premier
		pris[premier] = true
	end
	for _, jeton in ipairs(reserve) do
		if not pris[jeton] and utilisable(jeton) then
			pris[jeton] = true
			local liste = R.EMOTES[jeton][2] and droles or sages
			liste[#liste + 1] = jeton
		end
	end
	-- L'émote évidente manque sur ce client : une sage prend sa place.
	local plan = { #choix == 0 and "s" or nil }
	for _, sorte in ipairs(PLANS[R.Ton(ton)]) do plan[#plan + 1] = sorte end
	for _, sorte in ipairs(plan) do
		if #choix >= R.MAX_CHOIX or #sages + #droles == 0 then break end
		local liste
		if sorte == "x" then
			liste = hasard(#sages + #droles) <= #sages and sages or droles
		else
			liste = sorte == "s" and sages or droles
		end
		if #liste == 0 then liste = liste == sages and droles or sages end
		choix[#choix + 1] = table.remove(liste, hasard(#liste))
	end
	return choix
end

-- La même sélection, quel que soit l'ordre des boutons, a la même clé.
local function cleDeSelection(jetons)
	local copie = {}
	for i, jeton in ipairs(jetons) do copie[i] = jeton end
	table.sort(copie)
	return table.concat(copie, ",")
end

-- Tire une sélection différente de la précédente pour ce déclencheur, si la réserve le permet,
-- et la rend prête à afficher : { { jeton = , libelle = , drole = }, ... }.
local function selectionner(memoire, id, reserve, ton, jeton, outils)
	outils = outils or {}
	local jetons, cle
	for _ = 1, 6 do
		jetons = R.Tirer(reserve, ton, outils.hasard, jeton, outils.disponible)
		cle = cleDeSelection(jetons)
		if cle ~= memoire.selections[id] then break end
	end
	memoire.selections[id] = cle
	local choix = {}
	for i, tire in ipairs(jetons) do
		choix[i] = { jeton = tire, libelle = R.EMOTES[tire][1], drole = R.EMOTES[tire][2] == true }
	end
	return choix
end

---------------------------------------------------------------------------
-- Choix de la proposition
---------------------------------------------------------------------------
-- `demande` : { id = , cible = nom du joueur visé, detail = précision affichée, jeton = émote
--   évidente imposée } ; seul `id` est obligatoire.
-- `outils` (facultatif) : { hasard = , disponible = } (voir R.Tirer).
-- Renvoie une proposition { id, cible, libelle, titre, detail, question, choix }, ou nil et la raison.
function R.Choisir(reglages, memoire, maintenant, demande, outils)
	local id, cible, detail = demande.id, demande.cible, demande.detail
	local declencheur = R.Trouver(id)
	if not declencheur then return nil, "déclencheur inconnu" end
	if reglages.declencheurs[id] ~= true then return nil, "déclencheur désactivé" end
	if cible ~= nil and (type(cible) ~= "string" or cible == "") then return nil, "cible illisible" end
	if detail ~= nil and type(detail) ~= "string" then detail = nil end
	local pause = R.Pause(reglages.pause)
	if memoire.derniere and maintenant - memoire.derniere < pause then
		return nil, "moins de " .. pause .. " s depuis la proposition précédente"
	end
	local cle = R.Cle(id, cible)
	local delai = declencheur.repetition or R.DELAI_REPETITION
	if R.Repetee(memoire, cle, maintenant, delai) then return nil, "déjà proposé il y a moins de " .. delai .. " s" end
	local choix = selectionner(memoire, id, declencheur.reserve, reglages.ton, demande.jeton, outils)
	if #choix == 0 then return nil, "aucune émote de la réserve n'existe sur ce client" end
	R.Noter(memoire, cle, maintenant)
	return {
		id = id, cible = cible, libelle = declencheur.libelle, titre = declencheur.annonce or declencheur.libelle,
		detail = detail, question = declencheur.question, choix = choix,
	}
end

-- Proposition d'essai : hors déclencheurs, hors anti-répétition, hors pause.
function R.Essai(memoire, ton, jeton, outils)
	return { id = "essai", libelle = "Essai", titre = "Essai", choix = selectionner(memoire, "essai", R.RESERVE_ESSAI, ton, jeton, outils) }
end

---------------------------------------------------------------------------
-- Textes
---------------------------------------------------------------------------
-- La phrase sous le titre : « Une émote pour Untel ? », ou la question du déclencheur.
function R.Phrase(proposition)
	if proposition.cible then return "Une émote pour " .. proposition.cible .. " ?" end
	return proposition.question or "Faire une émote ?"
end

-- Le titre de la petite fenêtre et sa précision (« Boss vaincu ! », « Ragnaros »).
function R.Titre(proposition)
	return proposition.titre or proposition.libelle, proposition.detail
end

-- La commande que ce bouton tape à la place du joueur : « /merci Untel ».
-- `commandeDuJeu` : la commande dans la langue du client si elle est connue (« /merci »).
function R.Commande(jeton, cible, commandeDuJeu)
	return (commandeDuJeu or ("/" .. jeton:lower())) .. (cible and (" " .. cible) or "")
end

-- Résumé en une ligne, pour le mode debug : « Résurrection reçue, pour Nom : THANK, BOW ».
function R.Texte(proposition)
	local jetons = {}
	for i, choix in ipairs(proposition.choix) do jetons[i] = choix.jeton end
	local texte = proposition.libelle
	if proposition.detail then texte = texte .. " (" .. proposition.detail .. ")" end
	if proposition.cible then texte = texte .. ", pour " .. proposition.cible end
	return texte .. " : " .. table.concat(jetons, ", ")
end

---------------------------------------------------------------------------
-- Réponse à une émote reçue
---------------------------------------------------------------------------
-- Le jeu ne dit pas qui est visé ni quelle émote a été faite : seul le texte affiché le dit.
-- On dépend donc de la langue (français et anglais) : « vous » / « you » = je suis visé.
local MOTS_VISE = { "%f[%a]vous%f[%A]", "%f[%a]you%f[%A]" }

-- Morceau du texte (minuscules, sans accent initial) -> émote à répondre. Défaut : WAVE.
local REPONSES = {
	{ "remerci", "WELCOME" }, { "thank", "WELCOME" },
	{ "licit", "THANK" }, { "congrat", "THANK" }, { "applaud", "THANK" },
	{ "acclam", "CHEER" }, { "cheer", "CHEER" },
}

-- Renvoie le jeton à proposer en premier en réponse, ou nil si l'émote ne me vise pas.
function R.Reponse(texte)
	if type(texte) ~= "string" then return nil end
	local minuscules = texte:lower()
	local vise = false
	for _, motif in ipairs(MOTS_VISE) do
		if minuscules:find(motif) then vise = true end
	end
	if not vise then return nil end
	for _, paire in ipairs(REPONSES) do
		if minuscules:find(paire[1], 1, true) then return paire[2] end
	end
	return "WAVE"
end

---------------------------------------------------------------------------
-- Groupe : comparer deux relevés
---------------------------------------------------------------------------
-- Un relevé : { membres = { [GUID] = prénom, ou false s'il est illisible }, nombre = }.
-- Renvoie l'identifiant du déclencheur, le joueur visé (s'il est seul concerné et lisible) et,
-- quand le groupe n'existe plus, une précision ; ou nil si rien n'a changé.
-- `jeSuisChef` : true si le jeu dit que je mène le groupe (alors c'est l'autre qui arrive).
function R.ComparerGroupe(avant, apres, jeSuisChef)
	if type(avant) ~= "table" or type(apres) ~= "table" then return nil end
	local arrives, partis = {}, {}
	for guid, nom in pairs(apres.membres) do
		if avant.membres[guid] == nil then arrives[#arrives + 1] = nom end
	end
	for guid, nom in pairs(avant.membres) do
		if apres.membres[guid] == nil then partis[#partis + 1] = nom end
	end
	local seulArrive = #arrives == 1 and arrives[1] or nil
	local seulParti = #partis == 1 and partis[1] or nil
	if #arrives == 0 and #partis == 0 then return nil end
	if avant.nombre == 0 then
		if jeSuisChef == true and #arrives == 1 then return "groupeArrivee", seulArrive end
		return "groupeRejoint", seulArrive
	end
	if apres.nombre == 0 then return "groupeDepart", seulParti, "le groupe se sépare" end
	if #arrives > 0 then return "groupeArrivee", seulArrive end
	return "groupeDepart", seulParti
end

---------------------------------------------------------------------------
-- Butin et métiers
---------------------------------------------------------------------------
-- Transforme un format du jeu (« %s reçoit le butin : %s. ») en motif Lua ancré.
function R.MotifDeFormat(format)
	if type(format) ~= "string" or format == "" then return nil end
	local motif = format:gsub("%%%d+%$", "%%")               -- %1$s -> %s
	motif = motif:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")   -- caractères magiques
	motif = motif:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. motif .. "$"
end

function R.CorrespondA(texte, motifs)
	for _, motif in ipairs(motifs) do
		if texte:find(motif) then return true end
	end
	return false
end

-- Lit une ligne de butin : { id, nom, qualite (ou nil si le lien ne la dit pas) }, ou nil sans
-- lien d'objet. Même lecture que la Chronique (ChroniqueJournal.lua, J.LireButin).
function R.LireButin(texte)
	if type(texte) ~= "string" then return nil end
	local id = tonumber(texte:match("|Hitem:(%d+)"))
	if not id then return nil end
	return { id = id, nom = texte:match("|h%[(.-)%]|h"), qualite = tonumber(texte:match("|cnIQ(%d+):|Hitem:")) }
end

-- Le palier (75, 150, 225...) qu'un métier vient de franchir en passant de `avant` à `apres`,
-- ou nil. Un métier vu pour la première fois (`avant` inconnu) n'annonce rien.
function R.PalierFranchi(avant, apres)
	if type(avant) ~= "number" or type(apres) ~= "number" or apres <= avant then return nil end
	local palier = math.floor(apres / R.PALIER_METIER) * R.PALIER_METIER
	if palier > avant and palier > 0 then return palier end
	return nil
end

---------------------------------------------------------------------------
-- Fenêtre d'émotes (0.6.2) : recherche, filtres, préférées, dernières utilisées
---------------------------------------------------------------------------
R.MAX_RECENTES = 8 -- émotes récentes retenues (montrées en tête)

-- `rangee` : la ligne d'onglets où il se trouve (deux rangées, pour que tout tienne : D37).
R.FILTRES = {
	{ valeur = "toutes", texte = "Toutes", rangee = 1 },
	{ valeur = "actions", texte = "Action", rangee = 1 },
	{ valeur = "sages", texte = "Classiques", rangee = 1 }, -- « Sages » jugé « pas cool » par Virgile (D35)
	{ valeur = "droles", texte = "Drôles", rangee = 1 },
	{ valeur = "preferees", texte = "Préférées", rangee = 2 },
	{ valeur = "mes", texte = "Mes émotes", rangee = 2 },
}

-- Les onglets d'une rangée, dans l'ordre.
function R.FiltresDeLaRangee(rangee)
	local liste = {}
	for _, filtre in ipairs(R.FILTRES) do
		if filtre.rangee == rangee then liste[#liste + 1] = filtre end
	end
	return liste
end

---------------------------------------------------------------------------
-- Émotes personnalisées (D37) : un nom, jusqu'à R.MAX_ETAPES émotes du jeu lancées l'une après
-- l'autre, une phrase libre facultative (« /e … ») et l'écart en secondes entre deux émotes.
-- Rangées pour le compte : { nom = , etapes = { jetons }, phrase = (ou nil), ecart = }.
---------------------------------------------------------------------------
R.MAX_ETAPES = 5
R.MAX_CREATIONS = 40
R.MAX_NOM = 20
R.MAX_PHRASE = 100
R.ECART_DEFAUT = 2
R.ECARTS = {
	{ valeur = 0, texte = "0 s" }, { valeur = 1, texte = "1 s" },
	{ valeur = 2, texte = "2 s" }, { valeur = 3, texte = "3 s" },
}

local function sansBords(texte)
	return (texte:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- La phrase telle qu'elle partira : sans « | » (il ouvre un code de couleur ou de lien dans le
-- chat, que le jeu refuse dans un message), sans espaces au bord, coupée à R.MAX_PHRASE octets
-- sans couper une lettre accentuée. nil si elle est vide.
function R.NettoyerPhrase(texte)
	if type(texte) ~= "string" then return nil end
	texte = sansBords(texte:gsub("|", ""))
	if #texte > R.MAX_PHRASE then
		local fin = R.MAX_PHRASE
		-- Un octet de suite UTF-8 (128 à 191) ne commence pas une lettre : on recule jusqu'au début de la lettre.
		while fin > 0 and texte:byte(fin + 1) and texte:byte(fin + 1) >= 128 and texte:byte(fin + 1) < 192 do fin = fin - 1 end
		texte = sansBords(texte:sub(1, fin))
	end
	if texte == "" then return nil end
	return texte
end

function R.Ecart(valeur)
	for _, choix in ipairs(R.ECARTS) do
		if choix.valeur == valeur then return valeur end
	end
	return R.ECART_DEFAUT
end

-- Vérifie et rend une création prête à ranger, ou nil et la raison (en clair, pour l'éditeur).
function R.ValiderCreation(nom, etapes, phrase, ecart)
	nom = type(nom) == "string" and sansBords(nom:gsub("|", "")) or ""
	if nom == "" then return nil, "Donne-lui un nom." end
	local propres = {}
	for _, jeton in ipairs(type(etapes) == "table" and etapes or {}) do
		if R.EMOTES[jeton] and #propres < R.MAX_ETAPES then propres[#propres + 1] = jeton end
	end
	phrase = R.NettoyerPhrase(phrase)
	if #propres == 0 and not phrase then return nil, "Ajoute au moins une émote ou une phrase." end
	return { nom = nom, etapes = propres, phrase = phrase, ecart = R.Ecart(ecart) }
end

-- Ce que l'onglet « Mes émotes » montre : d'abord le bouton « + Nouvelle émote » (sauf pendant
-- une recherche), puis les créations dont le nom ou la phrase correspond à la recherche.
-- Chaque élément : { sorte = "nouvelle" } ou { sorte = "creation", index = , libelle = , creation = }.
function R.ListeCreations(creations, recherche)
	local liste = {}
	if R.SansAccents(recherche) == "" then
		liste[1] = { sorte = "nouvelle", libelle = "+ Nouvelle émote" }
	end
	for index, creation in ipairs(type(creations) == "table" and creations or {}) do
		if type(creation) == "table" and type(creation.nom) == "string"
			and R.Correspond(recherche, creation.nom, creation.phrase or "") then
			liste[#liste + 1] = { sorte = "creation", index = index, libelle = creation.nom, creation = creation }
		end
	end
	return liste
end

-- Le résumé d'une création : « Saluer → S'incliner → Danser ».
function R.ResumeCreation(creation)
	local noms = {}
	for i, jeton in ipairs(creation.etapes or {}) do
		noms[i] = R.EMOTES[jeton] and R.EMOTES[jeton][1] or jeton
	end
	return table.concat(noms, " → ")
end

-- Les émotes qui font ou disent quelque chose (animation ou voix), au-delà d'une ligne dans le
-- chat : la liste de Virgile, relevée en jeu (ses préférées au 24/11/2026, D36). Onglet « Action ».
R.ACTIONS = {
	APPLAUD = true, BEG = true, BOW = true, BYE = true, CHEER = true, CHICKEN = true, COMMEND = true,
	CONGRATULATE = true, CRY = true, DANCE = true, DRINK = true, FLEX = true, GLOAT = true, GOLFCLAP = true,
	GREET = true, GROVEL = true, HELLO = true, KISS = true, KNEEL = true, NOD = true, OOPS = true,
	RASP = true, ROAR = true, ROFL = true, SALUTE = true, SURRENDER = true, TAUNT = true, THANK = true,
	THREATEN = true, VICTORY = true, VIOLIN = true, WAVE = true, WELCOME = true, YAWN = true,
}

-- Lettres accentuées (UTF-8) et ligatures du français, en minuscules sans accent. Les octets
-- au-delà de 127 ne sont pas des caractères magiques des motifs Lua : gsub les cherche tels quels.
local SANS_ACCENT = {
	{ "à", "a" }, { "â", "a" }, { "ä", "a" }, { "á", "a" }, { "ã", "a" },
	{ "À", "a" }, { "Â", "a" }, { "Ä", "a" }, { "Á", "a" },
	{ "ç", "c" }, { "Ç", "c" },
	{ "é", "e" }, { "è", "e" }, { "ê", "e" }, { "ë", "e" },
	{ "É", "e" }, { "È", "e" }, { "Ê", "e" }, { "Ë", "e" },
	{ "î", "i" }, { "ï", "i" }, { "í", "i" }, { "ì", "i" }, { "Î", "i" }, { "Ï", "i" },
	{ "ô", "o" }, { "ö", "o" }, { "ó", "o" }, { "ò", "o" }, { "õ", "o" }, { "Ô", "o" }, { "Ö", "o" },
	{ "ù", "u" }, { "û", "u" }, { "ü", "u" }, { "ú", "u" }, { "Ù", "u" }, { "Û", "u" }, { "Ü", "u" },
	{ "ÿ", "y" }, { "ñ", "n" }, { "Ñ", "n" },
	{ "œ", "oe" }, { "Œ", "oe" }, { "æ", "ae" }, { "Æ", "ae" },
	{ "’", "'" },
}

-- Le texte en minuscules, sans accents ni espaces au bord : ce que la recherche compare.
function R.SansAccents(texte)
	if type(texte) ~= "string" then return "" end
	for _, paire in ipairs(SANS_ACCENT) do texte = texte:gsub(paire[1], paire[2]) end
	return (texte:lower():gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Vrai si chaque mot de la recherche se trouve dans le libellé ou dans la commande.
-- Une recherche vide laisse tout passer.
function R.Correspond(recherche, libelle, commande)
	local cherche = R.SansAccents(recherche)
	if cherche == "" then return true end
	local cible = R.SansAccents(libelle) .. " " .. R.SansAccents(commande)
	for mot in cherche:gmatch("%S+") do
		if not cible:find(mot, 1, true) then return false end
	end
	return true
end

-- Note une émote envoyée en tête des récentes (sans doublon, au plus R.MAX_RECENTES).
-- `recentes` : une liste de jetons, modifiée sur place et renvoyée.
function R.NoterRecente(recentes, jeton)
	if type(recentes) ~= "table" or type(jeton) ~= "string" then return recentes end
	for i = #recentes, 1, -1 do
		if recentes[i] == jeton then table.remove(recentes, i) end
	end
	table.insert(recentes, 1, jeton)
	while #recentes > R.MAX_RECENTES do table.remove(recentes) end
	return recentes
end

-- La liste que la fenêtre montre, dans l'ordre : d'abord les récentes (de la plus récente à la
-- plus ancienne), puis les autres par ordre alphabétique de libellé (sans accents).
-- `options` : { filtre = (valeur de R.FILTRES), recherche = texte, preferees = { [jeton] = true },
--   recentes = { jetons }, disponible = function(jeton) (facultatif : émote connue du client),
--   commandeDe = function(jeton) (facultatif : commande dans la langue du client) }.
-- Chaque élément : { jeton, libelle, drole, action, commande, preferee, recente }.
function R.ListeFenetre(options)
	options = options or {}
	local filtre = options.filtre or "toutes"
	local preferees = type(options.preferees) == "table" and options.preferees or {}
	local rangRecente = {}
	if type(options.recentes) == "table" then
		for rang, jeton in ipairs(options.recentes) do
			if rangRecente[jeton] == nil then rangRecente[jeton] = rang end
		end
	end
	local liste = {}
	for jeton, fiche in pairs(R.EMOTES) do
		local drole = fiche[2] == true
		local action = R.ACTIONS[jeton] == true
		local garde = (filtre == "toutes") or (filtre == "sages" and not drole) or (filtre == "droles" and drole)
			or (filtre == "actions" and action) or (filtre == "preferees" and preferees[jeton] == true)
		if garde and (not options.disponible or options.disponible(jeton)) then
			local commande = R.Commande(jeton, nil, options.commandeDe and options.commandeDe(jeton) or nil)
			if R.Correspond(options.recherche, fiche[1], commande) then
				liste[#liste + 1] = {
					jeton = jeton, libelle = fiche[1], drole = drole, action = action, commande = commande,
					preferee = preferees[jeton] == true, recente = rangRecente[jeton] ~= nil,
					tri = R.SansAccents(fiche[1]), rang = rangRecente[jeton],
				}
			end
		end
	end
	table.sort(liste, function(a, b)
		if a.rang and b.rang then return a.rang < b.rang end
		if a.rang or b.rang then return a.rang ~= nil end
		if a.tri ~= b.tri then return a.tri < b.tri end
		return a.jeton < b.jeton
	end)
	return liste
end
