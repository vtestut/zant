-- zant, Chronique, journal : logique pure. Aucun appel au jeu ici (seul `date`, le
-- os.date du client), pour que tout soit vérifiable hors du jeu.
--
-- Données (par personnage, ZantCharDB.chronique) :
--   entrees   = liste chronologique de { t = heure serveur, type = "...", ... }
--               types d'origine : "niveau", "mort", "entree", "sortie", "boss", "butin"
--               types ajoutés (version 2) : "zone" (première visite d'une région), "decouverte"
--               (lieu découvert), "hautfait", "metier" (palier franchi), "quete" (quête notable),
--               "groupe" (premier groupe avec un joueur), "capture" (capture d'écran), "note"
--               (ligne écrite par le joueur). Une "entree" peut porter `premiere = true`.
--   zones     = { ["nom de zone"] = secondes cumulées }
--   sessions  = liste de { debut = relevé, fin = relevé }, relevé = { t, cuivre, niveau, xp }
--               fin.sur = true : relevé de fin fiable (tenu pendant le jeu, zant 0.5.3 et après) ;
--               fin.repare = true : fin fausse d'avant la 0.5.3, recalculée (voir J.ReparerSessions)
--               (format inchangé : la page Économie le lit)
--   compteurs = { morts, boss } : tenus à part, ils ne dépendent pas du plafond
--   version   = 2 une fois les données d'avant passées par J.Migrer
--   vus       = { zones = { [nom] = true }, instances = { [nom] = true }, joueurs = { [clé] = heure } }
--   metiers   = { [nom du métier] = dernier rang connu }
--   resumes   = { ["AAAAMMJJ"] = { t = , total = , [type] = nombre } } : ce qui a été retiré du
--               journal par le plafond, compté par jour
--   masques   = { [id de sorte] = true } : sortes cachées dans la page (choix du joueur)
local _, ns = ...

local J = {}
ns.ChroniqueJournal = J

J.QUALITE_RARE = 3   -- Enum.ItemQuality.Rare (ItemQualitiesDocumentation.lua:16)
J.QUALITE_EPIQUE = 4 -- Enum.ItemQuality.Epic (ItemQualitiesDocumentation.lua:17)
J.VERSION = 2
J.ANCIEN_PLAFOND = 3000
J.PLAFOND_DEFAUT = 2000
J.MAX_JOUEURS = 300
J.PALIER_METIER = 75
J.MAX_NOTE = 200
local PLAFOND_MINI = 10

-- Indices = Enum.ItemQuality (ItemQualitiesDocumentation.lua:13-20).
local NOMS_QUALITE = { [0] = "médiocre", "commun", "inhabituel", "rare", "épique", "légendaire", "artefact", "héritage" }
-- Clés = instanceType de GetInstanceInfo ; une clé inconnue est affichée telle quelle.
local NOMS_INSTANCE = { party = "donjon", raid = "raid", pvp = "champ de bataille", arena = "arène", scenario = "scénario" }
local ARTICLES_INSTANCE = { party = "le donjon", raid = "le raid", pvp = "le champ de bataille", arena = "l'arène", scenario = "le scénario" }
local NOMS_QUETE = { elite = "une quête élite", groupe = "une quête de groupe", donjon = "une quête de donjon", raid = "une quête de raid" }

local JOURS = { "Dimanche", "Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi" }
local MOIS = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre" }

-- Les sortes de moments, dans l'ordre des boutons de la page. Chacune se cache d'un clic.
J.SORTES = {
	{ id = "niveaux", libelle = "Niveaux", types = { "niveau" } },
	{ id = "morts", libelle = "Morts", types = { "mort" } },
	{ id = "boss", libelle = "Boss", types = { "boss" } },
	{ id = "butin", libelle = "Butin", types = { "butin" } },
	{ id = "instances", libelle = "Donjons", types = { "entree", "sortie" } },
	{ id = "lieux", libelle = "Lieux", types = { "zone", "decouverte" } },
	{ id = "hautsfaits", libelle = "Hauts faits", types = { "hautfait" } },
	{ id = "metiers", libelle = "Métiers", types = { "metier" } },
	{ id = "quetes", libelle = "Quêtes", types = { "quete" } },
	{ id = "groupe", libelle = "Groupe", types = { "groupe" } },
	{ id = "captures", libelle = "Captures", types = { "capture" } },
	{ id = "notes", libelle = "Notes", types = { "note" } },
}

local SORTE_DU_TYPE = {}
for _, sorte in ipairs(J.SORTES) do
	for _, genre in ipairs(sorte.types) do SORTE_DU_TYPE[genre] = sorte.id end
end

-- Ce que le plafond ne retire jamais : rare, et c'est le cœur du journal.
local GARDES = { niveau = true, note = true, hautfait = true }

---------------------------------------------------------------------------
-- Liens d'objets et lignes de butin
---------------------------------------------------------------------------

-- Qualité lue dans le lien lui-même : |cnIQ<qualité>:|Hitem:...|h[Nom]|h|r
-- (Blizzard_Colors/Mainline/ColorManager.lua:289-291). nil si le lien n'a pas cette forme.
function J.QualiteDuLien(lien)
	if type(lien) ~= "string" then return nil end
	return tonumber(lien:match("|cnIQ(%d+):|Hitem:"))
end

-- Lit une ligne de butin. Renvoie { id, nom, qualite (ou nil), nombre }, ou nil sans lien d'objet.
function J.LireButin(texte)
	if type(texte) ~= "string" then return nil end
	local id = tonumber(texte:match("|Hitem:(%d+)"))
	if not id then return nil end
	return {
		id = id,
		nom = texte:match("|h%[(.-)%]|h"),
		qualite = J.QualiteDuLien(texte),
		nombre = tonumber(texte:match("|h|rx(%d+)")) or 1,
	}
end

-- Transforme un format du jeu (« Vous recevez le butin : %s. ») en motif Lua ancré.
function J.MotifDeFormat(format)
	if type(format) ~= "string" or format == "" then return nil end
	local motif = format:gsub("%%%d+%$", "%%")               -- %1$s -> %s
	motif = motif:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")   -- caractères magiques
	motif = motif:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. motif .. "$"
end

function J.CorrespondA(texte, motifs)
	for _, motif in ipairs(motifs) do
		if texte:find(motif) then return true end
	end
	return false
end

-- Le premier morceau capturé par le premier motif qui convient (le nom du lieu dans
-- « Découverte de %s : %d points d'expérience »), ou nil.
function J.Extraire(texte, motifs)
	if type(texte) ~= "string" then return nil end
	for _, motif in ipairs(motifs) do
		local trouve = texte:match(motif)
		if trouve and trouve ~= "" then return trouve end
	end
	return nil
end

---------------------------------------------------------------------------
-- Dates
---------------------------------------------------------------------------

-- « 20261122 » : sert de clé de jour, et se trie comme du texte.
function J.CleJour(t)
	return date("%Y%m%d", t)
end

-- « Samedi 22 novembre 2026 ». Les noms sont écrits ici : `date("%A")` suit la langue du système.
function J.Jour(t)
	local d = date("*t", t)
	return ("%s %d %s %d"):format(JOURS[d.wday] or "?", d.day, MOIS[d.month] or "?", d.year)
end

function J.Heure(t)
	return date("%H:%M", t)
end

-- Le nom que le jeu donne au fichier d'une capture prise à cet instant :
-- WoWScrnShot_MMJJAA_HHMMSS.jpg (constaté dans le dossier Screenshots le 23/11/2026).
function J.NomDeCapture(t)
	return "WoWScrnShot_" .. date("%m%d%y_%H%M%S", t) .. ".jpg"
end

---------------------------------------------------------------------------
-- Entrées et plafond
---------------------------------------------------------------------------

-- Compte dans le résumé du jour une entrée qu'on retire.
local function resumer(resumes, entree)
	if type(resumes) ~= "table" or type(entree.t) ~= "number" then return end
	local cle = J.CleJour(entree.t)
	local jour = resumes[cle]
	if type(jour) ~= "table" then
		jour = { t = entree.t, total = 0 }
		resumes[cle] = jour
	end
	jour.total = (jour.total or 0) + 1
	local genre = tostring(entree.type)
	jour[genre] = (type(jour[genre]) == "number" and jour[genre] or 0) + 1
end

-- Au-delà du plafond : on retire la plus ancienne entrée qui n'est ni un gain de niveau, ni une
-- note du joueur, ni un haut fait (ceux-là restent toujours). Avec `resumes`, chaque entrée
-- retirée est comptée dans le résumé de son jour. Renvoie le nombre d'entrées retirées.
function J.Plafonner(entrees, plafond, resumes)
	plafond = math.max(tonumber(plafond) or J.PLAFOND_DEFAUT, PLAFOND_MINI)
	local retirees = 0
	local i = 1
	while #entrees > plafond and i <= #entrees do
		local entree = entrees[i]
		if type(entree) == "table" and GARDES[entree.type] then
			i = i + 1
		else
			if type(entree) == "table" then resumer(resumes, entree) end
			table.remove(entrees, i)
			retirees = retirees + 1
		end
	end
	return retirees
end

-- Ajoute une entrée, tient les compteurs, applique le plafond. Renvoie l'entrée.
function J.Ajouter(donnees, entree)
	donnees.entrees[#donnees.entrees + 1] = entree
	local compteurs = donnees.compteurs
	if entree.type == "mort" then
		compteurs.morts = compteurs.morts + 1
	elseif entree.type == "boss" and entree.reussite then
		compteurs.boss = compteurs.boss + 1
	end
	J.Plafonner(donnees.entrees, donnees.plafond, donnees.resumes)
	return entree
end

-- Met les données d'avant (version 1 : zant 0.5.3 et plus ancien) au format courant, sans rien
-- perdre : ce qui est déjà visité ne sera pas annoncé comme une première fois. Sans effet la
-- deuxième fois. Renvoie vrai si quelque chose a été fait.
function J.Migrer(donnees)
	if type(donnees) ~= "table" then return false end
	if type(donnees.entrees) ~= "table" then donnees.entrees = {} end
	if type(donnees.zones) ~= "table" then donnees.zones = {} end
	if type(donnees.sessions) ~= "table" then donnees.sessions = {} end
	if type(donnees.compteurs) ~= "table" then donnees.compteurs = {} end
	if type(donnees.compteurs.morts) ~= "number" then donnees.compteurs.morts = 0 end
	if type(donnees.compteurs.boss) ~= "number" then donnees.compteurs.boss = 0 end
	if type(donnees.vus) ~= "table" then donnees.vus = {} end
	for _, cle in ipairs({ "zones", "instances", "joueurs" }) do
		if type(donnees.vus[cle]) ~= "table" then donnees.vus[cle] = {} end
	end
	for _, cle in ipairs({ "metiers", "resumes", "masques" }) do
		if type(donnees[cle]) ~= "table" then donnees[cle] = {} end
	end
	if (tonumber(donnees.version) or 1) >= J.VERSION then return false end
	for nom in pairs(donnees.zones) do donnees.vus.zones[nom] = true end
	for _, entree in ipairs(donnees.entrees) do
		if type(entree) == "table" and entree.type == "entree" and type(entree.nom) == "string" then
			donnees.vus.instances[entree.nom] = true
		end
	end
	-- L'ancien plafond par défaut devient le nouveau ; un plafond choisi à la main est gardé.
	if donnees.plafond == nil or donnees.plafond == J.ANCIEN_PLAFOND then donnees.plafond = J.PLAFOND_DEFAUT end
	donnees.version = J.VERSION
	return true
end

-- Garde au plus `maximum` clés dans une table { [clé] = heure }, en retirant les plus anciennes.
function J.BornerVus(vus, maximum)
	local liste = {}
	for cle, t in pairs(vus) do liste[#liste + 1] = { cle = cle, t = tonumber(t) or 0 } end
	if #liste <= maximum then return 0 end
	table.sort(liste, function(a, b)
		if a.t ~= b.t then return a.t < b.t end
		return tostring(a.cle) < tostring(b.cle)
	end)
	local retirees = #liste - maximum
	for i = 1, retirees do vus[liste[i].cle] = nil end
	return retirees
end

-- Le palier (75, 150, 225...) qu'un métier vient de franchir en passant de `avant` à `apres`,
-- ou nil. Un métier vu pour la première fois (`avant` inconnu) n'annonce rien.
function J.PalierFranchi(avant, apres, pas)
	pas = pas or J.PALIER_METIER
	if type(avant) ~= "number" or type(apres) ~= "number" or apres <= avant then return nil end
	local palier = math.floor(apres / pas) * pas
	if palier > avant and palier > 0 then return palier end
	return nil
end

-- Une ligne libre écrite par le joueur : sans retour à la ligne ni code de couleur (« | »),
-- bornée à J.MAX_NOTE caractères. nil si elle est vide.
function J.NettoyerNote(texte)
	if type(texte) ~= "string" then return nil end
	texte = texte:gsub("[%c|]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	if #texte > J.MAX_NOTE then
		-- La borne compte des caractères, comme la zone de saisie, pas des octets : en UTF-8 un
		-- caractère commence par un octet hors de 128 à 191, les octets de suite sont dedans.
		local caracteres = 0
		for i = 1, #texte do
			local octet = texte:byte(i)
			if octet < 128 or octet >= 192 then
				caracteres = caracteres + 1
				if caracteres > J.MAX_NOTE then
					texte = texte:sub(1, i - 1):gsub(" $", "")
					break
				end
			end
		end
	end
	if texte == "" then return nil end
	return texte
end

---------------------------------------------------------------------------
-- Temps par zone
---------------------------------------------------------------------------

function J.CumulerZone(zones, zone, secondes)
	if type(zone) ~= "string" or zone == "" then return end
	if type(secondes) ~= "number" or secondes <= 0 then return end
	zones[zone] = (zones[zone] or 0) + secondes
end

-- Les `n` zones où l'on a passé le plus de temps : liste de { nom = , secondes = }.
function J.ZonesLesPlusLongues(zones, n)
	local liste = {}
	for nom, secondes in pairs(zones) do liste[#liste + 1] = { nom = nom, secondes = secondes } end
	table.sort(liste, function(a, b)
		if a.secondes ~= b.secondes then return a.secondes > b.secondes end
		return a.nom < b.nom
	end)
	for i = #liste, n + 1, -1 do liste[i] = nil end
	return liste
end

---------------------------------------------------------------------------
-- Sessions : fins fausses d'avant la 0.5.3
---------------------------------------------------------------------------

-- Jusqu'à la 0.5.2, la fin était lue à PLAYER_LOGOUT, où le jeu rend 0 cuivre et 0 XP quand on
-- quitte vraiment. Une fin « 0 cuivre, 0 XP » sans la marque `sur`, après un début qui n'était
-- pas à zéro, est une de ces lectures fausses. (Même règle dans EconomieCalculs.lua.)
function J.FinDouteuse(session)
	local debut, fin = session.debut, session.fin
	if type(debut) ~= "table" or type(fin) ~= "table" or fin.sur then return false end
	return fin.cuivre == 0 and fin.xp == 0 and (debut.cuivre ~= 0 or debut.xp ~= 0)
end

-- Recalcule les fins fausses : l'or, le niveau et l'expérience d'un personnage ne changent pas
-- hors ligne, donc la vraie fin d'une session est le début de la suivante. L'heure de fin, elle,
-- était juste et reste. La dernière session de la liste n'a pas de suivante : elle n'est pas
-- touchée (la page Économie l'affiche comme inconnue). Renvoie le nombre de fins recalculées.
function J.ReparerSessions(sessions)
	local reparees = 0
	for i = 1, #sessions - 1 do
		local session, suivante = sessions[i], sessions[i + 1]
		if type(session) == "table" and type(suivante) == "table" and J.FinDouteuse(session) then
			local debut = suivante.debut
			if type(debut) == "table" and type(debut.cuivre) == "number" and type(debut.niveau) == "number" and type(debut.xp) == "number" then
				local fin = session.fin
				fin.cuivre, fin.niveau, fin.xp = debut.cuivre, debut.niveau, debut.xp
				fin.repare, fin.sur = true, true
				reparees = reparees + 1
			end
		end
	end
	return reparees
end

-- Les séances de jeu, de la plus ancienne à la plus récente : { debut = heure, fin = heure ou nil }.
-- Un rechargement de l'interface (`recharge`) prolonge la séance d'avant au lieu d'en ouvrir une.
-- Lecture seule : les sessions ne sont pas modifiées.
function J.Seances(sessions)
	local seances = {}
	if type(sessions) ~= "table" then return seances end
	for _, session in ipairs(sessions) do
		if type(session) == "table" and type(session.debut) == "table" and type(session.debut.t) == "number" then
			local fin = type(session.fin) == "table" and type(session.fin.t) == "number" and session.fin.t or nil
			local derniere = seances[#seances]
			if session.recharge and derniere then
				derniere.fin = fin
			else
				seances[#seances + 1] = { debut = session.debut.t, fin = fin }
			end
		end
	end
	return seances
end

-- Le temps de jeu noté, en secondes : la somme des séances. La dernière, si elle est encore
-- ouverte, compte jusqu'à `maintenant` (à donner seulement si le module enregistre).
function J.TempsDeJeu(sessions, maintenant)
	local seances = J.Seances(sessions)
	local total = 0
	for i, seance in ipairs(seances) do
		local fin = seance.fin
		if not fin and i == #seances and type(maintenant) == "number" then fin = maintenant end
		if fin and fin > seance.debut then total = total + (fin - seance.debut) end
	end
	return total
end

---------------------------------------------------------------------------
-- Textes
---------------------------------------------------------------------------

function J.Duree(secondes)
	secondes = math.floor(tonumber(secondes) or 0)
	if secondes < 60 then return secondes .. " s" end
	local minutes = math.floor(secondes / 60)
	if minutes < 60 then return minutes .. " min" end
	return math.floor(minutes / 60) .. " h " .. (minutes % 60) .. " min"
end

local function lieu(entree)
	if entree.zone and entree.sousZone and entree.sousZone ~= "" then return entree.zone .. ", " .. entree.sousZone end
	return entree.zone
end

-- Le lieu d'une entrée, pour la colonne de droite du journal ; "" si inconnu.
function J.Lieu(entree)
	local texte = lieu(entree) or ""
	if entree.type == "capture" and type(entree.x) == "number" and type(entree.y) == "number" then
		local coordonnees = (("%.1f / %.1f"):format(entree.x, entree.y):gsub("%.", ","))
		texte = (texte ~= "" and (texte .. " — ") or "") .. coordonnees
	end
	return texte
end

local function nomObjet(entree)
	local nom = entree.nom or ("objet " .. tostring(entree.id))
	if (entree.nombre or 1) > 1 then nom = nom .. " x" .. entree.nombre end
	return nom
end

-- Une entrée en une phrase de carnet de voyage, sans la date (« Tu as atteint le niveau 31. »).
-- Les phrases évitent les accords : le personnage peut être un homme ou une femme.
function J.Phrase(entree)
	local genre = entree.type
	if genre == "niveau" then
		return "Tu as atteint le niveau " .. tostring(entree.niveau) .. "."
	elseif genre == "mort" then
		if entree.sousZone and entree.sousZone ~= "" then return "Tu as perdu la vie près de : " .. entree.sousZone .. "." end
		return "Tu as perdu la vie."
	elseif genre == "entree" then
		local quoi = ARTICLES_INSTANCE[entree.genre] or "l'instance"
		return (entree.premiere and "Première entrée dans " or "Entrée dans ") .. quoi .. " « " .. tostring(entree.nom) .. " »."
	elseif genre == "sortie" then
		return "Tu as quitté « " .. tostring(entree.nom) .. " »."
	elseif genre == "boss" then
		if entree.reussite then return "Tu as vaincu " .. tostring(entree.nom) .. "." end
		return tostring(entree.nom) .. " t'a résisté."
	elseif genre == "butin" then
		return "Tu as reçu un objet " .. (NOMS_QUALITE[entree.qualite] or "remarquable") .. " : " .. nomObjet(entree) .. "."
	elseif genre == "zone" then
		return "Tu as découvert une nouvelle région : " .. tostring(entree.nom) .. "."
	elseif genre == "decouverte" then
		return "Tu as découvert un lieu : " .. tostring(entree.nom) .. "."
	elseif genre == "hautfait" then
		return "Tu as accompli un haut fait : " .. tostring(entree.nom) .. "."
	elseif genre == "metier" then
		return "Ton métier progresse : " .. tostring(entree.nom) .. " atteint " .. tostring(entree.rang) .. "."
	elseif genre == "quete" then
		return "Tu as terminé " .. (NOMS_QUETE[entree.genre] or "une quête") .. " : " .. tostring(entree.nom) .. "."
	elseif genre == "groupe" then
		return "Tu as fait équipe avec " .. tostring(entree.nom) .. " pour la première fois."
	elseif genre == "capture" then
		local phrase = entree.auto and "Capture d'écran automatique" or "Tu as pris une capture d'écran"
		if entree.fichier then phrase = phrase .. " : " .. entree.fichier end
		return phrase .. "."
	elseif genre == "note" then
		return "Note : « " .. tostring(entree.texte) .. " »"
	end
	return tostring(genre)
end

-- Une entrée en une ligne de texte français, avec la date (commande /zant chronique, accueil).
function J.Formater(entree)
	local quoi
	if entree.type == "niveau" then
		quoi = "niveau " .. tostring(entree.niveau) .. " atteint"
		if entree.zone then quoi = quoi .. " (" .. entree.zone .. ")" end
		if entree.capture then quoi = quoi .. ", capture d'écran" end
	elseif entree.type == "mort" then
		quoi = "mort au niveau " .. tostring(entree.niveau)
		if lieu(entree) then quoi = quoi .. " : " .. lieu(entree) end
	elseif entree.type == "entree" or entree.type == "sortie" then
		quoi = (entree.type == "entree" and "entrée : " or "sortie : ") .. tostring(entree.nom)
		if entree.genre then quoi = quoi .. " (" .. (NOMS_INSTANCE[entree.genre] or entree.genre) .. ")" end
	elseif entree.type == "boss" then
		quoi = (entree.reussite and "boss vaincu : " or "échec contre ") .. tostring(entree.nom)
	elseif entree.type == "butin" then
		quoi = "butin " .. (NOMS_QUALITE[entree.qualite] or "remarquable") .. " : " .. nomObjet(entree)
	elseif entree.type == "zone" then
		quoi = "nouvelle région : " .. tostring(entree.nom)
	elseif entree.type == "decouverte" then
		quoi = "lieu découvert : " .. tostring(entree.nom)
	elseif entree.type == "hautfait" then
		quoi = "haut fait : " .. tostring(entree.nom)
	elseif entree.type == "metier" then
		quoi = "métier : " .. tostring(entree.nom) .. " atteint " .. tostring(entree.rang)
	elseif entree.type == "quete" then
		quoi = "quête terminée : " .. tostring(entree.nom)
	elseif entree.type == "groupe" then
		quoi = "premier groupe avec " .. tostring(entree.nom)
	elseif entree.type == "capture" then
		quoi = "capture d'écran"
		if lieu(entree) then quoi = quoi .. " : " .. lieu(entree) end
	elseif entree.type == "note" then
		quoi = "note : " .. tostring(entree.texte)
	else
		quoi = tostring(entree.type)
	end
	return date("%d/%m/%Y %H:%M", entree.t) .. " — " .. quoi
end

---------------------------------------------------------------------------
-- Le récit : ce que la page affiche, ligne par ligne
---------------------------------------------------------------------------

-- [type] = true pour chaque type caché par les sortes coupées (`masques` : { [id de sorte] = true }).
function J.TypesCaches(masques)
	local caches = {}
	if type(masques) ~= "table" then return caches end
	for _, sorte in ipairs(J.SORTES) do
		if masques[sorte.id] then
			for _, genre in ipairs(sorte.types) do caches[genre] = true end
		end
	end
	return caches
end

local function minuscules(texte)
	return tostring(texte):lower()
end

local NOMS_RESUME = {
	{ "mort", "mort", "morts" }, { "boss", "combat de boss", "combats de boss" }, { "butin", "butin", "butins" },
	{ "entree", "entrée en donjon", "entrées en donjon" }, { "zone", "nouvelle région", "nouvelles régions" },
	{ "decouverte", "lieu découvert", "lieux découverts" }, { "metier", "palier de métier", "paliers de métier" },
	{ "quete", "quête notable", "quêtes notables" }, { "groupe", "nouveau compagnon", "nouveaux compagnons" },
	{ "capture", "capture d'écran", "captures d'écran" },
}

-- Le résumé d'un jour dont le détail a été retiré : « 3 morts, 12 butins ».
function J.TexteResume(resume)
	local morceaux = {}
	for _, nom in ipairs(NOMS_RESUME) do
		local n = resume[nom[1]]
		if type(n) == "number" and n > 0 then morceaux[#morceaux + 1] = n .. " " .. (n > 1 and nom[3] or nom[2]) end
	end
	if #morceaux == 0 then
		local total = tonumber(resume.total) or 0
		return total .. " moment" .. (total > 1 and "s" or "")
	end
	return table.concat(morceaux, ", ")
end

local function texteSeance(seance, jour)
	local debut = J.Heure(seance.debut)
	if J.CleJour(seance.debut) ~= jour then debut = "la veille à " .. debut end
	if not seance.fin then return "Séance de jeu commencée à " .. debut end
	return ("Séance de jeu de %s à %s (%s)"):format(debut, J.Heure(seance.fin), J.Duree(seance.fin - seance.debut))
end

-- Captures d'écran voisines : à l'affichage seulement, plusieurs captures prises à la main dans la
-- même séance, au même endroit et à peu de temps les unes des autres tiennent sur une seule ligne.
-- Les captures automatiques (niveau gagné, boss vaincu) gardent chacune la leur.
J.ECART_CAPTURES = 300   -- secondes entre deux captures, au plus, pour rester sur la même ligne
J.MAX_FICHIERS = 12      -- noms de fichiers listés dans l'infobulle d'une ligne regroupée

local function captureLibre(entree)
	return entree.type == "capture" and not entree.auto
end

-- « 6 captures d'écran, de 20:01 à 20:07. » ; dans la même minute : « 2 captures d'écran à 20:35. »
function J.PhraseCaptures(nombre, debut, fin)
	local de, a = J.Heure(debut), J.Heure(fin)
	if de == a then return ("%d captures d'écran à %s."):format(nombre, de) end
	return ("%d captures d'écran, de %s à %s."):format(nombre, de, a)
end

-- Les noms de fichiers d'une ligne regroupée, de la première capture à la dernière : au plus
-- `maximum` noms (J.MAX_FICHIERS par défaut), puis le nombre de ceux qui ne sont pas listés.
function J.FichiersDeCaptures(captures, maximum)
	maximum = maximum or J.MAX_FICHIERS
	local noms, reste = {}, 0
	if type(captures) ~= "table" then return noms, reste end
	for _, entree in ipairs(captures) do
		if type(entree) == "table" and type(entree.fichier) == "string" then
			if #noms < maximum then noms[#noms + 1] = entree.fichier else reste = reste + 1 end
		end
	end
	return noms, reste
end

-- Range la capture `entree` (plus ancienne) dans la ligne `ligne` (plus récente) si elles sont
-- voisines. Renvoie vrai si c'est fait. Seule la ligne, créée par J.Recit, est modifiée.
local function regrouperCapture(ligne, entree)
	if not ligne or ligne.sorte ~= "moment" or not captureLibre(entree) or not captureLibre(ligne.entree) then return false end
	local recente = ligne.entree
	if recente.zone ~= entree.zone or recente.sousZone ~= entree.sousZone then return false end
	local premiere = ligne.captures and ligne.captures[1] or recente
	local ecart = premiere.t - entree.t
	if ecart < 0 or ecart > J.ECART_CAPTURES then return false end
	if not ligne.captures then ligne.captures = { recente } end
	table.insert(ligne.captures, 1, entree)
	ligne.phrase = J.PhraseCaptures(#ligne.captures, entree.t, recente.t)
	return true
end

-- Les lignes du journal, du plus récent au plus ancien : par jour, puis par séance de jeu.
-- options : { masques = { [id de sorte] = true }, mot = "texte cherché" }
-- Chaque ligne : { sorte = "jour", texte = } | { sorte = "seance", texte = }
--              | { sorte = "moment", entree = , heure = , phrase = , lieu = }
--              | { sorte = "resume", texte = }
-- Une ligne de captures regroupées porte en plus `captures` : ses entrées, de la plus ancienne à
-- la plus récente ; `entree`, `heure` et `lieu` sont ceux de la plus récente.
-- Renvoie les lignes et le nombre de moments retenus (chaque capture compte). Ne modifie rien.
function J.Recit(donnees, options)
	options = options or {}
	local lignes, moments = {}, 0
	if type(donnees) ~= "table" or type(donnees.entrees) ~= "table" then return lignes, moments end
	local caches = J.TypesCaches(options.masques)
	local mot = type(options.mot) == "string" and minuscules(options.mot) or ""
	local seances = J.Seances(donnees.sessions)
	local iSeance = #seances

	-- Les jours qui n'ont plus qu'un résumé, du plus récent au plus ancien. Pas pendant une recherche.
	local clesResume = {}
	if mot == "" and type(donnees.resumes) == "table" then
		for cle, resume in pairs(donnees.resumes) do
			if type(cle) == "string" and type(resume) == "table" then clesResume[#clesResume + 1] = cle end
		end
		table.sort(clesResume, function(a, b) return a > b end)
	end
	local iResume = 1
	local function ligneResume(cle)
		local resume = donnees.resumes[cle]
		lignes[#lignes + 1] = { sorte = "resume", texte = "Détail plus ancien retiré pour garder le journal léger : " .. J.TexteResume(resume) .. "." }
	end
	-- Écrit les jours à résumé seul plus récents que `cle` (tous si `cle` est nil).
	local function resumesAvant(cle)
		while clesResume[iResume] and (cle == nil or clesResume[iResume] > cle) do
			local resume = donnees.resumes[clesResume[iResume]]
			lignes[#lignes + 1] = { sorte = "jour", texte = type(resume.t) == "number" and J.Jour(resume.t) or clesResume[iResume] }
			ligneResume(clesResume[iResume])
			iResume = iResume + 1
		end
	end

	local jourCourant, seanceCourante, resumeDuJour
	local function fermerJour()
		if resumeDuJour then ligneResume(resumeDuJour) end
		resumeDuJour = nil
	end

	for i = #donnees.entrees, 1, -1 do
		local entree = donnees.entrees[i]
		if type(entree) == "table" and type(entree.t) == "number" and not caches[entree.type] then
			local phrase, ou = J.Phrase(entree), J.Lieu(entree)
			if mot == "" or minuscules(phrase .. " " .. ou):find(mot, 1, true) then
				local cle = J.CleJour(entree.t)
				if cle ~= jourCourant then
					fermerJour()
					resumesAvant(cle)
					lignes[#lignes + 1] = { sorte = "jour", texte = J.Jour(entree.t) }
					jourCourant, seanceCourante = cle, nil
					if clesResume[iResume] == cle then
						resumeDuJour = cle
						iResume = iResume + 1
					end
				end
				while iSeance > 0 and seances[iSeance].debut > entree.t do iSeance = iSeance - 1 end
				local seance = seances[iSeance]
				if seance ~= seanceCourante then
					seanceCourante = seance
					if seance then lignes[#lignes + 1] = { sorte = "seance", texte = texteSeance(seance, cle) } end
				end
				-- Un titre de jour ou de séance vient d'être écrit s'il y en a un : deux captures ne
				-- se regroupent donc jamais d'un jour ou d'une séance à l'autre.
				if not regrouperCapture(lignes[#lignes], entree) then
					lignes[#lignes + 1] = { sorte = "moment", entree = entree, heure = J.Heure(entree.t), phrase = phrase, lieu = ou }
				end
				moments = moments + 1
			end
		end
	end
	fermerJour()
	resumesAvant(nil)
	return lignes, moments
end

-- Le résumé du personnage, en tête de la page. `niveau` et `maintenant` : lus par la page, ou nil.
function J.Resume(donnees, niveau, maintenant)
	local resume = { niveau = niveau, temps = 0, zones = 0, boss = 0, morts = 0, moments = 0, sessions = 0 }
	if type(donnees) ~= "table" then return resume end
	if type(niveau) ~= "number" and type(donnees.sessions) == "table" then
		-- Niveau illisible à l'instant : le dernier relevé connu.
		for i = #donnees.sessions, 1, -1 do
			local session = donnees.sessions[i]
			local releve = type(session) == "table" and (type(session.fin) == "table" and session.fin or session.debut)
			if type(releve) == "table" and type(releve.niveau) == "number" and releve.niveau > 0 then
				resume.niveau = releve.niveau
				break
			end
		end
	end
	resume.temps = J.TempsDeJeu(donnees.sessions, maintenant)
	resume.sessions = #J.Seances(donnees.sessions)
	local regions = {}
	if type(donnees.zones) == "table" then
		for nom in pairs(donnees.zones) do regions[nom] = true end
	end
	if type(donnees.vus) == "table" and type(donnees.vus.zones) == "table" then
		for nom in pairs(donnees.vus.zones) do regions[nom] = true end
	end
	for _ in pairs(regions) do resume.zones = resume.zones + 1 end
	if type(donnees.compteurs) == "table" then
		resume.boss = tonumber(donnees.compteurs.boss) or 0
		resume.morts = tonumber(donnees.compteurs.morts) or 0
	end
	resume.moments = type(donnees.entrees) == "table" and #donnees.entrees or 0
	return resume
end

function J.SorteDuType(genre)
	return SORTE_DU_TYPE[genre]
end
